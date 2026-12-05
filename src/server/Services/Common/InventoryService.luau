--!strict
-- Owns every item a player has: Stash, Equipped, and Run.Carried (the bag
-- while inside a map). DESIGN §6, ARCHITECTURE §2 and §6.
--
-- Anti-dupe rules enforced here:
--   * Items are only created by CreateItem (server-generated GUID uid).
--   * An item lives in exactly ONE place (Stash, Equipped or Run.Carried).
--     Every operation MOVES, never copies.
--   * Clients only send intent (uid + slot). The server checks the uid really
--     is in this player's stash before doing anything.
--   * Equipment is locked while a run is active, so gear can't be swapped
--     between "at risk" and "safe" mid-run.
--
-- Bound items (item.bound = true) come from free claims (starter kit, Frost
-- Bolt; Config/Player.FreeClaims). They can be used, carried and lost like
-- anything else, but never sold (TakeSellableFromBag) and count 0 toward gear
-- score. An empty spell/armor slot gives nothing; carry space is
-- Config/Player.BaseCarrySlots plus the equipped bag's bagSlots.
--
-- 0.25 WP3 ownership contract:
--   * Other services get READ-ONLY copies (GetStash / GetCarried /
--     GetEquipped / GetMaterials) and change items only through the
--     functions below. Item UIDs are kept through every move; new UIDs are
--     minted only for genuinely new items (CreateItem).
--   * Multi-part changes (pay + take + grant) go through Transact: checked
--     in full first (Util/ItemLedger.check), then applied without yielding,
--     so a rejected request changes nothing. Luau runs one request at a
--     time, so two competing requests can't interleave inside one.
--   * Every save is audited on load (duplicate UIDs, malformed items,
--     retired templates): reported, never deleted.
--   * Each successful mutation is journaled (bounded, per session) with an
--     operation id and reason: GetJournal.
-- Replication: full snapshot over the InventorySnapshot remote on load and
-- after every change. The active spell loadout is pushed to PlayerStateService,
-- which replicates it as the "Loadout" attribute.

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local PlayerConfig = require(Shared.Config.Player)
local GearScore = require(Shared.Util.GearScore)
local CurseRules = require(Shared.Util.CurseRules)
local ItemRules = require(Shared.Util.ItemRules)
local SpellSlots = require(Shared.Util.SpellSlots)
local HouseBonuses = require(Shared.Util.HouseBonuses)
local VaultRules = require(Shared.Util.VaultRules)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Provenance = require(Shared.Util.Provenance)
local Regions = require(Shared.Config.Regions)
local DataConfig = require(Shared.Config.Data)
local SchoolStudy = require(Shared.Util.SchoolStudy)
local Identification = require(Shared.Util.Identification)
local Refusal = require(Shared.Util.Refusal) -- 0.48 WP07 next action (Recovery048)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local Clock = require(Util.Clock)
local ItemLedger = require(Util.ItemLedger)
local Analytics = require(Util.Analytics)
local GearRarity = require(ReplicatedStorage.Shared.Util.GearRarity)
local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)
local gearRng = Random.new()

type ItemInstance = {
	uid: string,
	id: string,
	tier: number,
	bound: boolean?,
	c: string?,
	trait: string?,
	e: number?,
	ef: number?,
	u: boolean?, -- 0.47 E OB-E-22 (v29): unidentified until appraised (Shared/Util/Identification)
	o: string?, -- 0.48 WP01: origin tag, presentation only ("intro")
}
type EquipKind = "Spell" | "Armor" | "Bag" | "Wand" | "Trinket"

-- Single-slot gear kinds (Spell has several slots, Equipped.Spells).
local SINGLE_SLOTS = { "Armor", "Bag", "Wand", "Trinket" }

local InventoryService = {}

local GearService: any -- 0.46 equip preview (stats after equipping)
local DataService
local questService: any
local equippedChangedCallbacks: { (Player) -> () } = {}
local runItemsLostCallbacks: { (Player, { any }, any) -> () } = {} -- 0.46 M4.15
local equipGuards: { (Player, any) -> string? } = {} -- 0.47 C02 (CursedGearService)
local changedCallbacks: { (Player) -> () } = {}
local inventoryLoadedCallbacks: { (Player, any) -> () } = {}
local previewedCallbacks: { (Player, any) -> () } = {} -- 0.47 H01 (tutorial Compare step)
local loadedPlayers: { [Player]: boolean } = {}
export type JournalEntry = { opId: string, op: string, detail: string, at: number }
local journals: { [Player]: { JournalEntry } } = {}
local appliedKeys: { [Player]: { [string]: any } } = {} -- Transact idempotency keys (this session)
local JOURNAL_SIZE = 64

-- Shared by the equip / pack / claim requests: seconds between any two
local passesRateLimit = RateLimit.new(0.15)

local RequestEquip = Net.get("RequestEquip")
local RequestUnequip = Net.get("RequestUnequip")
local RequestPack = Net.get("RequestPack")
local RequestUnpack = Net.get("RequestUnpack")
local RequestClaim = Net.get("RequestClaim")
local InventorySnapshot = Net.get("InventorySnapshot")
local Notify = Net.get("Notify")

---------------------------------------------------------------------------
-- Internal helpers
---------------------------------------------------------------------------

local function getData(player: Player): any?
	return DataService:GetData(player)
end

-- Makes sure Equipped.Spells has exactly MaxSpellSlots entries (if the config grew).
local function normalize(data: any)
	for _, kind in SINGLE_SLOTS do
		if data.Equipped[kind] == nil then
			data.Equipped[kind] = false
		end
	end
	local spells = data.Equipped.Spells
	for i = #spells + 1, PlayerConfig.MaxSpellSlots do
		spells[i] = false
	end
end

-- Stash size: the saved base + Storage Cellar (Util/HouseBonuses).
local function paidCount(data: any, id: string): number
	local owned = data.Entitlements and data.Entitlements.Owned
	return owned and owned[id] or 0
end

local function stashSlotsFor(data: any): number
	-- 0.46 M7.13 (VaultRules): saved StashSlots (incl. gold expansions) +
	-- housing + mock Robux expansions (+10 each), capped at 300
	return VaultRules.capacity(
		data.StashSlots,
		HouseBonuses.stashSlots(data.House and data.House.Buildings),
		paidCount(data, "VaultSlots25")
	)
end

-- Spell slots this player has unlocked (base + Third/Fourth Circle research).
local function spellSlotsFor(data: any): number
	-- research unlocks up to 4; paid entitlements add the 5th / 6th (max 6)
	return math.min(
		PlayerConfig.MaxSpellSlots,
		SpellSlots.unlocked(data.Research and data.Research.Done) + paidCount(data, "ExtraSpellSlot")
	)
end

local function findInStash(data: any, uid: string): (number?, ItemInstance?)
	for index, item in data.Stash do
		if item.uid == uid then
			return index, item
		end
	end
	return nil, nil
end

local function bagSlotsFor(data: any): number
	local bag = data.Equipped.Bag
	local template = bag and Items[bag.id]
	local extra = if template and template.bagSlots then template.bagSlots else 0
	return PlayerConfig.BaseCarrySlots + extra
end

-- claimId -> real unix time when it can be claimed again (0 = now), for the
-- client's countdown (it compares with workspace:GetServerTimeNow()).
-- Stored times use Clock.now(), so convert back to real time here.
local function claimReadyTimes(data: any): { [string]: number }
	local result = {}
	local clockToReal = os.time() - Clock.now()
	for claimId, claim in PlayerConfig.FreeClaims do
		local last = data.ClaimTimes[claimId]
		result[claimId] = if last then last + claim.cooldown + clockToReal else 0
	end
	return result
end

-- 0.47 E OB-E-22: an unidentified item reaches the client only as its
-- redacted copy (Identification.redactList: the same table when none is).
local function snapshot(data: any)
	local redact = Identification.redactList
	return {
		stash = redact(data.Stash),
		stashSlots = stashSlotsFor(data),
		equipped = data.Equipped,
		carried = redact(if data.Run then data.Run.Carried else {}),
		packed = redact(data.Packed),
		bagSlots = bagSlotsFor(data),
		gearScore = GearScore.compute(data.Equipped),
		inRun = data.Run ~= nil,
		claimsReadyAt = claimReadyTimes(data),
		spellSlots = spellSlotsFor(data),
		vaultExpand = if VaultRules.canExpand(
				data.StashSlots,
				HouseBonuses.stashSlots(data.House and data.House.Buildings),
				paidCount(data, "VaultSlots25")
			)
			then VaultRules.nextCost(data.StashSlots)
			else nil,
		materials = data.Materials,
		recovery = redact(if data.Recovery then data.Recovery.Inbox else {}), -- FB.14
		-- 0.48 Inventory (read-only): uids brought into this run, which an
		-- arrest keeps (RaidService endArrested); the inventory screen marks
		-- found loot as confiscated on arrest
		brought = if data.Run then data.Run.Brought else nil,
	}
