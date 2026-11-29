--!strict
-- Gear score = sum of the tiers of every equipped item (DESIGN §7).
-- Bound items (free claims like the starter kit) count as 0, so free gear
-- never pushes a new player out of the beginner map. Pure function: the server computes the score
-- that matters from its own data; the client only uses this for display.

local Items = require(script.Parent.Parent.Config.Items)

local GearScore = {}

export type Equipped = {
	Spells: { any },
	Armor: any,
	Bag: any,
	Wand: any?,
	Trinket: any?,
}

local function tierOf(item: any): number
	if typeof(item) ~= "table" or item.bound then
		return 0
	end
	local template = Items[item.id]
	return if template then template.tier else 0
end

function GearScore.compute(equipped: Equipped): number
	local score = tierOf(equipped.Armor) + tierOf(equipped.Bag) + tierOf(equipped.Wand) + tierOf(equipped.Trinket)
	for _, item in equipped.Spells do
		score += tierOf(item)
	end
	return score
end

return GearScore
