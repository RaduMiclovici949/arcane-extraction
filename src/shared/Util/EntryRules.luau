--!strict
-- 0.48 founder amendment (Entry048, docs/audits/0.48/ENTRY.md): the pure
-- rules of the new character flow
--   Main Menu -> Character Selection -> Lineage Awakening Chamber ->
--   School Selection -> protected prologue -> Wizard's Tavern.
-- Shared by IdentityService (server, the owner of Identity.Creation) and the
-- entry controllers (client, display only).
--
-- Creation stage (save v35 Identity.Creation):
--   "Awaken"  the free initial roll is decided (or about to be) but not shown
--   "School"  awakened; the school is chosen next
--   "Done"    creation finished (every profile that had a lineage before v35)
-- The no-re-roll rule: the free initial roll happens only while the save has
-- no lineage (needsRoll). The roll is saved before it can be revealed; the
-- press in the chamber only reveals the saved result, so reconnecting,
-- cancelling or restarting re-shows the same lineage and never rolls again.

local Shared = script.Parent.Parent
local Lineages = require(Shared.Config.Lineages)
local Rarity = require(Shared.Config.Rarity)
local IdentityConfig = require(Shared.Config.Identity)

local EntryRules = {}

export type Stage = "Awaken" | "School" | "Done"

EntryRules.Stages = table.freeze({ "Awaken", "School", "Done" } :: { Stage })

local VALID: { [string]: Stage } = { Awaken = "Awaken", School = "School", Done = "Done" }

-- The stage a save's Identity is in. No lineage = not awakened, whatever the
-- field says; a lineage with a missing or unknown stage = finished (a damaged
-- or pre-v35 value can never become a second free roll).
function EntryRules.stage(identity: any): Stage
	if type(identity) ~= "table" then
		return "Done"
	end
	local lineage = identity.Lineage
	if type(lineage) ~= "string" or lineage == "" then
		return "Awaken"
	end
	local creation = identity.Creation
	return if type(creation) == "string" and VALID[creation] then VALID[creation] else "Done"
end

-- True only when this save has never had a lineage: the one free initial roll.
function EntryRules.needsRoll(identity: any): boolean
	return type(identity) == "table" and (type(identity.Lineage) ~= "string" or identity.Lineage == "")
end

-- The stage machine. Events:
--   "Awaken"     the chamber press (Awaken -> School, or Done when no school
--                step is open: school learning off or a school already chosen)
--   "School"     the school was chosen (School -> Done)
--   "SchoolGone" the school step no longer applies (School -> Done)
-- Any other pair leaves the stage unchanged.
function EntryRules.advance(stage: Stage, event: string, schoolOpen: boolean?): Stage
	if stage == "Awaken" and event == "Awaken" then
		return if schoolOpen then "School" else "Done"
	end
	if stage == "School" and (event == "School" or event == "SchoolGone") then
		return "Done"
	end
	return stage
end

-- Should the main menu open on this arrival? Studio: always. A character
-- still in creation: always (creation can only finish there). Otherwise the
-- first arrival of a session only, not a teleport from our own places.
function EntryRules.showMenu(studio: boolean, teleported: boolean, stage: Stage): boolean
	if studio or stage ~= "Done" then
		return true
	end
	return not teleported
end

---------------------------------------------------------------------------
-- The free initial roll: a rarity by its odds, then a lineage of that rarity
-- uniformly (the same two steps as every other lineage roll).

export type Odds = { [string]: number }

export type Row = { rarity: string, percent: number, each: number, ids: { string } }

-- Rarity rows in Config/Rarity order (0 % rarities left out), each with the
-- chance of every single lineage in it.
function EntryRules.rows(odds: Odds?): { Row }
	local table_ = odds or IdentityConfig.InitialRollOdds
	local byRarity: { [string]: Row } = {}
	for _, lineage in Lineages.List do
		local percent = table_[lineage.rarity] or 0
		if percent > 0 then
			local row = byRarity[lineage.rarity]
			if not row then
				row = { rarity = lineage.rarity, percent = percent, each = 0, ids = {} }
				byRarity[lineage.rarity] = row
			end
			table.insert(row.ids, lineage.id)
		end
	end
	local out: { Row } = {}
	for _, rarity in Rarity.Order do
		local row = byRarity[rarity]
		if row then
			row.each = row.percent / #row.ids
			table.insert(out, row)
		end
	end
	return out
end

-- The exact percent chance of one lineage (0 when it cannot come out).
function EntryRules.chance(lineageId: string, odds: Odds?): number
	for _, row in EntryRules.rows(odds) do
		if table.find(row.ids, lineageId) then
			return row.each
		end
	end
	return 0
end

-- The total of the rarity odds (100 for a valid table).
function EntryRules.total(odds: Odds?): number
	local sum = 0
	for _, row in EntryRules.rows(odds) do
		sum += row.percent
	end
	return sum
end

-- Server only: the free initial roll.
function EntryRules.roll(rng: Random, odds: Odds?): string
	local rows = EntryRules.rows(odds)
	local total = 0
	for _, row in rows do
		total += row.percent
	end
	local pick = rng:NextNumber() * total
	local chosen = rows[#rows]
	for _, row in rows do
		pick -= row.percent
		if pick < 0 then
			chosen = row
			break
		end
	end
	return chosen.ids[rng:NextInteger(1, #chosen.ids)]
end

-- "1.43%", "0.143%" (three significant figures under 1 %).
function EntryRules.formatPercent(percent: number): string
	if percent >= 10 then
		return string.format("%.1f%%", percent)
	elseif percent >= 1 then
		return string.format("%.2f%%", percent)
	end
	return string.format("%.3f%%", percent)
end

-- 700 for 1/700 (the "1 in N" form), or nil when it isn't a whole number.
function EntryRules.oneIn(percent: number): number?
	if percent <= 0 then
		return nil
	end
	local n = 100 / percent
	local rounded = math.floor(n + 0.5)
	return if math.abs(n - rounded) < 1e-6 then rounded else nil
end

---------------------------------------------------------------------------
-- Slots

-- Character slots: the shown count and how many work (one persistent
-- character; the rest are marked "later update").
function EntryRules.characterSlots(): (number, number)
	return IdentityConfig.CharacterSlots, IdentityConfig.CharacterSlotsUsable
end

-- Lineage slots: the active lineage plus the Essence Archive capacity
-- (a new character: 1 + ArchiveBase = 3).
function EntryRules.lineageSlots(archiveCapacity: number): number
	return 1 + math.max(0, archiveCapacity)
end

---------------------------------------------------------------------------
-- School preview

-- Representative spells of a school: its starter first, then the school's
-- lowest-tier spells by name, up to `limit` (default 4). `spells` is
-- Config/Spells (id -> def).
function EntryRules.schoolSpells(
	schoolId: string,
	starter: string?,
	spells: { [string]: any },
	limit: number?
): { string }
	local pool = {}
	for id, def in spells do
		if def.element == schoolId and id ~= starter and def.source ~= "Issued" and def.kind ~= "Police" then
			table.insert(pool, def)
		end
	end
	table.sort(pool, function(a, b)
		if a.tier ~= b.tier then
			return a.tier < b.tier
		end
		return a.displayName < b.displayName
	end)
	local out: { string } = {}
	if starter and spells[starter] then
		table.insert(out, starter)
	end
	for _, def in pool do
		if #out >= (limit or 4) then
			break
		end
		table.insert(out, def.id)
	end
	return out
end

return EntryRules
