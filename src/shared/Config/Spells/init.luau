--!strict
-- Single source of truth for spell stats (CONTENT_T1 §1, UPDATE_0.2 WP1).
-- Server uses it for authority, client for prediction/UI. Balance changes
-- happen ONLY in the element files next to this one; this module merges
-- them, checks every spell has what its kind needs, and freezes the result.
--
-- A spell is a KIND plus parameters. Each kind has one server handler in
-- src/server/Spells/<Kind>.luau:
--   Projectile : flies, hits the first target (pierce, homing, gravity arc,
--                pellets, chain, impact radius, breach)
--   Status     : a Projectile whose point is its statuses (Hex, Silence...)
--   Beam       : held channel; manaCost is PER SECOND, damage is PER SECOND
--   Area       : instant or delayed burst at the caster or the aim point
--   Zone       : lasts `duration`, ticks every second
--   Wall       : server-spawned wall part
--   Shield     : absorbs damage (CombatService) or reflects (Reflect status)
--   Dash/Teleport : moves the caster; server checks distance + line of sight
--   Self       : statuses on the caster (or an ally you aim at, allyTarget)
--   Summon     : temporary server-owned decoy / owl / trap
--   Utility    : Knock, Telekinesis, Dispel, 0.47A Crossing / Illuminate / Decoy,
--                and mode "Fixture": noncombat utility on tagged world fixtures
--                (`fixture` = Config/Fixtures.Kinds key, FixtureService)
--   SingleUse  : burns the equipped tome when it triggers
--   Police     : only in the police-issued loadout (Config/Roles)
-- "Payload" fields (damage, statuses, knockback...) apply to every target hit.
-- color/size are placeholder VFX so a polish pass can swap effects later.

local Types = require(script.Types)

export type Element = Types.Element
export type Kind = Types.Kind
export type Source = Types.Source
export type StatusApply = Types.StatusApply
export type SpellDef = Types.SpellDef
export type Strike = Types.Strike
export type Wake = Types.Wake

local Statuses = require(script.Parent.Statuses)
local Fixtures = require(script.Parent.Fixtures)
local SpellPatterns = require(script.Parent.Parent.Util.SpellPatterns)

local REQUIRED: { [string]: { string } } = {
	Projectile = { "speed", "range", "radius" },
	Status = { "speed", "range", "radius", "statuses" },
	Beam = { "range" },
	Area = { "radius", "center" },
	Zone = { "radius", "center", "duration" },
	Wall = { "length", "height", "thickness", "duration", "castRange" },
	Shield = { "duration" },
	Dash = { "distance" },
	Teleport = { "mode" },
	Self = {},
	Summon = { "mode", "duration" },
	Utility = { "mode" },
	SingleUse = { "mode" },
	Police = { "mode" },
}

local Spells: { [string]: SpellDef } = {}

for _, file in
	{ script.Fire, script.Frost, script.Storm, script.Arcane, script.Shadow, script.Earth, script.Light, script.Extra }
do
	local list = require(file) :: { SpellDef }
	for _, def in list do
		assert(not Spells[def.id], `Duplicate spell id {def.id}`)
		assert(def.tier >= 1 and def.tier <= 4, `Bad tier on spell {def.id}`)
		local required = REQUIRED[def.kind]
		assert(required, `Unknown spell kind {def.kind} on {def.id}`)
		for _, field in required do
			assert((def :: any)[field] ~= nil, `Spell {def.id} ({def.kind}) needs {field}`)
		end
		if def.mode == "Fixture" then
			assert(def.kind == "Utility", `Spell {def.id}: Fixture mode is a Utility spell`)
			assert(def.fixture and Fixtures.Kinds[def.fixture], `Spell {def.id}: unknown fixture {def.fixture}`)
			assert(def.range, `Spell {def.id} (Fixture) needs range`)
		end
		if def.pattern then
			local problem = SpellPatterns.validate(def.pattern :: any)
			assert(not problem, `Spell {def.id} pattern: {problem}`)
		end
		if def.consumeMark and def.consumeMark.status ~= "FrostHold" then
			assert(Statuses[def.consumeMark.status], `Spell {def.id} consumes unknown status {def.consumeMark.status}`)
		end
		if def.statuses then
			for _, status in def.statuses do
				assert(Statuses[status.id], `Spell {def.id} uses unknown status {status.id}`)
				table.freeze(status)
			end
			table.freeze(def.statuses)
		end
		Spells[def.id] = table.freeze(def)
	end
end

return table.freeze(Spells)