end

-- 0.46 M7.12: Mythical / Divine items record a new holder whenever they
-- reach another player (trade, gift, market, pickup); one hook covers all.
local function observeProvenance(player: Player, data: any)
	local now = os.time()
	for _, at in ItemLedger.locations(data) do
		local item = at.item
		if type(item) == "table" and Provenance.applies(item) then
			if not Provenance.stamp(item, player.Name, now, "Before certificates") then
				Provenance.observe(item, player.Name, now)
			end
		end
	end
end

local function notifyChanged(player: Player, equippedChanged: boolean)
	local data = getData(player)
	if not data then
		return
	end
	observeProvenance(player, data)
	InventorySnapshot:FireClient(player, snapshot(data))
	for _, callback in changedCallbacks do
		task.spawn(callback, player)
	end
	if equippedChanged then
		for _, callback in equippedChangedCallbacks do
			task.spawn(callback, player)
		end
	end
end

-- Bounded per-session operation journal (newest last).
local function record(player: Player, op: string, detail: string): string
	local opId = HttpService:GenerateGUID(false)
	local journal = journals[player]
	if not journal then
		journal = {}
		journals[player] = journal
	end
	table.insert(journal, { opId = opId, op = op, detail = detail, at = os.time() })
	if #journal > JOURNAL_SIZE then
		table.remove(journal, 1)
	end
	return opId
end

local function isValidKind(kind: unknown): boolean
	return kind == "Spell" or table.find(SINGLE_SLOTS, kind :: any) ~= nil
end

local function isValidIndex(kind: string, index: unknown): boolean
	if kind ~= "Spell" then
		return true -- index ignored for single slots
	end
	return typeof(index) == "number"
		and index == index
		and index % 1 == 0
		and index >= 1
		and index <= PlayerConfig.MaxSpellSlots
end

---------------------------------------------------------------------------
-- Public API (server only): stash and equipment
---------------------------------------------------------------------------

-- The ONLY way items come into existence.
-- condition: valuables only, a Config/Rarity condition code ("P" = Pristine).
-- origin: 0.48 WP01 (ED-0.48-04) presentation-only origin tag `o` (e.g.
-- "intro" = the first expedition keepsake); changes no rule (v34 records it).
function InventoryService:CreateItem(
	templateId: string,
	bound: boolean?,
	condition: string?,
	origin: string?
): ItemInstance?
	local template = Items[templateId]
	if not template then
		warn(`[InventoryService] Unknown item template {templateId}`)
		return nil
	end
	local item: ItemInstance = {
		uid = HttpService:GenerateGUID(false),
		id = template.id,
		tier = template.tier,
	}
	if bound then
		item.bound = true
	end
	-- 0.47 F professions: a gathered material carries its seeded sample quality
	if condition and (template.kind == "Valuable" or template.kind == "Material") then
		item.c = condition
	end
	if origin and origin ~= "" then
		item.o = string.sub(origin, 1, 16)
	end
	return item
end

-- Read-only copy (frozen). Change items through this service's functions.
function InventoryService:GetStash(player: Player): { ItemInstance }
	local data = getData(player)
	return ItemLedger.readOnly(if data then data.Stash else {})
end

function InventoryService:HasStashSpace(player: Player, count: number?): boolean
	local data = getData(player)
	return data ~= nil and #data.Stash + (count or 1) <= stashSlotsFor(data)
end

