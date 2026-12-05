--!strict
-- 0.48 founder amendment, Inventory lane (docs/audits/0.48/INVENTORY.md):
-- the pure rules behind the inventory / equipment and spell screens. Shared,
-- unit-tested (tests/Inventory048). Reads only what the client already holds
-- (InventorySnapshot, StorageSnapshot, SpellbookSnapshot, MasterySnapshot,
-- the RunState / SigilArmed attributes); decides nothing the server decides.
--   pack(items, capacity, columns, sized)   item grid cells (2-slot items
--                                           span two cells), free / over
--   gearSlots(equipped)                     the four single gear slots
--   spellSlots(equipped, unlocked)          hotbar slots: filled / empty /
--                                           locked (+ why: research or an
--                                           extra slot entitlement)
--   fate(location, item, ctx)               what death / arrest would do
--                                           (DESIGN §0: Ghost protected, Red
--                                           loses equipped + carried, arrest
--                                           keeps what you brought, pouch
--                                           survives death, vaults never lost,
--                                           Restoration Sigils, bound = free)
--   actions(location, item, ctx)            the applicable intents (the
--                                           server still checks every one)
--   spellState(spellId, ctx) / masteryRank  the spell screen's states
-- Kind lists mirror the server's Util/StorageRules (a test pins them equal).

local Shared = script.Parent.Parent
local Items = require(Shared.Config.Items)
local PlayerConfig = require(Shared.Config.Player)
local Research = require(Shared.Config.Research)
local Progression03 = require(Shared.Config.Progression03)
local ItemRules = require(script.Parent.ItemRules)

local InventoryLayout = {}

-- The equipment architecture (save `Equipped`): Spells[] + these four.
InventoryLayout.GearKinds = table.freeze({ "Wand", "Armor", "Trinket", "Bag" })
InventoryLayout.EquipKinds = table.freeze({ Spell = true, Wand = true, Armor = true, Trinket = true, Bag = true })
-- Server Util/StorageRules (pinned equal by tests/Inventory048).
InventoryLayout.PouchKinds = table.freeze({ Valuable = true, Key = true, Consumable = true, Unlock = true })
InventoryLayout.EternalKinds = table.freeze({ Valuable = true, Armor = true, Wand = true, Trinket = true, Bag = true })
-- Consumable effects that need an aim point (used from the HUD quick slots, not the menu).
InventoryLayout.AimedEffects = table.freeze({ Spell = true, RouteMark = true })

---------------------------------------------------------------------------
-- Grids
---------------------------------------------------------------------------

export type Cell = { kind: "item" | "empty", item: any?, col: number, row: number, w: number }
export type Grid = {
	cells: { Cell },
	columns: number,
	rows: number,
	capacity: number,
	used: number, -- capacity units taken (slots when sized, items otherwise)
	free: number,
	over: number, -- units beyond capacity (never negative)
}

-- Lays `items` out on a grid of `columns` in order. `sized` = an item takes
-- ItemRules.slotsOf cells (the bag, where big valuables take two); otherwise
-- each item is one cell (the stash, pouch and vaults count items). Empty
-- cells fill the remaining capacity; a two-cell item that does not fit at
-- the end of a row starts the next row and the gap is drawn as free space.
function InventoryLayout.pack(items: { any }, capacity: number, columns: number, sized: boolean?): Grid
	local cols = math.max(1, math.floor(columns))
	local cells: { Cell } = {}
	local used = 0
	for _, item in items do
		used += if sized then ItemRules.slotsOf(item) else 1
	end
	local budget = math.max(0, capacity - used)
	local col, row = 1, 1
	local function advance(w: number)
		col += w
		if col > cols then
			col = 1
			row += 1
		end
	end
	for _, item in items do
		local width = math.clamp(if sized then ItemRules.slotsOf(item) else 1, 1, cols)
		if col + width - 1 > cols then
			while col <= cols do
				if budget > 0 then
					budget -= 1
					table.insert(cells, { kind = "empty", col = col, row = row, w = 1 })
				end
				col += 1
			end
			col = 1
			row += 1
		end
		table.insert(cells, { kind = "item", item = item, col = col, row = row, w = width })
		advance(width)
	end
	while budget > 0 do
		budget -= 1
		table.insert(cells, { kind = "empty", col = col, row = row, w = 1 })
		advance(1)
	end
	local rows = if col == 1 then row - 1 else row
	return {
		cells = cells,
		columns = cols,
		rows = math.max(rows, 0),
		capacity = capacity,
		used = used,
		free = math.max(0, capacity - used),
		over = math.max(0, used - capacity),
	}
