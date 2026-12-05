--!strict
-- 0.48 WP06 loot reveal rules (PX03-051..060, PX04-11..20; Bible §19).
-- Pure and shared: LootRevealController (the find) and LootCeremonyController
-- (after the extraction settlement) draw what these functions decide.
--
-- Honest presentation (PX04-20): a plan is built ONLY from the server's own
-- cards (LootFound) or from the player's stash after settlement. It never adds
-- a card, never shows a rarity other than the one the server sent, never shows
-- an item the player did not get ("near miss"), and never stretches a common
-- find to look rare. Unknown (unidentified) finds keep their rarity teaser
-- only (FA-0.47-07).
--
-- Two stages (PX04-11 / 12):
--   find        anticipation: rarity-scaled card, "Carried: extract to keep
--               it"; Legendary+ get an anticipation glow, never the ceremony
--   settlement  ceremonies(summary, stash): only an Extracted run, only items
--               whose uid is now in the stash (the owner's InventorySnapshot is
--               the verified fact), only Legendary / Mythical / Divine.

local Shared = script.Parent.Parent
local Config = require(Shared.Config.LootPresentation)
local Rarity = require(Shared.Config.Rarity)
local LootTables = require(Shared.Config.LootTables)
local ItemRules = require(script.Parent.ItemRules)
local Identification = require(script.Parent.Identification)

local LootPresentation = {}

local function rank(rarity: string?): number
	return (if rarity then table.find(Rarity.Order, rarity :: any) else nil) or 1
end
LootPresentation.rank = rank

-- The container family of a ContainerType attribute (PX03-051).
function LootPresentation.family(containerType: any): (string, Config.Family)
	local name = if type(containerType) == "string" then Config.ContainerFamily[containerType] else nil
	name = name or Config.DefaultFamily
	return name :: string, Config.Families[name :: string]
end

-- The rarity a card may show: the server's value when it is a real rarity,
-- else Common (never upgraded, never invented).
function LootPresentation.shownRarity(card: any): string
	local rarity = type(card) == "table" and card.rarity
	if type(rarity) == "string" and table.find(Rarity.Order, rarity :: any) then
		return rarity
	end
	return "Common"
end

-- Is this find the player's first legitimate discovery of the template?
-- `entries` = the Grimoire states BEFORE the find (the client's snapshot when
-- LootFound arrives: the server records the discovery after sending it).
-- Unknown snapshot or an unidentified find = no claim (honest).
function LootPresentation.isFirst(entries: { [string]: boolean }?, card: any): boolean
	if entries == nil or type(card) ~= "table" or card.u or type(card.id) ~= "string" then
		return false
	end
	return entries[card.id] == nil
end

export type Step = {
	card: any,
	rarity: string,
	seconds: number,
	stagger: number,
	effect: string,
	sound: boolean,
	first: boolean,
	familiar: boolean,
}
export type Plan = { steps: { Step }, more: number }

-- The find-time reveal (PX03-053..056, PX04-15 / 16). Best last, so the
-- reveal builds up; ordinary finds beyond MaxCards fold into "+N more".
function LootPresentation.plan(found: { any }, entries: { [string]: boolean }?): Plan
	local sorted = table.clone(found)
	table.sort(sorted, function(a, b)
		local ra, rb = rank(LootPresentation.shownRarity(a)), rank(LootPresentation.shownRarity(b))
		if ra ~= rb then
			return ra < rb
		end
		return tostring(a.id) < tostring(b.id)
	end)
	local steps: { Step } = {}
	local more = 0
	-- the best MaxCards are shown; the cheapest overflow is summarized
	local skip = math.max(0, #sorted - Config.MaxCards)
	for index, card in sorted do
		if index <= skip then
			more += 1
		else
			local rarity = LootPresentation.shownRarity(card)
			local profile = Config.Reveal[rarity] or Config.Reveal.Common
			local first = LootPresentation.isFirst(entries, card)
			local familiar = entries ~= nil and not first and not card.u
			local seconds = if familiar then profile.repeatSeconds else profile.seconds
			if first then
				seconds += Config.FirstBonusSeconds
			end
			table.insert(steps, {
				card = card,
				rarity = rarity,
				seconds = seconds,
				stagger = profile.stagger,
				effect = profile.effect :: string,
				sound = profile.sound or first,
				first = first,
				familiar = familiar,
			})
		end
	end
	return { steps = steps, more = more }
end

export type Ceremony = { uid: string, id: string, rarity: string, name: string }

-- Ownership ceremonies after a verified extraction (PX04-11 / 12 / 60).
-- `summary` is the run summary (RunEnded, or teleport data: never trusted on
-- its own); `stash` is the server's InventorySnapshot stash. An item counts
-- only when its uid is really in the stash now, its rarity (from the stash
-- instance) is CeremonyFrom or above and it is identified.
function LootPresentation.ceremonies(summary: any, stash: { any }?): { Ceremony }
	local out: { Ceremony } = {}
	if type(summary) ~= "table" or summary.outcome ~= "Extracted" or type(summary.items) ~= "table" then
		return out
	end
	local byUid: { [string]: any } = {}
	for _, item in (stash or {}) :: { any } do
		if type(item) == "table" and type(item.uid) == "string" then
			byUid[item.uid] = item
		end
	end
	local seen: { [string]: boolean } = {}
	for _, entry in summary.items do
		local uid = type(entry) == "table" and entry.uid
		local item = if type(uid) == "string" then byUid[uid] else nil
		if item and not seen[uid] and not Identification.isUnidentified(item) then
			seen[uid] = true
			local rarity = ItemRules.rarityOf(item)
			if rank(rarity) >= rank(Config.CeremonyFrom) then
				table.insert(out, { uid = uid, id = item.id, rarity = rarity, name = Identification.name(item) })
			end
		end
	end
	table.sort(out, function(a, b)
		if rank(a.rarity) ~= rank(b.rarity) then
			return rank(a.rarity) > rank(b.rarity)
		end
		return a.uid < b.uid
	end)
	return out
end

-- PX04-17: can this held item replay its reveal (a recorded discovery the
-- player owns: identified, ReplayFrom rarity or above)?
function LootPresentation.replayable(item: any): boolean
	return type(item) == "table"
		and not Identification.isUnidentified(item)
		and rank(ItemRules.rarityOf(item)) >= rank(Config.ReplayFrom)
end

-- Is every container type mapped to a family (config check helper)?
function LootPresentation.unmappedContainers(): { string }
	local out: { string } = {}
	for id in LootTables.Containers do
		if not Config.ContainerFamily[id] then
			table.insert(out, id)
		end
	end
	table.sort(out)
	return out
end

return table.freeze(LootPresentation)