-- Moves a freshly created (or removed-from-elsewhere) item into the stash.
-- force: may go over the stash size (level rewards), like extraction does.
function InventoryService:AddToStash(player: Player, item: ItemInstance, force: boolean?): boolean
	local data = getData(player)
	if not data or (not force and #data.Stash >= stashSlotsFor(data)) then
		return false
	end
	table.insert(data.Stash, item)
	notifyChanged(player, false)
	return true
end

-- Removes and returns an item from the stash (caller is responsible for
-- putting it somewhere else in the same step).
function InventoryService:TakeFromStash(player: Player, uid: string): ItemInstance?
	local data = getData(player)
	if not data then
		return nil
	end
	local index, item = findInStash(data, uid)
	if not index then
		return nil
	end
	table.remove(data.Stash, index)
	notifyChanged(player, false)
	return item
end

-- How many unbound items of this template are in the stash.
function InventoryService:CountInStash(player: Player, templateId: string): number
	local data = getData(player)
	local count = 0
	if data then
		for _, item in data.Stash do
			if item.id == templateId and not item.bound then
				count += 1
			end
		end
	end
	return count
end

-- All-or-nothing: removes `count` unbound items of each template from the
-- stash (e.g. research costs). Checks everything first; changes nothing and
-- returns false if anything is missing.
function InventoryService:TakeFromStashByTemplate(
	player: Player,
	requirements: { { templateId: string, count: number } }
): boolean
	local data = getData(player)
	if not data then
		return false
	end
	-- Util/ItemLedger aggregates repeated templates (0.2 checked each entry
	-- separately, so two entries for one template could pass on the same items).
	local indices = ItemLedger.planTake(data.Stash, requirements)
	if not indices then
		return false
	end
	for _, index in indices do
		table.remove(data.Stash, index)
	end
	notifyChanged(player, false)
	return true
end

-- Moves a stash item into an equipment slot. Whatever was in the slot goes
-- back to the stash (swap), so the stash count never grows. No run-lock
-- check: callers decide (the public Equip checks it).
local function equipFromStash(data: any, uid: string, kind: EquipKind, index: number?): boolean
	normalize(data)

	local stashIndex, item = findInStash(data, uid)
	if not stashIndex or not item then
		return false
	end
	local template = Items[item.id]
	if not template or template.kind ~= kind then
		return false
	end

	local slot = index or 1
	if kind == "Spell" and slot > spellSlotsFor(data) then
		return false -- locked slot: needs Third / Fourth Circle research (checked BEFORE taking the item)
	end

	table.remove(data.Stash, stashIndex)
	local previous: ItemInstance | false
	if kind == "Spell" then
		previous = data.Equipped.Spells[slot]
		data.Equipped.Spells[slot] = item
	else
		previous = data.Equipped[kind]
		data.Equipped[kind] = item
	end
	if previous then
		table.insert(data.Stash, previous) -- slot freed by the removal above, always fits
	end
	return true
end

-- 0.46 GC.A.11: in a run, looted gear in the bag can be swapped into a slot
-- when the gate (RunEquipService, Map) allows it; the replaced item goes into
-- the bag. One non-yielding step; refused if the bag would overflow.
local runEquipGate: ((Player, any) -> string?)? = nil

function InventoryService:SetRunEquipGate(gate: (Player, any) -> string?)
	runEquipGate = gate
end

-- Returns why not (nil = equipped).
function InventoryService:EquipFromBag(player: Player, uid: string, kind: EquipKind, index: number?): string?
	local data = getData(player)
	if not data or not data.Run then
		return "not in a run"
	end
	if not runEquipGate then
		return "gear is locked during a run"
	end
	normalize(data)
	local carried = data.Run.Carried
	local at: number? = nil
	for i, item in carried do
		if item.uid == uid then
			at = i
			break
		end
	end
	local item = at and carried[at]
	local template = item and Items[item.id]
	if not at or not item or not template or template.kind ~= kind then
		return "that isn't in your bag"
	end
	local slot = index or 1
	if kind == "Spell" and slot > spellSlotsFor(data) then
		return "that spell slot is locked"
	end
	local why = runEquipGate(player, item)
	if why then
		return why
	end
	local previous: any
	if kind == "Spell" then
		previous = data.Equipped.Spells[slot]
		data.Equipped.Spells[slot] = item
	else
		previous = data.Equipped[kind]
		data.Equipped[kind] = item
	end
	table.remove(carried, at)
	if previous then
		table.insert(carried, at, previous)
	end
	if ItemRules.slotsUsed(carried) > bagSlotsFor(data) then
		-- undo exactly (e.g. a smaller bag swapped in): never lose an item
		if previous then
			table.remove(carried, at)
		end
		table.insert(carried, at, item)
		if kind == "Spell" then
			data.Equipped.Spells[slot] = previous or false
		else
			data.Equipped[kind] = previous or false
		end
		return "your bag would overflow"
	end
	notifyChanged(player, true)
	return nil
end

-- 0.46 M7.13: buy +10 Personal Vault slots for gold, outside a run. `cost`
-- is the price the player saw (snapshot vaultExpand); a different current
-- price refuses. Returns why not (nil = expanded).
function InventoryService:ExpandVault(player: Player, cost: number): string?
	local data = getData(player)
	if not data or data.Run then
		return "not during a run"
	end
	local house = HouseBonuses.stashSlots(data.House and data.House.Buildings)
	local paid = paidCount(data, "VaultSlots25")
	if not VaultRules.canExpand(data.StashSlots, house, paid) then
		return "your vault is at its maximum size"
	end
	local price = VaultRules.nextCost(data.StashSlots)
	if price ~= cost then
		notifyChanged(player, false)
		return "the price changed; check it again"
	end
	local ok, failure = InventoryService:Transact(player, { reason = "VaultExpand", spendGold = price })
	if not ok then
		return if failure == "not enough gold" then `you need {price} gold` else "it failed; nothing was charged"
	end
	data.StashSlots += VaultRules.GoldStep
	notifyChanged(player, false)
	return nil
end

-- 0.46 FB.14: gives an item the player is owed. It goes to the stash when
-- there is room, otherwise to the protected recovery inbox (never lost,
-- never overflowing the stash). Returns where it went.
function InventoryService:Deliver(player: Player, item: ItemInstance, source: string): "Stash" | "Recovery" | "Failed"
	local data = getData(player)
	if not data then
		return "Failed"
	end
	if #data.Stash < stashSlotsFor(data) then
		table.insert(data.Stash, item)
		notifyChanged(player, false)
		return "Stash"
	end
	data.Recovery = data.Recovery or { Inbox = {} }
	local held = table.clone(item) :: any
	held.rs = string.sub(source, 1, 40)
	table.insert(data.Recovery.Inbox, held)
	Notify:FireClient(player, Text.format("Inventory.YourStashIsFull", { source = source }), "info")
	notifyChanged(player, false)
	return "Recovery"
end

-- FB.14: claims recovered items into the stash while there is room
-- (uid = one item, "all" = as many as fit, oldest first). Returns how many
-- moved and why the rest didn't.
function InventoryService:ClaimRecovery(player: Player, uid: string): (number, string?)
	local data = getData(player)
	local inbox = data and data.Recovery and data.Recovery.Inbox
	if not data or not inbox then
		return 0, "nothing to claim"
	end
	if data.Run then
		return 0, "not during a run"
	end
	local moved = 0
	local index = 1
	while index <= #inbox do
		local item = inbox[index]
		if uid == "all" or item.uid == uid then
			if #data.Stash >= stashSlotsFor(data) then
				break
			end
			table.remove(inbox, index)
			local clean = table.clone(item) :: any
			clean.rs = nil
			table.insert(data.Stash, clean)
			moved += 1
			if uid ~= "all" then
				break
			end
		else
			index += 1
		end
	end
	if moved > 0 then
		notifyChanged(player, false)
	end
	local left = #inbox
	return moved, if left > 0 and moved == 0 then "your stash is full" else nil
end

-- QOL.18: the last equipment change per player, undoable for UNDO_SECONDS
-- while the previous item is still in the stash (or the slot was empty).
local UNDO_SECONDS = 60
local lastChange: { [Player]: { kind: EquipKind, index: number?, previous: string?, at: number } } = {}

local function slotItem(data: any, kind: EquipKind, index: number?): any
	if kind == "Spell" then
		return data.Equipped.Spells[index or 1]
	end
	return data.Equipped[kind]
end

function InventoryService:Equip(player: Player, uid: string, kind: EquipKind, index: number?): boolean
	local data = getData(player)
	if not data or data.Run then
		return false -- gear is locked while a run is active
	end
	normalize(data)
	local previous = slotItem(data, kind, index)
	if not equipFromStash(data, uid, kind, index) then
		return false
	end
	lastChange[player] = { kind = kind, index = index, previous = previous and previous.uid or nil, at = os.clock() }
	notifyChanged(player, true)
	return true
end

-- 0.47 C02: a guard sees every equip REQUEST (stash or bag) with a
-- read-only copy of the item; a returned message refuses it and is shown to
-- the player (used to disclose a curse before the first equip).
function InventoryService:AddEquipGuard(guard: (Player, any) -> string?)
	table.insert(equipGuards, guard)
end

-- Puts back what the last equipment change replaced. Returns why not (nil = done).
function InventoryService:UndoEquip(player: Player): string?
	local change = lastChange[player]
	local data = getData(player)
	if not change or os.clock() - change.at > UNDO_SECONDS then
		return "nothing to undo"
	end
	if not data or data.Run then
		return "gear is locked during a run"
	end
	lastChange[player] = nil
	if change.previous then
		if not findInStash(data, change.previous) then
			return "the previous item is no longer in your stash"
		end
		if not equipFromStash(data, change.previous, change.kind, change.index) then
			return "can't equip the previous item"
		end
		notifyChanged(player, true)
		return nil
	end
	return if InventoryService:Unequip(player, change.kind, change.index) then nil else "your stash is full"
end

-- M5.E4 / FD42.29 / QOL.15: the real stats after equipping `uid` (GearService
-- pipeline incl. caps, wand tier multiplier, plates, gear score) next to the
-- current ones. Changes nothing.
function InventoryService:PreviewEquip(player: Player, uid: string, kind: EquipKind, index: number?): any?
	local data = getData(player)
	if not data or not GearService then
		return nil
	end
	normalize(data)
	local _, item = findInStash(data, uid)
	local template = item and Items[item.id]
	if not item or not template or template.kind ~= kind then
		return nil
	end
	local after = table.clone(data.Equipped)
	if kind == "Spell" then
		after.Spells = table.clone(data.Equipped.Spells)
		after.Spells[index or 1] = item
	else
		after[kind] = item
	end
	local function platesOf(equipped: any): number
		local armor = equipped.Armor
		local armorTemplate = armor and Items[armor.id]
		return if armorTemplate and armorTemplate.plates then armorTemplate.plates else 0
	end
	local replaced = slotItem(data, kind, index)
	return {
		uid = uid,
		replaces = replaced and replaced.uid or nil,
		before = GearService:PreviewWith(player, data.Equipped),
		after = GearService:PreviewWith(player, after),
		gearScore = { GearScore.compute(data.Equipped), GearScore.compute(after) },
		plates = { platesOf(data.Equipped), platesOf(after) },
		curse = CurseRules.equipmentText(item, Items), -- 0.47 C02: disclosed before equip
	}
end

-- Moves an equipped item back to the stash. Fails if the stash is full.
function InventoryService:Unequip(player: Player, kind: EquipKind, index: number?): boolean
	local data = getData(player)
	if not data or data.Run then
		return false -- gear is locked while a run is active
	end
	normalize(data)
	if #data.Stash >= stashSlotsFor(data) then
		return false
	end

	local item: ItemInstance | false
	if kind == "Spell" then
		local slot = index or 1
		item = data.Equipped.Spells[slot]
		if item then
			data.Equipped.Spells[slot] = false
		end
	else
		item = data.Equipped[kind]
		data.Equipped[kind] = false
	end
	if not item then
		return false
	end

	table.insert(data.Stash, item)
	notifyChanged(player, true)
	return true
end

-- Spell ids for each UNLOCKED slot. "" means the slot is empty (no spell).
function InventoryService:GetEquippedSpellIds(player: Player): { string }
	local data = getData(player)
	if not data then
		return table.create(PlayerConfig.BaseSpellSlots, "")
	end
	local slots = spellSlotsFor(data)
	local result = table.create(slots, "")
	for i = 1, slots do
		local item = data.Equipped.Spells[i]
		if item then
			local template = Items[item.id]
			if template and template.spellId then
				result[i] = template.spellId
			end
		end
	end
	return result
end

-- Burns an equipped single-use tome (Phoenix Rebirth, Recall Sigil) when it
-- triggers. The item is used up, like a scroll. Returns false if none is equipped.
function InventoryService:ConsumeEquippedSpell(player: Player, spellId: string): boolean
	local data = getData(player)
	if not data then
		return false
	end
	for i, item in data.Equipped.Spells do
		local template = item and Items[item.id]
		if template and template.spellId == spellId then
			data.Equipped.Spells[i] = false
			notifyChanged(player, true)
			return true
		end
	end
	return false
end

-- Gives a stash item its own trait (Enchanting Table). Returns false if the
-- item isn't in the stash.
-- 0.46: favorite / lock a stash item (ItemRules.Marks). The mark is saved on
-- the item itself, so it follows the item through bag, stash and storage.
function InventoryService:SetMark(player: Player, uid: string, mark: string, on: boolean): boolean
	local data = getData(player)
	if not data or not ItemRules.Marks[mark] then
		return false
	end
	local _, item = findInStash(data, uid)
	if not item then
		return false
	end
	(item :: any)[mark] = if on then true else nil
	notifyChanged(player, false)
	return true
end

function InventoryService:SetTrait(player: Player, uid: string, traitId: string): boolean
	local data = getData(player)
	if not data then
		return false
	end
	local _, item = findInStash(data, uid)
	if not item then
		return false
	end
	item.trait = traitId
	notifyChanged(player, false)
	return true
end

-- 0.3 completion: a stash item's enhancement level and failure counter
-- (Util/Enhancement: e = level 0-5, ef = failures toward the next level).
function InventoryService:SetEnhancement(player: Player, uid: string, level: number, fails: number): boolean
	local data = getData(player)
	if not data then
		return false
	end
	local _, item = findInStash(data, uid)
	if not item then
		return false
	end
	item.e = if level > 0 then level else nil
	item.ef = if fails > 0 then fails else nil
	notifyChanged(player, false)
	return true
end

-- The equipped items (read only: GearService computes trait stats from it).
-- Read-only copy (frozen), or nil if not loaded.
function InventoryService:GetEquipped(player: Player): any?
	local data = getData(player)
	if data then
		return ItemLedger.readOnly(data.Equipped)
	end
	return nil
end

function InventoryService:GetBagSlots(player: Player): number
	local data = getData(player)
	return if data then bagSlotsFor(data) else PlayerConfig.BaseCarrySlots
end

-- Number of armor plates from the equipped armor (0 without armor).
function InventoryService:GetArmorPlates(player: Player): number
	local data = getData(player)
	local armor = data and data.Equipped.Armor
	local template = armor and Items[armor.id]
	return if template and template.plates then template.plates else 0
end

-- Server-computed gear score (DESIGN §7). Never trust a client-sent value.
function InventoryService:GetGearScore(player: Player): number
	local data = getData(player)
	return if data then GearScore.compute(data.Equipped) else 0
end

-- Called whenever equipped items change (and once when a player's data loads).
function InventoryService:OnEquippedChanged(callback: (Player) -> ())
	table.insert(equippedChangedCallbacks, callback)
end

-- Re-sends the snapshot (e.g. after RaidService started or ended a run).
function InventoryService:Refresh(player: Player)
	notifyChanged(player, true)
end

---------------------------------------------------------------------------
-- Public API (server only): packing the bag before a run (data.Packed)
---------------------------------------------------------------------------

-- Stash -> packed bag. Only outside a run, only while the bag has room.
function InventoryService:Pack(player: Player, uid: string): boolean
	local data = getData(player)
	if not data or data.Run then
		return false
	end
	local index, item = findInStash(data, uid)
	if not index or not item then
		return false
	end
	if ItemRules.slotsUsed(data.Packed) + ItemRules.slotsOf(item) > bagSlotsFor(data) then
		return false -- doesn't fit (big valuables take 2 slots)
	end
	table.remove(data.Stash, index)
	table.insert(data.Packed, item)
	notifyChanged(player, false)
	if item.id == "Quest_PracticeBundle" and questService then
		questService:PackedPracticeBundle(player, uid)
	end
	return true
end

-- Packed bag -> stash. Always allowed outside a run (may exceed StashSlots,
-- same as extraction, so items can never get stuck).
function InventoryService:Unpack(player: Player, uid: string): boolean
	local data = getData(player)
	if not data or data.Run then
		return false
	end
	for index, item in data.Packed do
		if item.uid == uid then
			table.remove(data.Packed, index)
			table.insert(data.Stash, item)
			notifyChanged(player, false)
			return true
		end
	end
	return false
end

-- Called by RaidService right after a Run is created: packed items become
-- the carried bag. Anything over the current bag size goes back to the stash
-- (e.g. a bigger bag was unequipped after packing).
function InventoryService:MovePackedIntoBag(player: Player)
	local data = getData(player)
	if not data or not data.Run then
		return
	end
	local capacity = bagSlotsFor(data)
	local used = 0
	for _, item in data.Packed do
		local slots = ItemRules.slotsOf(item)
		if used + slots <= capacity then
			table.insert(data.Run.Carried, item)
			used += slots
		else
			table.insert(data.Stash, item)
		end
	end
	data.Packed = {}
	notifyChanged(player, false)
end

-- Undo of MovePackedIntoBag for a run that never started (teleport failed).
function InventoryService:MoveBagToPacked(player: Player)
	local data = getData(player)
	if not data or not data.Run then
		return
	end
	for _, item in data.Run.Carried do
		table.insert(data.Packed, item)
	end
	data.Run.Carried = {}
	notifyChanged(player, false)
end

---------------------------------------------------------------------------
-- Public API (server only): the bag during a run (Run.Carried)
---------------------------------------------------------------------------

-- 0.47 E OB-E-21: does the account hold an item of this template anywhere
-- (every ItemLedger location: stash, equipped, bag, packed, recovery inbox,
-- pouch / eternal vault, house chests, trade escrow)?
function InventoryService:HoldsTemplate(player: Player, templateId: string): boolean
	local data = getData(player)
	if not data then
		return false
	end
	for _, at in ItemLedger.locations(data) do
		if type(at.item) == "table" and at.item.id == templateId then
			return true
		end
	end
	return false
end

-- Read-only copy (frozen) of the bag.
function InventoryService:GetCarried(player: Player): { ItemInstance }
	local data = getData(player)
	return ItemLedger.readOnly(if data and data.Run then data.Run.Carried else {})
end

function InventoryService:GetFreeBagSlots(player: Player): number
	local data = getData(player)
	if not data or not data.Run then
		return 0
	end
	return math.max(0, bagSlotsFor(data) - ItemRules.slotsUsed(data.Run.Carried))
end

-- Creates an item from a template straight into the bag (loot pickup).
-- Returns the item, or nil if there is no run or no bag space for it.
function InventoryService:CreateIntoBag(player: Player, templateId: string, condition: string?): ItemInstance?
	local data = getData(player)
	if not data or not data.Run then
		return nil
	end
	local free = bagSlotsFor(data) - ItemRules.slotsUsed(data.Run.Carried)
	if ItemRules.slotsOf({ id = templateId }) > free then
		return nil
	end
	local item = self:CreateLoot(templateId, condition)
	if not item then
		return nil
	end
	-- M7.12: the certificate starts where and when it was found
	local region = Regions.ByMapId[PlaceInfo.mapId() or ""]
	Provenance.stamp(item, player.Name, os.time(), if region then region.displayName else "the wilds")
	table.insert(data.Run.Carried, item)
	notifyChanged(player, false)
	return item
end

-- A new found-loot instance that is not in any profile yet (CreateIntoBag
-- puts it in a bag; ReservedDropService keeps it on the ground, QA46-01).
function InventoryService:CreateLoot(templateId: string, condition: string?): ItemInstance?
	local item = self:CreateItem(templateId, false, condition)
	-- 0.47 E OB-E-22 (FA-0.47-07): the few mysterious finds of
	-- Config/Unidentified047 are found unidentified (Unidentified047 flag)
	if item and Identification.spawnsNow(templateId) then
		item.u = true
	end
	-- 0.3: found equipment rolls a rarity + secondaries (GearRarity flag)
	local template = Items[templateId]
	if item and template and GearRarity.Pools[template.kind] and FeatureFlags.isEnabled("GearRarity") then
		local rarity = GearRarity.rollRarity(gearRng)
		local secondaries = GearRarity.roll(gearRng, template.kind, rarity)
		if next(secondaries) then
			local mutable = item :: any
			mutable.r = rarity
			mutable.s = secondaries
		end
	end
	return item
end

---------------------------------------------------------------------------
-- Public API (server only): crafting materials (data.Materials, stash only)
---------------------------------------------------------------------------

-- Read-only copy (frozen).
function InventoryService:GetMaterials(player: Player): { [string]: number }
	local data = getData(player)
	return ItemLedger.readOnly(if data then data.Materials else {})
end

function InventoryService:AddMaterials(player: Player, materials: { [string]: number })
	local data = getData(player)
	if not data then
		return
	end
	for material, count in materials do
		data.Materials[material] = (data.Materials[material] or 0) + count
	end
	notifyChanged(player, false)
end

-- All-or-nothing: takes every listed amount, or nothing if any is short.
function InventoryService:TakeMaterials(player: Player, materials: { [string]: number }): boolean
	local data = getData(player)
	if not data then
		return false
	end
	for material, count in materials do
		if (data.Materials[material] or 0) < count then
			return false
		end
	end
	for material, count in materials do
		data.Materials[material] -= count
	end
	notifyChanged(player, false)
	return true
end

-- Material items (Essence found as loot) that made it home become counts.
local function collectMaterialItems(data: any)
	for i = #data.Stash, 1, -1 do
		local template = Items[data.Stash[i].id]
		if template and template.kind == "Material" and template.materialId then
			table.remove(data.Stash, i)
			data.Materials[template.materialId] = (data.Materials[template.materialId] or 0) + 1
		end
	end
end

-- Fires after any change to a player's items (bag, stash, equipped).
function InventoryService:OnChanged(callback: (Player) -> ())
	table.insert(changedCallbacks, callback)
end

-- Does the bag hold an item whose template passes `test`? (hand-carried,
-- cursed, a lockpick, a key for this building...)
function InventoryService:CarriesWhere(player: Player, test: (template: any, item: ItemInstance) -> boolean): boolean
	for _, item in self:GetCarried(player) do
		local template = Items[item.id]
		if template and test(template, item) then
			return true
		end
	end
	return false
end

-- Removes and returns the first bag item whose template passes `test`
-- (using up a lockpick, a key, a breach charge).
function InventoryService:TakeFromBagWhere(player: Player, test: (template: any) -> boolean): ItemInstance?
	for _, item in self:GetCarried(player) do
		local template = Items[item.id]
		if template and test(template) then
			return self:TakeFromBag(player, item.uid)
		end
	end
	return nil
end

-- Cleansing changes the existing owned item and preserves its UID and value.
-- 0.46 GC D.15: cleanses the first cursed artifact carried (or in the stash
-- outside a run) for ItemRules.cleanseCost: 20 % of its base sell value in
-- gold + its tier in Essence. All or nothing.
function InventoryService:CleanseAtService(player: Player): (boolean, string)
	local data = getData(player)
	if not data then
		return false, "Profile is loading."
	end
	local contents = if data.Run then data.Run.Carried else data.Stash
	for _, item in contents do
		local template = Items[item.id]
		local gold, essence = ItemRules.cleanseCost(item)
		if template and gold and essence then
			if (data.Materials.Essence or 0) < essence then
				return false, `Cleansing {template.displayName} needs {essence} Essence and {gold} gold.`
			end
			if not DataService:TrySpendGold(player, gold) then
				return false, `Cleansing {template.displayName} needs {gold} gold and {essence} Essence.`
			end
			data.Materials.Essence -= essence
			item.cleansed = true
			notifyChanged(player, false)
			return true, `{template.displayName} was cleansed ({gold} gold, {essence} Essence).`
		end
	end
	return false, "No cursed item needs cleansing."
end

-- Finds an item in the bag by uid without removing it (read-only copy).
function InventoryService:FindInBag(player: Player, uid: string): ItemInstance?
	local data = getData(player)
	if not data or not data.Run then
		return nil
	end
	for _, item in data.Run.Carried do
		if item.uid == uid then
			return ItemLedger.readOnly(item)
		end
	end
	return nil
end

-- 0.47 F professions (restoration at a site bench): in ONE step, removes the
-- carried items `takeUids` (inputs) and sets `fields` on the carried item
-- `uid` (same UID: only ItemLedger.SettableFields, condition codes checked).
-- All or nothing: nil on success, else why not. Never touches the stash.
function InventoryService:TransactCarried(
	player: Player,
	uid: string,
	fields: { [string]: any },
	takeUids: { string }
): string?
	local data = getData(player)
	if not data or not data.Run then
		return "no run"
	end
	local target: any = nil
	local found: { [string]: boolean } = {}
	for _, item in data.Run.Carried do
		if item.uid == uid then
			target = item
		end
		found[item.uid] = true
	end
	if not target then
		return "item not carried"
	end
	local seen: { [string]: boolean } = {}
	for _, take in takeUids do
		if take == uid or seen[take] or not found[take] then
			return "input not carried"
		end
		seen[take] = true
	end
	for name, value in fields do
		local kind = (ItemLedger.SettableFields :: any)[name]
		if name ~= "c" or kind == nil or type(value) ~= kind or not ItemLedger.ConditionCodes[value] then
			return `field {tostring(name)} can't be set`
		end
	end
	local kept: { ItemInstance } = {}
	for _, item in data.Run.Carried do
		if not seen[item.uid] then
			table.insert(kept, item)
		end
	end
	data.Run.Carried = kept
	for name, value in fields do
		target[name] = value
	end
	record(player, "TransactCarried", `{uid} took={table.concat(takeUids, ",")}`)
	notifyChanged(player, false)
	return nil
end

-- Puts an existing item into the bag if it fits (0.3: pouch -> bag).
function InventoryService:AddToBag(player: Player, item: ItemInstance): boolean
	local data = getData(player)
	if not data or not data.Run then
		return false
	end
	if InventoryService:GetFreeBagSlots(player) < ItemRules.slotsOf(item) then
		return false
	end
	table.insert(data.Run.Carried, item)
	notifyChanged(player, false)
	return true
end

-- Removes one item from the bag (e.g. a consumable being used up).
function InventoryService:TakeFromBag(player: Player, uid: string): ItemInstance?
	local data = getData(player)
	if not data or not data.Run then
		return nil
	end
	for index, item in data.Run.Carried do
		if item.uid == uid then
			table.remove(data.Run.Carried, index)
			notifyChanged(player, false)
			return item
		end
	end
	return nil
end

-- The carried items with these uids (bulk sale, 0.46 FD42.27.a), in one step.
function InventoryService:TakeFromBagUids(player: Player, uids: { string }): { ItemInstance }
	local data = getData(player)
	if not data or not data.Run then
		return {}
	end
	local wanted: { [string]: boolean } = {}
	for _, uid in uids do
		wanted[uid] = true
	end
	local taken: { ItemInstance } = {}
	local kept: { ItemInstance } = {}
	for _, item in data.Run.Carried do
		if wanted[item.uid] then
			table.insert(taken, item)
		else
			table.insert(kept, item)
		end
	end
	if #taken > 0 then
		data.Run.Carried = kept
		notifyChanged(player, false)
	end
	return taken
end

-- 0.46 bulk transfer (BulkService): the stash as a container. Outside runs only.
function InventoryService:Container(player: Player): any?
	local data = getData(player)
	if not data or data.Run then
		return nil
	end
	return {
		id = "Stash",
		label = "Stash",
		items = data.Stash,
		capacity = stashSlotsFor(data),
		accepts = function(_item: any): (boolean, string?)
			return true, nil
		end,
		changed = function()
			notifyChanged(player, false)
		end,
	}
end

-- Removes every carried item a merchant buys (ItemRules.sellPrice: valuables
-- and unbound spell tomes; bound items never) and returns them.
-- 0.48 WP06 (Loot048, PX04-52): `skip(item)` = true keeps that item in the
-- bag too (favorites / irreplaceable items, decided by the caller).
function InventoryService:TakeSellableFromBag(player: Player, skip: ((any) -> boolean)?): { ItemInstance }
	local data = getData(player)
	if not data or not data.Run then
		return {}
	end
	local sold: { ItemInstance } = {}
	local kept: { ItemInstance } = {}
	for _, item in data.Run.Carried do
		if ItemRules.sellPrice(item) and not ItemRules.isLocked(item) and not (skip and skip(item)) then
			table.insert(sold, item)
		else
			table.insert(kept, item)
		end
	end
	if #sold > 0 then
		data.Run.Carried = kept
		notifyChanged(player, false)
	end
	return sold
end

-- Extraction / safe return: moves every carried item into the stash.
-- The stash may go over StashSlots here on purpose: losing loot you
-- extracted with would feel terrible. Over the cap you just can't add more
-- until you make room.
function InventoryService:MoveBagToStash(player: Player): { ItemInstance }
	local data = getData(player)
	if not data or not data.Run then
		return {}
	end
	local moved = ItemLedger.moveAll(data.Run.Carried, data.Stash) -- may exceed the stash size (kept 0.2 rule)
	collectMaterialItems(data)
	notifyChanged(player, false)
	return moved
end

-- Arrest (0.3 WP5 rules, LawRules.confiscate): run items whose uid is NOT in
-- `keep` (items brought into the run) are confiscated and destroyed.
-- Equipped gear is untouched. Returns the confiscated items.
function InventoryService:ConfiscateRunItems(player: Player, keep: { [string]: boolean }): { ItemInstance }
	local data = getData(player)
	if not data or not data.Run then
		return {}
	end
	local taken: { ItemInstance } = {}
	for i = #data.Run.Carried, 1, -1 do
		local item = data.Run.Carried[i]
		if not keep[item.uid] then
			table.insert(taken, table.remove(data.Run.Carried, i) :: ItemInstance)
		end
	end
	notifyChanged(player, true)
	return taken
end

-- Death while Red: the bag and ALL equipped gear are lost (DESIGN §1),
-- including bound starter gear; players reclaim it free in the Tavern.
-- Returns everything that was lost (for the death summary).
function InventoryService:LoseRunItems(player: Player): { ItemInstance }
	local data = getData(player)
	if not data then
		return {}
	end
	normalize(data)
	local lost: { ItemInstance } = {}
	if data.Run then
		for _, item in data.Run.Carried do
			table.insert(lost, item)
		end
		data.Run.Carried = {}
	end
	for i = 1, #data.Equipped.Spells do
		local item = data.Equipped.Spells[i]
		if item then
			table.insert(lost, item)
			data.Equipped.Spells[i] = false
		end
	end
	for _, kind in SINGLE_SLOTS do
		local item = data.Equipped[kind]
		if item then
			table.insert(lost, item)
			data.Equipped[kind] = false
		end
	end
	notifyChanged(player, true)
	-- 0.46 M4.15: same frame, before settlement (Sigils) runs: remains decide
	-- what may lie on the ground. Listeners get the removed items; never data refs.
	for _, callback in runItemsLostCallbacks do
		callback(player, lost, data)
	end
	return lost
end

-- 0.46 M4.15: callback(player, lostItems, data) when a death takes run items.
-- Runs synchronously; it must not yield or change the save.
function InventoryService:OnRunItemsLost(callback: (Player, { any }, any) -> ())
	table.insert(runItemsLostCallbacks, callback)
end

---------------------------------------------------------------------------
-- Free claims, remote handlers and lifecycle
---------------------------------------------------------------------------

-- Gives the items of one free claim as BOUND items, straight into their
-- slots. Returns the names of what was given (empty = nothing fit) and starts
-- the cooldown only if something was given. No cooldown/run checks here.
-- 0.47A: the kit's spell follows the School Starter choice (Config/SchoolStudy).
-- FA-0.47-16: only while SpellLearning047 is on; off = the 0.46 kit (a saved
-- Starter stays untouched).
local function kitSwap(data: any): { [string]: string }
	if not FeatureFlags.isEnabled("SpellLearning047") then
		return {}
	end
	local book = data.Spellbook
	return SchoolStudy.kitSwap(if type(book) == "table" and type(book.Starter) == "string" then book.Starter else nil)
end

local function claimTemplate(swap: { [string]: string }, templateId: string): string
	return swap[templateId] or templateId
end

local function grantClaim(data: any, claimId: string): { string }
	local claim = PlayerConfig.FreeClaims[claimId]
	if not claim then
		return {}
	end
	normalize(data)
	local swap = kitSwap(data)
	local given: { string } = {}
	for _, listed in claim.items do
		local grant = table.clone(listed)
		grant.templateId = claimTemplate(swap, listed.templateId)
		local template = Items[grant.templateId]
		if not template then
			warn(`[InventoryService] FreeClaims.{claimId} references unknown item {grant.templateId}`)
			continue
		end
		-- Reuse a bound copy already sitting in the stash before creating a new
		-- one, so "unequip, claim again" can't pile up duplicates.
		local function create(): ItemInstance
			if claim.onlyEmptySlots then
				for index, existing in data.Stash do
					if existing.id == grant.templateId and existing.bound then
						return table.remove(data.Stash, index) :: ItemInstance
					end
				end
			end
			return InventoryService:CreateItem(grant.templateId, true) :: ItemInstance -- bound: never sellable
		end

		local placed = false
		if grant.equipKind == "Spell" then
			local slot: number? = grant.equipIndex
			if slot == nil then
				for i = 1, spellSlotsFor(data) do
					if not data.Equipped.Spells[i] then
						slot = i
						break
					end
				end
			end
			if slot and slot <= spellSlotsFor(data) and not data.Equipped.Spells[slot] then
				data.Equipped.Spells[slot] = create()
				placed = true
			end
		elseif table.find(SINGLE_SLOTS, grant.equipKind) then
			if not data.Equipped[grant.equipKind] then
				data.Equipped[grant.equipKind] = create()
				placed = true
			end
		end
		if not placed and not claim.onlyEmptySlots and #data.Stash < stashSlotsFor(data) then
			table.insert(data.Stash, create())
			placed = true
		end
		if placed then
			table.insert(given, template.displayName)
		end
	end
	if #given > 0 then
		data.ClaimTimes[claimId] = Clock.now()
	end
	return given
end

-- 0.48 WP01 (ED-0.48-07): a lesson's free claim (FreeClaims entry with
-- lessonOnly, e.g. the Ward lesson's bound Arcane Ward) under the SAME claim
-- rules: bound, cooldown, first empty slot else stash. Tavern, no run, its
-- flag on. Returns the names given ({} = nothing) or nil + a reason key.
function InventoryService:GrantLessonClaim(player: Player, claimId: string): ({ string }?, string?)
	local claim = PlayerConfig.FreeClaims[claimId]
	local data = getData(player)
	if not claim or not claim.lessonOnly or not data or PlaceInfo.kind() ~= "Tavern" then
		return nil, "Inventory.YouCantClaimGear"
	end
	if claim.flag and not FeatureFlags.isEnabled(claim.flag) then
		return nil, "Inventory.YouCantClaimGear"
	end
	if data.Run then
		return nil, "Inventory.YouCantClaimGear"
	end
	if InventoryService:GetClaimCooldown(player, claimId) > 0 then
		return nil, "Inventory.NothingToClaimThose"
	end
	local given = grantClaim(data, claimId)
	if #given > 0 then
		notifyChanged(player, true)
	end
	return given, nil
end

-- Seconds until this claim can be used again (0 = ready).
function InventoryService:EquipTutorialKit(player: Player): { string }?
	local data = getData(player)
	if not data or data.Run then
		return nil
	end
	local starter = PlayerConfig.FreeClaims.StarterKit
	local swap = kitSwap(data)
	for _, grant in starter.items do
		local templateId = claimTemplate(swap, grant.templateId)
		if grant.equipKind ~= "Spell" then
			local item = data.Equipped[grant.equipKind]
			if item and (not item.bound or item.id ~= templateId) then
				return nil
			end
		elseif grant.equipIndex then
			local item = data.Equipped.Spells[grant.equipIndex]
			if item and (not item.bound or item.id ~= templateId) then
				return nil
			end
		end
	end
	grantClaim(data, "StarterKit")
	local found: { string } = {}
	for _, grant in starter.items do
		local templateId = claimTemplate(swap, grant.templateId)
		local item
		if grant.equipKind == "Spell" then
			for _, spell in data.Equipped.Spells do
				if spell and spell.bound and spell.id == templateId then
					item = spell
					break
				end
			end
		else
			item = data.Equipped[grant.equipKind]
		end
		if not item then
			return nil
		end
		table.insert(found, item.uid)
	end
	notifyChanged(player, true)
	return found
end

-- 0.47A: after the School Starter choice, the free kit tomes the player
-- already holds (equipped, stash, packed; never in a run) become the chosen
-- school's, in place. Bound kit copies only: bought or found tomes are never
-- touched. Returns how many were exchanged.
function InventoryService:RebindStarterKit(player: Player): number
	local data = getData(player)
	if not data or data.Run then
		return 0
	end
	local swap = kitSwap(data)
	if next(swap) == nil then
		return 0
	end
	local changed = 0
	local function exchange(list: any)
		if type(list) ~= "table" then
			return
		end
		for key, item in list do
			if type(item) == "table" and item.bound and swap[item.id] then
				local fresh = self:CreateItem(swap[item.id], true)
				if fresh then
					list[key] = fresh
					changed += 1
				end
			end
		end
	end
	exchange(data.Equipped.Spells)
	exchange(data.Stash)
	exchange(data.Packed)
	if changed > 0 then
		notifyChanged(player, true)
	end
	return changed
end

function InventoryService:GetClaimCooldown(player: Player, claimId: string): number
	local data = getData(player)
	local claim = PlayerConfig.FreeClaims[claimId]
	if not data or not claim then
		return math.huge
	end
	local last = data.ClaimTimes[claimId]
	return if last then math.max(0, last + claim.cooldown - Clock.now()) else 0
end

local function giveNewPlayerClaims(data: any)
	if data.NewPlayerItemsGiven then
		return
	end
	data.NewPlayerItemsGiven = true
	for _, claimId in PlayerConfig.NewPlayerClaims do
		grantClaim(data, claimId)
	end
	-- Studio testing only (mock saves, never real data): pre-packed test items
	if DataService:IsUsingMock() then
		for _, templateId in DataConfig.StudioStartingPacked do
			local item = InventoryService:CreateItem(templateId)
			if item then
				table.insert(data.Packed, item)
			end
		end
	end
end

local function formatWait(seconds: number): string
	local minutes = math.ceil(seconds / 60)
	return if minutes > 1 then `{minutes} minutes` else "1 minute"
end

local function onRequestClaim(player: Player, claimId: unknown)
	-- types -> range -> rate limit -> state -> rules
	if typeof(claimId) ~= "string" or #(claimId :: string) > 32 then
		return
	end
	local claim = PlayerConfig.FreeClaims[claimId :: string]
	if not claim or claim.lessonOnly then -- 0.48 WP01: lesson claims only through GrantLessonClaim
		return
	end
	if not passesRateLimit(player) then
		return
	end
	InventoryService:ClaimFree(player, claimId :: string)
end

-- A free claim (Config/Player.FreeClaims, not lesson-only) under the existing
-- rules: Tavern only, no run, its cooldown, bound items in empty slots. The
-- same notices as before (plus the 0.48 WP07 next action while Recovery048
-- is on). Returns true when something was given, else false and the refusal
-- key (nil = not loaded / not here: refused quietly, as before).
-- 0.48 WP07: RecoveryService's recovery-kit claim uses it for its
-- acknowledgement; it grants nothing of its own.
function InventoryService:ClaimFree(player: Player, claimId: string): (boolean, string?)
	local claim = PlayerConfig.FreeClaims[claimId]
	if not claim or claim.lessonOnly then
		return false, nil
	end
	local data = getData(player)
	if not data or PlaceInfo.kind() ~= "Tavern" then
		return false, nil
	end
	if data.Run then
		Notify:FireClient(player, Refusal.text("Inventory.YouCantClaimGear"), "bad")
		return false, "Inventory.YouCantClaimGear"
	end
	local wait = InventoryService:GetClaimCooldown(player, claimId)
	if wait > 0 then
		Notify:FireClient(
			player,
			Refusal.text(
				"Inventory.CanBeClaimedAgain",
				{ displayName = claim.displayName, formatWait = formatWait(wait) }
			),
			"bad"
		)
		return false, "Inventory.CanBeClaimedAgain"
	end
	local given = grantClaim(data, claimId)
	if #given == 0 then
		Notify:FireClient(player, Refusal.text("Inventory.NothingToClaimThose"), "info")
		return false, "Inventory.NothingToClaimThose"
	end
	notifyChanged(player, true)
	Notify:FireClient(player, Text.format("Inventory.Claimed", { concat = table.concat(given, ", ") }), "good")
	return true, nil
end

local function onRequestEquip(player: Player, uid: unknown, kind: unknown, index: unknown)
	-- types -> ranges -> rate limit -> state -> game rules (CLAUDE.md rule 5)
	if typeof(uid) ~= "string" or #(uid :: string) > 64 then
		return
	end
	if not isValidKind(kind) or not isValidIndex(kind :: string, index) then
		return
	end
	if not passesRateLimit(player) then
		return
	end
	local data = getData(player)
	if data and #equipGuards > 0 then
		local _, item = findInStash(data, uid :: string)
		for _, carried in (if data.Run then data.Run.Carried else {}) :: { any } do
			if carried.uid == uid then
				item = carried
			end
		end
		if item then
			local view = ItemLedger.readOnly(item)
			for _, guard in equipGuards do
				local message = guard(player, view)
				if message then
					Notify:FireClient(player, message, "info")
					return
				end
			end
		end
	end
	if data and data.Run then
		local why = InventoryService:EquipFromBag(
			player,
			uid :: string,
			kind :: EquipKind,
			if kind == "Spell" then index :: number else nil
		)
		if why then
			Notify:FireClient(player, Text.format("Inventory.CantEquip", { why = why }), "bad")
		else
			Notify:FireClient(player, Text.get("Inventory.EquippedFromYourBag"), "good")
		end
		return
	end
	InventoryService:Equip(player, uid :: string, kind :: EquipKind, if kind == "Spell" then index :: number else nil)
end

-- QOL.18 / M5.E4 remotes
local function onUndoEquip(player: Player)
	if not passesRateLimit(player) then
		return
	end
	local why = InventoryService:UndoEquip(player)
	Notify:FireClient(
		player,
		if why then Text.format("Inventory.CantUndo", { why = why }) else Text.get("Inventory.EquipmentChangeUndone"),
		if why then "bad" else "good"
	)
end

local function onEquipPreview(player: Player, uid: unknown, kind: unknown, index: unknown)
	if typeof(uid) ~= "string" or #(uid :: string) > 64 then
		return
	end
	if not isValidKind(kind) or not isValidIndex(kind :: string, index) or not passesRateLimit(player) then
		return
	end
	local preview = InventoryService:PreviewEquip(
		player,
		uid :: string,
		kind :: EquipKind,
		if kind == "Spell" then index :: number else nil
	)
	if preview then
		preview.kind = kind
		preview.index = if kind == "Spell" then index else nil
		Net.get("EquipPreview"):FireClient(player, preview)
		for _, callback in previewedCallbacks do
			task.spawn(callback, player, preview)
		end
	end
end

-- 0.47 H01: callback(player, preview) after a real equip comparison of an
-- owned stash item (RequestEquipPreview; preview.kind / preview.uid).
function InventoryService:OnEquipPreviewed(callback: (Player, any) -> ())
	table.insert(previewedCallbacks, callback)
end

local function onRequestItemMark(player: Player, uid: unknown, mark: unknown, on: unknown)
	if typeof(uid) ~= "string" or #(uid :: string) > 64 or typeof(mark) ~= "string" or typeof(on) ~= "boolean" then
		return
	end
	if not ItemRules.Marks[mark :: string] or not passesRateLimit(player) then
		return
	end
	InventoryService:SetMark(player, uid :: string, mark :: string, on :: boolean)
end

local function onRequestUnequip(player: Player, kind: unknown, index: unknown)
	if not isValidKind(kind) or not isValidIndex(kind :: string, index) then
		return
	end
	if not passesRateLimit(player) then
		return
	end
	local data = getData(player)
	if data and data.Run then
		Notify:FireClient(player, Text.get("Inventory.GearIsLockedDuring"), "bad")
		return
	end
	InventoryService:Unequip(player, kind :: EquipKind, if kind == "Spell" then index :: number else nil)
end

local function onPackRequest(pack: boolean)
	return function(player: Player, uid: unknown)
		if typeof(uid) ~= "string" or #(uid :: string) > 64 then
			return
		end
		if not passesRateLimit(player) then
			return
		end
		local data = getData(player)
		if data and data.Run then
			Notify:FireClient(player, Text.get("Inventory.YouCantRepackDuring"), "bad")
			return
		end
		if pack then
			if not InventoryService:Pack(player, uid :: string) then
				Notify:FireClient(player, Refusal.text("Inventory.YourBagIsFull"), "bad")
			end
		else
			InventoryService:Unpack(player, uid :: string)
		end
	end
end

---------------------------------------------------------------------------
-- Public API (server only): all-or-nothing transactions (0.25 WP3)
---------------------------------------------------------------------------

-- Pays gold (DataService) and takes / grants stash items and materials in
-- one step. Everything is checked first (Util/ItemLedger.check); if anything
-- is missing nothing changes. Returns (ok, reason?, result?) where result =
-- { opId, removed, granted }. tx.key makes the same request apply once per
-- session (a repeat returns the first result). Callers still check
-- place/run rules (e.g. not in a run) before calling.
local function transactNow(self: any, player: Player, data: any, tx: ItemLedger.Tx): (boolean, string?, any?)
	local plan, reason = ItemLedger.check(data, tx, stashSlotsFor(data), Items)
	if not plan then
		return false, reason, nil
	end
	local gold = tx.spendGold or 0
	if gold > 0 and DataService:GetGold(player) < gold then
		return false, "not enough gold", nil
	end
	-- Commit (0.25 corrective M03): new items are created BEFORE anything
	-- changes; item changes are applied against a snapshot and rolled back if
	-- anything fails; gold is spent LAST, so a gold debit never happens
	-- without its item changes. Nothing below yields.
	local minted: { ItemInstance } = {}
	for _, grant in (tx.grantToStash or {}) :: { ItemLedger.Grant } do
		for _ = 1, grant.count or 1 do
			local item = self:CreateItem(grant.templateId, grant.bound)
			if not item then
				return false, "could not create item", nil
			end
			table.insert(minted, item)
		end
	end
	local stashBefore = table.clone(data.Stash)
	local materialsBefore = table.clone(data.Materials)
	local function rollback()
		table.clear(data.Stash)
		for _, item in stashBefore do
			table.insert(data.Stash, item)
		end
		table.clear(data.Materials)
		for name, count in materialsBefore do
			data.Materials[name] = count
		end
	end
	local nextMinted = 0
	local ok, applied = pcall(ItemLedger.apply, data, tx, plan, function()
		nextMinted += 1
		return minted[nextMinted]
	end)
	if not ok then
		rollback()
		warn(`[InventoryService] transaction {tx.reason} failed and was rolled back: {applied}`)
		return false, "commit failed", nil
	end
	if gold > 0 and not DataService:TrySpendGold(player, gold) then
		rollback()
		return false, "not enough gold", nil
	end
	local removed, granted = {}, {}
	for _, item in applied.removed do
		table.insert(removed, item.uid)
	end
	for _, item in applied.granted do
		table.insert(granted, item.uid)
	end
	local opId = record(
		player,
		"Transact",
		`{tx.reason} gold={gold} removed={table.concat(removed, ",")} granted={table.concat(granted, ",")}`
	)
	notifyChanged(player, false)
	if gold > 0 then
		-- 0.46 D.R13: gold sink telemetry (shops, crafting, fees ...)
		Analytics.economy(player, "Sink", gold, tx.reason)
	end
	return true, nil, { opId = opId, removed = applied.removed, granted = applied.granted }
end

function InventoryService:Transact(player: Player, tx: ItemLedger.Tx): (boolean, string?, any?)
	local data = getData(player)
	if not data then
		return false, "not loaded", nil
	end
	if not tx.key then
		return transactNow(self, player, data, tx)
	end
	appliedKeys[player] = appliedKeys[player] or {}
	local failure: string? = nil
	local result = ItemLedger.once(appliedKeys[player], tx.key, function()
		local ok, reason, res = transactNow(self, player, data, tx)
		failure = if ok then nil else reason
		return if ok then res else nil
	end)
	return result ~= nil, failure, result
end

-- This session's operation journal for a player (copy, newest last).
function InventoryService:GetJournal(player: Player): { JournalEntry }
	return table.clone(journals[player] or {})
end

-- Journals every successful call of the public mutators (op id + detail).
local JOURNALED = {
	"AddToStash",
	"TakeFromStash",
	"TakeFromStashByTemplate",
	"Equip",
	"Unequip",
	"ConsumeEquippedSpell",
	"SetTrait",
	"Pack",
	"Unpack",
	"MovePackedIntoBag",
	"MoveBagToPacked",
	"CreateIntoBag",
	"AddToBag",
	"AddMaterials",
	"TakeMaterials",
	"TakeFromBag",
	"TakeSellableFromBag",
	"MoveBagToStash",
	"LoseRunItems",
}
local function describe(value: any): string
	if type(value) == "table" then
		if value.uid then
			return `{value.id}#{value.uid}`
		end
		local parts = {}
		for key, child in value do
			table.insert(
				parts,
				`{tostring(key)}={if type(child) == "table" and child.uid then child.uid else tostring(child)}`
			)
		end
		return "{" .. table.concat(parts, ",") .. "}"
	end
	return tostring(value)
end
for _, name in JOURNALED do
	local original = (InventoryService :: any)[name]
	assert(original, `JOURNALED names a missing function {name}`);
	(InventoryService :: any)[name] = function(self, player: Player, ...)
		local results = table.pack(original(self, player, ...))
		local first = results[1]
		if first ~= nil and first ~= false and not (type(first) == "table" and next(first) == nil) then
			local args = table.pack(...)
			local parts = {}
			for i = 1, args.n do
				table.insert(parts, describe(args[i]))
			end
			record(player, name, `{table.concat(parts, " ")} -> {describe(first)}`)
		end
		return table.unpack(results, 1, results.n)
	end
end

-- Load-time audit: report problems, never delete (0.25 WP3).
local function auditOnLoad(player: Player, data: any)
	local report = ItemLedger.audit(data, Items)
	if report.ok then
		player:SetAttribute("InventoryAudit", nil)
		return
	end
	player:SetAttribute("InventoryAudit", "Problems")
	for _, duplicate in report.duplicates do
		warn(
			`[InventoryAudit] {player.UserId}: duplicate uid {duplicate.uid} at {table.concat(duplicate.places, ", ")}`
		)
	end
	for _, bad in report.malformed do
		warn(`[InventoryAudit] {player.UserId}: malformed item at {bad.place}: {bad.problem}`)
	end
	for _, unknown in report.unknownTemplates do
		warn(`[InventoryAudit] {player.UserId}: unknown template {unknown.id} at {unknown.place} (kept)`)
	end
end

function InventoryService:Init(registry)
	GearService = registry.GearService
	questService = registry.QuestService
	DataService = registry.DataService
end

function InventoryService:Start()
	-- Studio only: ServerStorage.DebugInventoryRefresh:Fire(player) re-sends
	-- the snapshot so a test script can read bag uids (mock saves only).
	if game:GetService("RunService"):IsStudio() then
		local debug = Instance.new("BindableEvent")
		debug.Name = "DebugInventoryRefresh"
		debug.Event:Connect(function(player: Player)
			InventoryService:Refresh(player)
		end)
		debug.Parent = game:GetService("ServerStorage")
		-- 0.47 Studio only (mock saves): ServerStorage.DebugGrantItem:Fire(player,
		-- templateId, count?) puts unbound items in the stash for a test setup.
		-- 0.47 C02: optional `fixture` = { r?, s?, e? } gives gear a rolled
		-- rarity, secondaries and enhancement level (reroll / project tests).
		local grant = Instance.new("BindableEvent")
		grant.Name = "DebugGrantItem"
		grant.Event:Connect(function(player: Player, templateId: string, count: number?, fixture: any?)
			local data = getData(player)
			if not data or not DataService:IsUsingMock() then
				return
			end
			-- 0.47 F-BENCH-1: a legacy crafting material name (Glass, Bone, ...)
			-- adds to the Materials counter instead (Studio mock only)
			if not Items[templateId] and type(data.Materials) == "table" and data.Materials[templateId] ~= nil then
				InventoryService:AddMaterials(player, { [templateId] = math.clamp(count or 1, 1, 50) })
				return
			end
			if not Items[templateId] then
				return
			end
			for _ = 1, math.clamp(count or 1, 1, 20) do
				local item: any = InventoryService:CreateItem(templateId)
				if item then
					if type(fixture) == "table" then
						item.r = if type(fixture.r) == "string" then fixture.r else nil
						item.s = if type(fixture.s) == "table" then table.clone(fixture.s) else nil
						item.e = if type(fixture.e) == "number" then math.clamp(fixture.e, 1, 5) else nil
						-- 0.47 F-BENCH-1: `c` sets the condition grade (restoration bench)
						if type(fixture.c) == "string" then
							item.c = fixture.c
						end
						-- 0.47 E-BENCH-1: `u = true` grants a found-unidentified copy, only
						-- for a template that really spawns unidentified (Unidentified047)
						if fixture.u == true and Identification.spawnsNow(templateId) then
							item.u = true
						end
					end
					table.insert(data.Stash, item)
				end
			end
			notifyChanged(player, false)
		end)
		grant.Parent = game:GetService("ServerStorage")
	end
	DataService:OnLoaded(function(player, data)
		normalize(data)
		auditOnLoad(player, data)
		collectMaterialItems(data)
		giveNewPlayerClaims(data)
		loadedPlayers[player] = true
		notifyChanged(player, true) -- first snapshot + initial loadout
		for _, callback in inventoryLoadedCallbacks do
			task.spawn(callback, player, data)
		end
	end)

	RequestEquip.OnServerEvent:Connect(onRequestEquip)
	RequestUnequip.OnServerEvent:Connect(onRequestUnequip)
	RequestPack.OnServerEvent:Connect(onPackRequest(true))
	RequestUnpack.OnServerEvent:Connect(onPackRequest(false))
	RequestClaim.OnServerEvent:Connect(onRequestClaim)
	Net.get("RequestItemMark").OnServerEvent:Connect(onRequestItemMark)
	Net.get("RequestUndoEquip").OnServerEvent:Connect(onUndoEquip)
	Net.get("RequestEquipPreview").OnServerEvent:Connect(onEquipPreview)
	-- M7.13: types -> range -> rate limit -> state/rules (ExpandVault)
	Net.get("RequestVaultExpand").OnServerEvent:Connect(function(player: Player, cost: unknown)
		if typeof(cost) ~= "number" or cost ~= cost or cost < 0 or cost > 1e7 or not passesRateLimit(player) then
			return
		end
		local why = InventoryService:ExpandVault(player, cost :: number)
		Notify:FireClient(
			player,
			if why
				then Text.format("Inventory.CantExpandTheVault", { why = why })
				else Text.get("Inventory.PersonalVaultExpandedBy"),
			if why then "bad" else "good"
		)
	end)

	-- FB.14: types -> range -> rate limit -> state/rules (ClaimRecovery)
	Net.get("RequestRecoveryClaim").OnServerEvent:Connect(function(player: Player, uid: unknown)
		if typeof(uid) ~= "string" or #(uid :: string) > 64 or not passesRateLimit(player) then
			return
		end
		local moved, why = InventoryService:ClaimRecovery(player, uid :: string)
		Notify:FireClient(
			player,
			if moved > 0
				then Text.format("Inventory.ClaimedRecoveredItemS", { moved = moved })
				else Text.format("Inventory.NothingClaimed", { value = why or "nothing to claim" }),
			if moved > 0 then "good" else "bad"
		)
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastChange[player] = nil
		loadedPlayers[player] = nil
		journals[player] = nil
		appliedKeys[player] = nil
	end)
end

-- Like DataService:OnLoaded, but fires after the inventory is set up
-- (normalized, first-join claims given). Use this when your logic moves items.
function InventoryService:OnInventoryLoaded(callback: (Player, any) -> ())
	table.insert(inventoryLoadedCallbacks, callback)
	for player in loadedPlayers do
		local data = getData(player)
		if data then
			task.spawn(callback, player, data)
		end
	end
end

return InventoryService
