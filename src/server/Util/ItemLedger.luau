--!strict
-- Pure item-ownership logic over a save table (0.25 WP3). No Roblox APIs,
-- so it is unit-tested under Lune (tests/Inventory.spec.luau). The only
-- caller that mutates is InventoryService (the owner); everything else uses
-- InventoryService's API.
--
-- Authoritative item locations in a 0.2 save (an item is in exactly one):
--   Stash[i], Packed[i], Equipped.Spells[i], Equipped.Armor / Bag / Wand /
--   Trinket, Run.Carried[i]
-- Materials are quantity counts (Materials[name]), not items.
-- Trophies, Grimoire, run summaries and client snapshots are records, not
-- ownership.
--
-- Transactions (check, then apply): `check` validates everything a
-- transaction needs against the current data and changes nothing; `apply`
-- performs it and cannot fail after a successful `check` on the same data
-- (no yields in between). Gold is owned by DataService and handled by
-- InventoryService:Transact around these two calls.

export type Item = { uid: string, id: string, tier: number, bound: boolean?, c: string?, trait: string? }
export type Requirement = { templateId: string, count: number }
export type Grant = { templateId: string, count: number?, bound: boolean? }

export type Tx = {
	reason: string, -- why (journal), e.g. "Craft:LockpickT1"
	key: string?, -- optional idempotency key: the same key applies once per session
	spendGold: number?,
	takeMaterials: { [string]: number }?,
	takeFromStash: { Requirement }?, -- unbound items by template
	takeUid: string?, -- one specific stash item (salvage)
	takeUids: { string }?, -- 0.46 QOL.8: several specific stash items (bulk salvage), all or nothing
	grantToStash: { Grant }?,
	grantMaterials: { [string]: number }?,
	force: boolean?, -- grants may exceed the stash size (rewards), like extraction
	-- 0.47 C02: change fields of ONE stash item in the same all-or-nothing
	-- step (runestone socket, secondary reroll, purification, masterwork
	-- upgrade). The item keeps its UID; only ItemLedger.SettableFields may
	-- change. Applied copy-on-write, so a rollback restores the old item.
	setFields: SetFields?,
}

export type SetFields = { uid: string, fields: { [string]: any }?, clear: { string }? }

export type Plan = {
	stashIndices: { number }, -- stash positions to remove, descending
	grantCount: number,
}

export type Location = { place: string, index: number?, item: any }

local ItemLedger = {}

-- 0.47 C02: instance fields a transaction may set (with their Lua type) or
-- clear. Everything else on an item (uid, bound, provenance, marks ...) is
-- never changed this way.
ItemLedger.SettableFields = table.freeze({
	rs = "string", -- socketed runestone (Config/Runestones)
	s = "table", -- rarity secondaries (Util/GearRarity)
	cleansed = "boolean", -- curse lifted (cursed valuables / equipment)
	id = "string", -- masterwork upgrade: the new template (must exist)
	tier = "number", -- with id: the new template's tier
	trait = "string", -- legacy per-instance trait: may only be CLEARED (primary traits stay fixed),
	-- except a boss piece's own Witnessed variant (0.47 E closure, Witness attunement)
	u = "boolean", -- 0.47 E OB-E-22 unidentified (save v29): may only be CLEARED (appraisal)
	c = "string", -- 0.47 F professions: condition code after a restoration (D / W / F / P)
})
-- 0.47 F professions: the condition codes `c` may take (Config/Rarity)
local CONDITION_CODES = table.freeze({ D = true, W = true, F = true, P = true })
ItemLedger.ConditionCodes = CONDITION_CODES
local CLEAR_ONLY = table.freeze({ trait = true, u = true })

-- 0.47 E closure (FA-0.47-06): the only `trait` a transaction may SET is the
-- Witnessed variant of the item template's own boss trait.
local function witnessedOf(templates: { [string]: any }, item: any): string?
	local template = templates[item.id]
	local traitId = template and template.trait
	if type(traitId) ~= "string" then
		return nil
	end
	local BossGear047 = require(game:GetService("ReplicatedStorage").Shared.Config.BossGear047) :: any
	local def = BossGear047.Traits[traitId]
	return def and def.witnessedId
