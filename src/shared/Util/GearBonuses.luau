--!strict
-- Gear modifiers added in the 0.3 completion (pure, shared, unit-tested):
--   * set bonus: the first Config/GearSets entry fully equipped (only one);
--   * trinket enhancement scales its numeric trait contributions by
--     Enhancement.trinketScale (Add: value x s; Mult: 1 + (value - 1) x s;
--     flags unchanged), A05;
--   * armor enhancement: +1 HP buffer per plate per level (A04), stat
--     "armorBuffer".

local Config = script.Parent.Parent.Config
local GearSets = require(Config.GearSets)
local GearStats = require(Config.GearStats)
local Items = require(Config.Items)
local Enhancement = require(script.Parent.Enhancement)

export type Modifier = { source: string, stat: string, value: any }

local GearBonuses = {}

function GearBonuses.setBonus(equipped: any): { Modifier }
	local ids: { [string]: boolean } = {}
	for _, slot in { "Armor", "Bag", "Wand", "Trinket" } do
		local item = equipped and equipped[slot]
		if item then
			ids[item.id] = true
		end
	end
	for _, set in GearSets.List do
		local complete = true
		for _, id in set.items do
			complete = complete and ids[id] == true
		end
		if complete then
			local list = {}
			for stat, value in set.mods do
				table.insert(list, { source = `set:{set.id}`, stat = stat, value = value })
			end
			return list
		end
	end
	return {}
end

-- Scales the trinket's trait modifiers in place by its enhancement level.
function GearBonuses.scaleTrinket(modifiers: { Modifier }, equipped: any)
	local trinket = equipped and equipped.Trinket
	local level = trinket and trinket.e or 0
	if level <= 0 then
		return
	end
	local scale = Enhancement.trinketScale(level)
	for _, mod in modifiers do
		if string.sub(mod.source, 1, 15) == "gear:4:Trinket:" and type(mod.value) == "number" then
			local rule = (GearStats.Rules :: any)[mod.stat]
			if rule == "Add" then
				mod.value *= scale
			elseif rule == "Mult" then
				mod.value = 1 + (mod.value - 1) * scale
			end
		end
	end
end

function GearBonuses.armorBuffer(equipped: any): number
	local armor = equipped and equipped.Armor
	if not armor or not armor.e then
		return 0
	end
	local template = Items[armor.id]
	return Enhancement.armorBuffer(template and template.plates or 0, armor.e)
end

return GearBonuses