end

---------------------------------------------------------------------------
-- Equipment slots
---------------------------------------------------------------------------

export type SlotState = "Filled" | "Empty" | "Locked"
export type Slot = {
	kind: string, -- "Spell" | "Wand" | "Armor" | "Trinket" | "Bag"
	index: number,
	state: SlotState,
	item: any?,
	lock: string?, -- "Research" | "Entitlement"
	research: string?, -- the research project's display name (Locked by Research)
}

function InventoryLayout.gearSlots(equipped: any): { Slot }
	local out: { Slot } = {}
	for _, kind in InventoryLayout.GearKinds do
		local item = equipped and equipped[kind]
		table.insert(out, {
			kind = kind,
			index = 1,
			state = if type(item) == "table" then "Filled" else "Empty",
			item = if type(item) == "table" then item else nil,
		})
	end
	return out
end

-- Why spell slot `index` is locked: the research that opens it (Third /
-- Fourth Circle, Config/Research `unlocksSpellSlots`), else an extra spell
-- slot entitlement (Config/Player.MaxSpellSlots, InventoryService).
function InventoryLayout.lockReason(index: number): (string, string?)
	local best: any = nil
	for _, def in Research.List do
		local opens = (def :: any).unlocksSpellSlots
		if type(opens) == "number" and opens >= index and (best == nil or opens < best.unlocksSpellSlots) then
			best = def
		end
	end
	if best then
		return "Research", best.displayName
	end
	return "Entitlement", nil
end

function InventoryLayout.spellSlots(equipped: any, unlocked: number): { Slot }
	local out: { Slot } = {}
	local spells = (equipped and equipped.Spells) or {}
	for index = 1, PlayerConfig.MaxSpellSlots do
		local item = spells[index]
		if index > unlocked then
			local lock, research = InventoryLayout.lockReason(index)
			table.insert(out, { kind = "Spell", index = index, state = "Locked", lock = lock, research = research })
		else
			table.insert(out, {
				kind = "Spell",
				index = index,
				state = if type(item) == "table" then "Filled" else "Empty",
				item = if type(item) == "table" then item else nil,
			})
		end
	end
	return out
end

-- The first unlocked empty spell slot (else 1): where "Equip" puts a tome.
function InventoryLayout.firstFreeSpellSlot(equipped: any, unlocked: number): number
	local spells = (equipped and equipped.Spells) or {}
	for index = 1, unlocked do
		if type(spells[index]) ~= "table" then
			return index
		end
	end
	return 1
end

-- The equipped item an item would replace (for the comparison), or nil.
function InventoryLayout.equippedFor(equipped: any, item: any, unlocked: number): any?
	local template = Items[item.id]
	if not template or not InventoryLayout.EquipKinds[template.kind] or not equipped then
		return nil
	end
	if template.kind == "Spell" then
		local slot = (equipped.Spells or {})[InventoryLayout.firstFreeSpellSlot(equipped, unlocked)]
		return if type(slot) == "table" then slot else nil
	end
	local current = equipped[template.kind]
	return if type(current) == "table" then current else nil
end

---------------------------------------------------------------------------
-- Carry capacity
---------------------------------------------------------------------------

export type Capacity = { base: number, bag: number, total: number, used: number }

-- Bag slots: Config/Player.BaseCarrySlots + the equipped bag's bagSlots
-- (= snapshot.bagSlots); used counts 2-slot items twice.
function InventoryLayout.carry(snapshot: any): Capacity
	local bag = snapshot.equipped and snapshot.equipped.Bag
	local template = type(bag) == "table" and Items[bag.id] or nil
	local extra = if template and template.bagSlots then template.bagSlots else 0
	local list = if snapshot.inRun then snapshot.carried else snapshot.packed
	return {
		base = PlayerConfig.BaseCarrySlots,
		bag = extra,
		total = tonumber(snapshot.bagSlots) or (PlayerConfig.BaseCarrySlots + extra),
		used = ItemRules.slotsUsed(list or {}),
	}