end

local function checkSetFields(data: any, set: any, templates: { [string]: any }): (number?, string?)
	if type(set) ~= "table" or type(set.uid) ~= "string" then
		return nil, "invalid item change"
	end
	local at: number? = nil
	for index, item in data.Stash do
		if item.uid == set.uid then
			at = index
			break
		end
	end
	if not at then
		return nil, "item not in stash"
	end
	if set.fields ~= nil and type(set.fields) ~= "table" then
		return nil, "invalid item change"
	end
	for name, value in (set.fields or {}) :: { [string]: any } do
		local kind = (ItemLedger.SettableFields :: any)[name]
		local witnessed = name == "trait" and value == witnessedOf(templates, data.Stash[at :: number])
		if not kind or (CLEAR_ONLY[name] and not witnessed) or type(value) ~= kind then
			return nil, `field {tostring(name)} can't be set`
		end
		if name == "id" and templates[value] == nil then
			return nil, `unknown item {value}`
		end
		if name == "tier" and (value ~= value or value < 1 or value > 4 or value % 1 ~= 0) then
			return nil, "invalid tier"
		end
		if name == "c" and not CONDITION_CODES[value] then
			return nil, "invalid condition"
		end
	end
	if set.clear ~= nil and type(set.clear) ~= "table" then
		return nil, "invalid item change"
	end
	for _, name in (set.clear or {}) :: { string } do
		if not (ItemLedger.SettableFields :: any)[name] then
			return nil, `field {tostring(name)} can't be cleared`
		end
	end
	return at, nil
end

local MAX_COUNT = 1_000_000

-- A whole, finite count in [1, MAX_COUNT].
function ItemLedger.isCount(value: any): boolean
	return type(value) == "number" and value == value and value >= 1 and value <= MAX_COUNT and value % 1 == 0
end

local SINGLE = { "Armor", "Bag", "Wand", "Trinket" }

-- Every authoritative item location in the save.
function ItemLedger.locations(data: any): { Location }
	local out: { Location } = {}
	local function list(place: string, items: any)
		if type(items) == "table" then
			for index, item in items do
				if item then
					table.insert(out, { place = place, index = index, item = item })
				end
			end
		end
	end
	list("Stash", data.Stash)
	list("Packed", data.Packed)
	if type(data.Recovery) == "table" then
		list("Recovery.Inbox", data.Recovery.Inbox) -- 0.46 FB.14 recovery inbox
	end
	local equipped = data.Equipped
	if type(equipped) == "table" then
		list("Equipped.Spells", equipped.Spells)
		for _, kind in SINGLE do
			if equipped[kind] then
				table.insert(out, { place = `Equipped.{kind}`, item = equipped[kind] })
			end
		end
	end
	if type(data.Run) == "table" then
		list("Run.Carried", data.Run.Carried)
	end
	-- 0.3 completion: Soulbound Pouch and Eternal Vault are item locations too
	if type(data.Storage) == "table" then
		list("Storage.Pouch", data.Storage.Pouch)
		list("Storage.Eternal", data.Storage.Eternal)
	end
	if type(data.Property) == "table" and type(data.Property.Chests) == "table" then
		for index, chest in data.Property.Chests do
			if type(chest) == "table" then
				list(`Property.Chests[{index}]`, chest.Items) -- physical house chests
			end
		end
	end
	if type(data.Trades) == "table" then
		list("Trades.Escrow", data.Trades.Escrow) -- listed for a trade: still the seller's
	end
	return out
end

export type Audit = {
	ok: boolean,
	duplicates: { { uid: string, places: { string } } },
	malformed: { { place: string, problem: string } },
	unknownTemplates: { { place: string, id: string } },
	count: number,
}

