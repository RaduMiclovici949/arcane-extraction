--!strict
-- Stat modifier engine (0.25 WP6). Pure, shared, unit-tested.
--
-- A modifier is { source, stat, value }:
--   source : stable id of where it comes from, e.g. "gear:3:Wand:OakWand".
--            Future sources use their own prefix ("race:", "path:",
--            "mastery:", "prestige:", "premium:") once their specs exist;
--            nothing grants them in 0.25.
--   stat   : a key of Config/GearStats.Rules; its rule decides the group:
--            Mult (multiply, default 1), Add (sum, default 0), Flag (any true).
-- combine() is deterministic: modifiers are sorted by (source, stat) first,
-- so the result never depends on table order. It rejects (and reports) a
-- second modifier for the same (source, stat), unknown stats and non-finite
-- or wrong-type values; the rest still combine. Optional caps clamp a stat
-- to [min, max] after combining (no caps are configured in 0.25).
--
-- Persistent sources (gear, later race / path / ...) go through here.
-- Transient effects (buffs, slows, shields) stay in StatusService; they are
-- not part of a player's power snapshot.

export type Rule = "Mult" | "Add" | "Flag"
export type Modifier = { source: string, stat: string, value: any }
export type Problem = { source: string, stat: string, problem: string }
export type Cap = { min: number?, max: number? }

local Modifiers = {}

function Modifiers.default(rule: Rule): any
	return if rule == "Mult" then 1 elseif rule == "Add" then 0 else false
end

local function finite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function Modifiers.combine(
	modifiers: { Modifier },
	rules: { [string]: Rule },
	caps: { [string]: Cap }?
): ({ [string]: any }, { Problem })
	local sorted = table.clone(modifiers)
	table.sort(sorted, function(a, b)
		if a.source ~= b.source then
			return a.source < b.source
		end
		return a.stat < b.stat
	end)
	local result: { [string]: any } = {}
	local problems: { Problem } = {}
	local seen: { [string]: boolean } = {}
	for _, mod in sorted do
		local rule = rules[mod.stat]
		local key = `{mod.source}|{mod.stat}`
		if type(mod.source) ~= "string" or mod.source == "" then
			table.insert(
				problems,
				{ source = tostring(mod.source), stat = tostring(mod.stat), problem = "missing source" }
			)
		elseif not rule then
			table.insert(problems, { source = mod.source, stat = tostring(mod.stat), problem = "unknown stat" })
		elseif seen[key] then
			table.insert(problems, { source = mod.source, stat = mod.stat, problem = "duplicate source" })
		elseif rule == "Flag" and type(mod.value) ~= "boolean" then
			table.insert(problems, { source = mod.source, stat = mod.stat, problem = "flag must be true/false" })
		elseif rule ~= "Flag" and not finite(mod.value) then
			table.insert(problems, { source = mod.source, stat = mod.stat, problem = "value must be a finite number" })
		else
			seen[key] = true
			local current = if result[mod.stat] ~= nil then result[mod.stat] else Modifiers.default(rule :: Rule)
			if rule == "Mult" then
				result[mod.stat] = current * mod.value
			elseif rule == "Add" then
				result[mod.stat] = current + mod.value
			else
				result[mod.stat] = (current :: boolean) or mod.value == true
			end
		end
	end
	for stat, cap in (caps or {}) :: { [string]: Cap } do
		local value = result[stat]
		if type(value) == "number" then
			if cap.min and value < cap.min then
				result[stat] = cap.min
			elseif cap.max and value > cap.max then
				result[stat] = cap.max
			end
		end
	end
	return result, problems
end

-- Modifiers from equipped gear: each equipped Armor / Bag / Wand / Trinket's
-- trait (the instance's own, else its template's). Spells carry no traits.
-- 0.47 F crafted gear: the spell stats a school-scoped trait (`school`,
-- Config/CraftedGear047F) applies only to spells of that element.
Modifiers.SchoolStats = table.freeze({
	manaCost = true,
	cooldown = true,
	spellDamage = true,
	projectileRange = true,
	healPower = true,
	critChance = true,
})

-- `school` (0.47 F): the spell element being cast, or nil for the global
-- stats. A school-scoped trait's spell stats join only its own school.
function Modifiers.fromGear(
	equipped: any,
	traits: { [string]: any },
	traitOf: (item: any) -> string?,
	school: string?
): { Modifier }
	local list: { Modifier } = {}
	-- The slot index in the source id keeps 0.2's combine order exactly
	-- (Armor, Bag, Wand, Trinket), so results match bit for bit.
	for index, slot in { "Armor", "Bag", "Wand", "Trinket" } do
		local item = equipped and equipped[slot]
		local traitId = item and traitOf(item)
		local trait = traitId and traits[traitId]
		if trait then
			for stat, value in trait.mods do
				if trait.school == nil or not Modifiers.SchoolStats[stat] or trait.school == school then
					table.insert(list, { source = `gear:{index}:{slot}:{traitId}`, stat = stat, value = value })
				end
			end
		end
	end
	return list
end

return Modifiers