end

---------------------------------------------------------------------------
-- Protection: what death and arrest would do
---------------------------------------------------------------------------

export type Location = "Equipped" | "Carried" | "Packed" | "Pouch" | "Stash" | "Eternal" | "Recovery"
-- death: Kept | Lost | LostFree (bound starter kit: claim it again free)
--        | Restorable (lost, but your armed Restoration Sigil may return it)
--        | Protected (you are a Ghost: nothing is at risk yet)
--        | NextRun (safe now; at risk once you turn Red on an expedition)
--        | Pending (in the recovery inbox)
-- arrest: Kept | Confiscated | Pending
-- level (one summary colour): Safe | Guarded | AtRisk | Free | Insured | Pending
export type Fate = { death: string, arrest: string, level: string }
export type FateCtx = {
	inRun: boolean?,
	state: string?, -- RunState attribute: "Ghost" | "Red" | "Police"
	brought: { [string]: boolean }?, -- uids brought into this run (kept on arrest)
	sigilArmed: boolean?,
}

local function lostFate(item: any, brought: boolean, ctx: FateCtx): string
	if item.bound then
		return "LostFree"
	elseif ctx.sigilArmed and brought then
		return "Restorable"
	end
	return "Lost"
end

local function levelOf(death: string, arrest: string): string
	if death == "Pending" then
		return "Pending"
	elseif death == "Lost" or arrest == "Confiscated" then
		return "AtRisk"
	elseif death == "LostFree" then
		return "Free"
	elseif death == "Restorable" then
		return "Insured"
	elseif death == "Protected" or death == "NextRun" then
		return "Guarded"
	end
	return "Safe"
end

function InventoryLayout.fate(location: Location | string, item: any, ctx: FateCtx): Fate
	local death, arrest = "Kept", "Kept"
	local inRun = ctx.inRun == true
	local brought = ctx.brought ~= nil and ctx.brought[item.uid] == true
	local police = ctx.state == "Police"
	local red = ctx.state == "Red"
	if location == "Recovery" then
		death, arrest = "Pending", "Pending"
	elseif location == "Equipped" then
		-- arrest keeps equipped gear; death as a Red loses it
		if not inRun then
			death = "NextRun"
		elseif police then
			death = "Kept"
		elseif red then
			death = lostFate(item, true, ctx)
		else
			death = "Protected"
		end
	elseif location == "Packed" then
		death = "NextRun" -- packed items are brought in: kept on arrest
	elseif location == "Carried" then
		if not police then
			arrest = if brought then "Kept" else "Confiscated"
			death = if red then lostFate(item, brought, ctx) else "Protected"
		end
	elseif location == "Pouch" then
		-- the Soulbound Pouch survives death; on arrest, what was found this run goes
		if inRun and not police and not brought then
			arrest = "Confiscated"
		end
	end
	return { death = death, arrest = arrest, level = levelOf(death, arrest) }
end

---------------------------------------------------------------------------
-- Actions (intents the screen offers; the server re-checks every one)
---------------------------------------------------------------------------

export type ActionCtx = {
	inRun: boolean?,
	hub: boolean?, -- Tavern / home (stash and vaults reachable outside a run)
	map: boolean?, -- an expedition place (use / drop from the bag)
	storage: boolean?, -- StorageSnapshot live (ExtraStorage)
	pouchFree: number?,
	eternalFree: number?,
	studyable: { [string]: boolean }?, -- tome uids the Spellbook says you can study
}

local function kindOf(item: any): string?
	local template = Items[item.id]
	return template and template.kind
end

function InventoryLayout.canPouch(item: any): boolean
	local kind = kindOf(item)
	return kind ~= nil and InventoryLayout.PouchKinds[kind] == true and ItemRules.slotsOf(item) <= 1