-- Finds duplicate UIDs (across all locations), malformed items and items
-- whose template no longer exists. Reports only; never changes anything.
function ItemLedger.audit(data: any, templates: { [string]: any }?): Audit
	local report: Audit = { ok = true, duplicates = {}, malformed = {}, unknownTemplates = {}, count = 0 }
	local seen: { [string]: { string } } = {}
	for _, location in ItemLedger.locations(data) do
		local item = location.item
		local place = if location.index then `{location.place}[{location.index}]` else location.place
		report.count += 1
		if type(item) ~= "table" then
			table.insert(report.malformed, { place = place, problem = `not a table ({type(item)})` })
		elseif type(item.uid) ~= "string" or item.uid == "" then
			table.insert(report.malformed, { place = place, problem = "missing uid" })
		elseif type(item.id) ~= "string" then
			table.insert(report.malformed, { place = place, problem = "missing id" })
		elseif item.u ~= nil and item.u ~= true then
			-- 0.47 E OB-E-22 (save v29): `u` is absent or true
			table.insert(report.malformed, { place = place, problem = "bad unidentified flag" })
		else
			seen[item.uid] = seen[item.uid] or {}
			table.insert(seen[item.uid], place)
			if templates and templates[item.id] == nil then
				table.insert(report.unknownTemplates, { place = place, id = item.id })
			end
		end
	end
	for uid, places in seen do
		if #places > 1 then
			table.insert(report.duplicates, { uid = uid, places = places })
		end
	end
	table.sort(report.duplicates, function(a, b)
		return a.uid < b.uid
	end)
	report.ok = #report.duplicates == 0 and #report.malformed == 0 and #report.unknownTemplates == 0
	return report
end

-- Stash positions that satisfy `requirements` (unbound items by template),
-- aggregating repeated templates. nil + reason if anything is short or invalid.
function ItemLedger.planTake(stash: { any }, requirements: { Requirement }): ({ number }?, string?)
	local need: { [string]: number } = {}
	for _, req in requirements do
		if type(req) ~= "table" or type(req.templateId) ~= "string" or not ItemLedger.isCount(req.count) then
			return nil, "invalid requirement"
		end
		need[req.templateId] = (need[req.templateId] or 0) + req.count
	end
	local indices: { number } = {}
	for templateId, count in need do
		local found = 0
		for index = #stash, 1, -1 do
			local item = stash[index]
			if found < count and item.id == templateId and not item.bound then
				table.insert(indices, index)
				found += 1
			end
		end
		if found < count then
			return nil, `not enough {templateId}`
		end
	end
	table.sort(indices, function(a, b)
		return a > b
	end)
	return indices, nil
end

local function validMaterialTable(materials: any): boolean
	if type(materials) ~= "table" then
		return false
	end
	for name, count in materials do
		if type(name) ~= "string" or not ItemLedger.isCount(count) then
			return false
		end
	end
	return true
end

-- Validates a transaction against `data` without changing anything.
-- `stashSlots` = current stash size; `templates` = Config/Items (grants must exist).
function ItemLedger.check(data: any, tx: Tx, stashSlots: number, templates: { [string]: any }): (Plan?, string?)
	if type(tx.reason) ~= "string" or tx.reason == "" then
		return nil, "missing reason"
	end
	if tx.spendGold ~= nil and not ItemLedger.isCount(tx.spendGold) then
		return nil, "invalid gold amount"
	end
	local indices: { number } = {}
	if tx.takeFromStash then
		local planned, err = ItemLedger.planTake(data.Stash, tx.takeFromStash)
		if not planned then
			return nil, err
		end
		indices = planned
	end
	local wanted: { any } = {}
	if tx.takeUid ~= nil then
		table.insert(wanted, tx.takeUid)
	end
	if tx.takeUids ~= nil then
		if type(tx.takeUids) ~= "table" or #tx.takeUids > 500 then
			return nil, "invalid uid list"
		end
		for _, uid in tx.takeUids do
			table.insert(wanted, uid)
		end
	end
	for _, uid in wanted do
		if type(uid) ~= "string" then
			return nil, "invalid uid"
		end
		local at: number? = nil
		for index, item in data.Stash do
			if item.uid == uid then
				at = index
				break
			end
		end
		if not at then
			return nil, "item not in stash"
		end
		if table.find(indices, at) then
			return nil, "item used twice"
		end
		table.insert(indices, at)
	end
	if tx.setFields ~= nil then
		local at, err = checkSetFields(data, tx.setFields, templates)
		if not at then
			return nil, err
		end
		if table.find(indices, at) then
			return nil, "item used twice"
		end
	end
	table.sort(indices, function(a, b)
		return a > b
	end)
	if tx.takeMaterials then
		if not validMaterialTable(tx.takeMaterials) then
			return nil, "invalid materials"
		end
		for name, count in tx.takeMaterials :: { [string]: number } do
			if (data.Materials[name] or 0) < count then
				return nil, `not enough {name}`
			end
		end
	end
	if tx.grantMaterials and not validMaterialTable(tx.grantMaterials) then
		return nil, "invalid granted materials"
	end
	local grantCount = 0
	for _, grant in (tx.grantToStash or {}) :: { Grant } do
		if type(grant.templateId) ~= "string" or templates[grant.templateId] == nil then
			return nil, `unknown item {tostring(grant.templateId)}`
		end
		local count = grant.count or 1
		if not ItemLedger.isCount(count) then
			return nil, "invalid grant count"
		end
		grantCount += count
	end
	-- Overflow (0.25 corrective M01): a stash may already be over its size
	-- (extraction overflow). Operations that keep or reduce the item count are
	-- fine; only growth past the size is refused.
	local newCount = #data.Stash - #indices + grantCount
	if not tx.force and newCount > stashSlots and newCount > #data.Stash then
		return nil, "stash full"
	end
	return { stashIndices = indices, grantCount = grantCount }, nil
