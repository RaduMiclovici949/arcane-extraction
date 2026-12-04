--!strict
-- 0.46 GC.D.13: the disclosed penalties of cursed valuables (Config/Items
-- `curse`). Pure; CurseService applies them, the client shows the same text.
-- No silent curses: a cleansed item has no penalty, and every penalty has a
-- text shown at reveal, at pickup and in item info.

local CursedEquipment = require(script.Parent.Parent.Config.CursedEquipment)
local Text = require(script.Parent.Text)

local CurseRules = {}

CurseRules.PulseSeconds = 15 -- Screaming Skull [DEFAULT]
CurseRules.LureSeconds = 10 -- Hollow Heart [DEFAULT]

export type Active = {
	noise: number, -- noise radius multiplier
	speed: number, -- walk speed multiplier
	regen: number, -- mana regen multiplier
	pulse: number, -- noise radius every PulseSeconds (0 = none)
	lure: number, -- creature lure radius every LureSeconds (0 = none)
	names: { string },
}

-- The penalty text of an item (nil = not cursed or cleansed).
function CurseRules.text(item: any, items: any): string?
	local template = items[item.id]
	if not template or not template.cursed or item.cleansed then
		return nil
	end
	return if template.curse then template.curse.text else "Cursed: it glows, so you can be seen through walls."
end

-- Combined penalties of everything carried: factors multiply, radii take the largest.
function CurseRules.active(carried: { any }, items: any): Active
	local active: Active = { noise = 1, speed = 1, regen = 1, pulse = 0, lure = 0, names = {} }
	for _, item in carried do
		local template = items[item.id]
		local curse = template and template.cursed and not item.cleansed and template.curse
		if curse then
			table.insert(active.names, template.displayName)
			if curse.kind == "Noise" then
				active.noise *= curse.amount
			elseif curse.kind == "Slow" then
				active.speed *= curse.amount
			elseif curse.kind == "ManaRegen" then
				active.regen *= curse.amount
			elseif curse.kind == "Pulse" then
				active.pulse = math.max(active.pulse, curse.amount)
			elseif curse.kind == "Lure" then
				active.lure = math.max(active.lure, curse.amount)
			end
		end
	end
	return active
end

-- 0.47 C02: cursed EQUIPMENT (Config/CursedEquipment). Its entry while the
-- curse still acts (nil = not cursed, cleansed, or its template isn't in
-- the catalogue yet).
function CurseRules.equipmentEntry(item: any, items: any): CursedEquipment.Entry?
	if type(item) ~= "table" or item.cleansed then
		return nil
	end
	local entry = CursedEquipment.ByItem[item.id]
	return if entry and items[item.id] then entry else nil
end

-- The disclosed penalty text of a cursed gear item (nil = none).
function CurseRules.equipmentText(item: any, items: any): string?
	local entry = CurseRules.equipmentEntry(item, items)
	if not entry then
		return nil
	end
	return Text.format(CursedEquipment.TextKey[entry.penalty.kind], { amount = entry.penalty.amount })
end

-- Penalty modifiers (Util/Modifiers shape) of the equipped cursed gear.
function CurseRules.equipmentModifiers(equipped: any, items: any): { { source: string, stat: string, value: number } }
	local list = {}
	for _, slot in { "Armor", "Wand", "Trinket" } do
		local entry = CurseRules.equipmentEntry(equipped and equipped[slot], items)
		if entry then
			table.insert(list, { source = `curse:{slot}`, stat = entry.penalty.stat, value = entry.penalty.value })
		end
	end
	return list
end

return CurseRules
