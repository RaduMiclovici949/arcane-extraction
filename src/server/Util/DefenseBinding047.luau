--!strict
-- 0.47 E (OB-E-14): which hostile a district event defense phase draws, as
-- pure rules (Util/DistrictEventField047 runs them; tests/ItemSeams047E).
--   The phase draws living legal-hunt enemies of its NAMED encounter type:
--   the GDE.Enemy.* type itself when Config/Guards has it (Enemies047 places
--   it at its habitat), else the catalog enemy's runtime type
--   (AuthoredWorld.enemyTypes by mechanic). A chain phase takes the
--   encounter of the predecessor that phase continues.
--   Ward posts are only the stated alternative: one per hostile the phase
--   needs that is NOT near (none of that type alive within DrawRadius, all
--   killed, or Enemies047 off).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Events047 = require(ReplicatedStorage.Shared.Config.Events047)
local Guards = require(ReplicatedStorage.Shared.Config.Guards)

local DefenseBinding = {}

-- The encounter a phase of `def` uses (a chain phase: its predecessor's).
function DefenseBinding.encounterFor(def: Events047.Def, index: number): Events047.Encounter?
	if def.chain and def.predecessors then
		local predecessor = Events047.ById[def.predecessors[index] or def.predecessors[1]]
		return predecessor and predecessor.encounter
	end
	return def.encounter
end

-- The runtime enemy type the phase draws; nil = none (wards only).
-- catalogEnemies: AuthoredCatalog.Enemies; enemyTypes: AuthoredWorld.enemyTypes.
function DefenseBinding.guardTypeFor(
	def: Events047.Def,
	index: number,
	catalogEnemies: { [string]: any },
	enemyTypes: { [string]: string }
): string?
	local encounter = DefenseBinding.encounterFor(def, index)
	if encounter and Guards[encounter.enemy] then
		return encounter.enemy -- 0.47 E seams (OB-E-08): the named GDE.Enemy type itself
	end
	local enemy = encounter and catalogEnemies[encounter.enemy]
	return enemy and enemyTypes[enemy.mechanic]
end

-- Ward posts a phase that needs `need` hostiles gets when `drawn` of its
-- named type were found near: only the missing ones.
function DefenseBinding.wardCount(need: number, drawn: number): number
	return math.max(0, need - drawn)
end

return DefenseBinding