end

export type Result = { removed: { Item }, granted: { Item }, changed: Item? }

-- Performs a checked transaction (everything but gold). `mint(templateId,
-- bound)` creates a brand-new item (genuine creation only).
function ItemLedger.apply(data: any, tx: Tx, plan: Plan, mint: (string, boolean?) -> Item?): Result
	local result: Result = { removed = {}, granted = {} }
	local set = tx.setFields
	if set then
		-- copy-on-write before any index moves: the old table stays intact
		for index, item in data.Stash do
			if item.uid == set.uid then
				local changed = table.clone(item)
				for name, value in (set.fields or {}) :: { [string]: any } do
					changed[name] = if type(value) == "table" then table.clone(value) else value
				end
				for _, name in (set.clear or {}) :: { string } do
					changed[name] = nil
				end
				data.Stash[index] = changed
				result.changed = changed
				break
			end
		end
	end
	for _, index in plan.stashIndices do -- descending, so indices stay valid
		table.insert(result.removed, table.remove(data.Stash, index) :: any)
	end
	for name, count in (tx.takeMaterials or {}) :: { [string]: number } do
		data.Materials[name] -= count
	end
	for name, count in (tx.grantMaterials or {}) :: { [string]: number } do
		data.Materials[name] = (data.Materials[name] or 0) + count
	end
	for _, grant in (tx.grantToStash or {}) :: { Grant } do
		for _ = 1, grant.count or 1 do
			local item = mint(grant.templateId, grant.bound)
			assert(item, `could not create {grant.templateId}`) -- never a silent partial grant
			table.insert(data.Stash, item)
			table.insert(result.granted, item)
		end
	end
	return result
end

-- Moves every item of `from` to the end of `to` (same tables, same UIDs) and
-- returns them. Used by extraction: the stash may end up over its size
-- (0.2 rule, kept: nothing carried home is ever dropped).
function ItemLedger.moveAll(from: { any }, to: { any }): { any }
	local moved = table.clone(from)
	table.clear(from)
	for _, item in moved do
		table.insert(to, item)
	end
	return moved
end

-- Runs `fn` once per `key` in `store` and returns its first result again for
-- repeats (idempotent operations, e.g. receipt-like grants).
function ItemLedger.once(store: { [string]: any }, key: string, fn: () -> any): (any, boolean)
	if store[key] ~= nil then
		return store[key], true
	end
	local result = fn()
	if result ~= nil then
		store[key] = result
	end
	return result, false
end

-- A deep, frozen copy (read-only view for other services; never the live table).
function ItemLedger.readOnly(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value do
		copy[key] = ItemLedger.readOnly(child)
	end
	return table.freeze(copy)
end

return ItemLedger
