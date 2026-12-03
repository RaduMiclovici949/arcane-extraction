--!strict
-- Neighborhood relocation rules (founder FD46-01, 0.46). Pure: the server
-- (RelocationService) decides with it, the House Office window previews with
-- it, Lune tests pin it.
--
-- A player lives in one of the four neighborhoods (save `Property.Neighborhood`).
-- The property clerk moves the WHOLE plot up to a higher-tier neighborhood:
-- property, chests and their contents, buildings, furniture and visit
-- setting stay exactly as they are; only the neighborhood changes, in one
-- step. Moving up needs the target's level gate and the gold of every tier
-- passed (Config/Housing). There is no moving down (nothing to refund) and
-- no move during a run or while a run is still settling. Ascension sends the
-- player back to Willowbrook (FDL R8.12; Util/Ascension).
--
-- The neighborhood governs the tier of home facilities (research, buildings,
-- home shop): `facilityTier` is the higher of the neighborhood tier and the
-- 0.25 house tier, so nothing bought under the earlier rule is taken away.

local Housing = require(script.Parent.Parent.Config.Housing)

local Relocation = {}

export type Neighborhood = typeof(Housing.Neighborhoods[1])

local byId: { [string]: Neighborhood } = {}
for _, hood in Housing.Neighborhoods do
	byId[hood.id] = hood
end
Relocation.ById = table.freeze(byId)
Relocation.Home = Housing.Neighborhoods[1].id

function Relocation.current(data: any): Neighborhood
	local name = data and data.Property and data.Property.Neighborhood
	return byId[name] or byId[Relocation.Home]
end

function Relocation.facilityTier(data: any): number
	local houseTier = data and data.House and data.House.Tier or 0
	if houseTier <= 0 then
		return 0 -- no house yet: nothing to equip with facilities
	end
	return math.max(houseTier, Relocation.current(data).tier)
end

-- Gold to move from the current neighborhood to `target` (every tier passed).
function Relocation.price(data: any, target: Neighborhood): number
	local total = 0
	for _, hood in Housing.Neighborhoods do
		if hood.tier > Relocation.current(data).tier and hood.tier <= target.tier then
			total += hood.price
		end
	end
	return total
end

export type Option = {
	id: string,
	tier: number,
	level: number,
	price: number,
	state: "current" | "lower" | "open" | "level" | "gold",
}

-- Why `data` cannot move to `targetId` now (nil = it can), and the price.
function Relocation.check(data: any, targetId: string): (string?, number)
	local target = byId[targetId]
	if not target then
		return "There is no such neighborhood.", 0
	end
	local here = Relocation.current(data)
	if target.tier <= here.tier then
		return if target.id == here.id
			then `You already live in {here.id}.`
			else "The clerk only arranges moves up to a higher neighborhood.",
			0
	end
	if data.Run then
		return "Finish your expedition first.", 0
	elseif data.Settlements and #data.Settlements > 0 then
		return "A previous expedition is still settling.", 0
	end
	local price = Relocation.price(data, target)
	if (data.Level or 1) < target.level then
		return `{target.id} needs wizard level {target.level}.`, price
	elseif (data.Gold or 0) < price then
		return `Moving to {target.id} costs {price} gold.`, price
	end
	return nil, price
end

function Relocation.options(data: any): { Option }
	local here = Relocation.current(data)
	local out: { Option } = {}
	for _, hood in Housing.Neighborhoods do
		local _, price = Relocation.check(data, hood.id)
		local state: any = if hood.id == here.id
			then "current"
			elseif hood.tier < here.tier then "lower"
			elseif (data.Level or 1) < hood.level then "level"
			elseif (data.Gold or 0) < price then "gold"
			else "open"
		table.insert(out, { id = hood.id, tier = hood.tier, level = hood.level, price = price, state = state })
	end
	return out
end

export type Preview = {
	from: string,
	to: string,
	price: number,
	property: string,
	chests: number,
	storedItems: number,
	buildings: number,
	facilityTier: { before: number, after: number },
}

-- What a move would do (shown before the player confirms).
function Relocation.preview(data: any, targetId: string): Preview?
	local target = byId[targetId]
	if not target then
		return nil
	end
	local stored = 0
	local chests = data.Property and data.Property.Chests or {}
	for _, chest in chests do
		stored += #(chest.Items or {})
	end
	local after = table.clone(data)
	after.Property = table.clone(data.Property or {})
	after.Property.Neighborhood = target.id
	return {
		from = Relocation.current(data).id,
		to = target.id,
		price = Relocation.price(data, target),
		property = data.Property and data.Property.Id or "TavernRoom",
		chests = #chests,
		storedItems = stored,
		buildings = #(data.House and data.House.Buildings or {}),
		facilityTier = { before = Relocation.facilityTier(data), after = Relocation.facilityTier(after) },
	}
end

-- Applies a checked move to `data` (gold is spent by the caller, through
-- DataService). Only the neighborhood changes.
function Relocation.apply(data: any, targetId: string)
	assert(byId[targetId], "unknown neighborhood")
	data.Property.Neighborhood = targetId
end

return table.freeze(Relocation)