end

function InventoryLayout.canEternal(item: any): boolean
	local kind = kindOf(item)
	return kind ~= nil and not item.bound and InventoryLayout.EternalKinds[kind] == true
end

local function usable(item: any): boolean
	local template = Items[item.id]
	return template ~= nil
		and template.kind == "Consumable"
		and template.consumable ~= nil
		and not InventoryLayout.AimedEffects[template.consumable.effect]
end

-- Action ids: Equip, Unequip, Pack, Unpack, ToPouch, FromPouch, ToEternal,
-- FromEternal, Use, Drop, Study, Claim. Unidentified items can only move.
function InventoryLayout.actions(location: Location | string, item: any, ctx: ActionCtx): { string }
	local out: { string } = {}
	local inRun = ctx.inRun == true
	local kind = kindOf(item)
	local equippable = kind ~= nil and InventoryLayout.EquipKinds[kind] == true and not item.u
	local safe = ctx.hub == true and not inRun -- stash, vaults and repacking
	if location == "Equipped" then
		if not inRun then
			table.insert(out, "Unequip")
		end
	elseif location == "Stash" then
		if safe then
			if equippable then
				table.insert(out, "Equip")
			end
			table.insert(out, "Pack")
			if ctx.storage and (ctx.eternalFree or 0) > 0 and InventoryLayout.canEternal(item) then
				table.insert(out, "ToEternal")
			end
			if ctx.studyable and ctx.studyable[item.uid] then
				table.insert(out, "Study")
			end
		end
	elseif location == "Packed" then
		if not inRun then
			table.insert(out, "Unpack")
		end
	elseif location == "Carried" then
		if inRun then
			if equippable then
				table.insert(out, "Equip")
			end
			if ctx.map and usable(item) then
				table.insert(out, "Use")
			end
			if ctx.storage and (ctx.pouchFree or 0) > 0 and InventoryLayout.canPouch(item) then
				table.insert(out, "ToPouch")
			end
			if ctx.map and not item.bound then
				table.insert(out, "Drop")
			end
		end
	elseif location == "Pouch" then
		if ctx.storage and (inRun or ctx.hub) then
			table.insert(out, "FromPouch")
		end
	elseif location == "Eternal" then
		if ctx.storage and safe then
			table.insert(out, "FromEternal")
		end
	elseif location == "Recovery" then
		if safe then
			table.insert(out, "Claim")
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Spells
---------------------------------------------------------------------------

-- Mastery rank 1..6 from mastery XP (Config/Progression03.MasteryRanks).
function InventoryLayout.masteryRank(xp: number?): number
	local rank = 1
	for index, need in Progression03.MasteryRanks do
		if (xp or 0) >= need then
			rank = index
		end
	end
	return rank
end

export type SpellCtx = {
	equipped: { [string]: boolean }, -- spell ids on the hotbar
	learned: { [string]: boolean }?, -- nil = the Spellbook is not known here (expedition)
	held: { [string]: boolean }?, -- spell ids of tomes you hold (stash / bag)
	studyable: { [string]: boolean }?, -- spell ids of tomes you can study now
	mastery: { [string]: number }?, -- spell id -> mastery XP
}
-- Equipped | Studyable | Learned | Held (a tome you hold but have not learned)
-- | Unknown (Spellbook not loaded) | Locked (not learned)
export type SpellState = { state: string, mastered: boolean, rank: number }

function InventoryLayout.spellState(spellId: string, ctx: SpellCtx): SpellState
	local rank = InventoryLayout.masteryRank(ctx.mastery and ctx.mastery[spellId])
	local state = "Locked"
	if ctx.equipped[spellId] then
		state = "Equipped"
	elseif ctx.studyable and ctx.studyable[spellId] then
		state = "Studyable"
	elseif ctx.learned == nil then
		state = if ctx.held and ctx.held[spellId] then "Held" else "Unknown"
	elseif ctx.learned[spellId] then
		state = "Learned"
	elseif ctx.held and ctx.held[spellId] then
		state = "Held"
	end
	return { state = state, mastered = rank > 1, rank = rank }
end

return InventoryLayout
