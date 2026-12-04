--!strict
-- 0.47A GDE-G02 noncombat utility magic: the marked world fixtures the six
-- utility spells work on (Config/Spells mode "Fixture", `fixture` = a Kinds
-- key). Fixtures are BaseParts tagged MagicFixture (Shared/Util/MapTags)
-- with attribute Fixture = kind; FixtureService owns their runtime state,
-- Util/FixtureRules holds the pure rules, MapBuilderService places them from
-- a layout's `fixtures` list (Config/Layouts/Hollowmere).
--
-- Every fixture spell, server-checked (FixtureService:Use): target is a
-- tagged fixture of the spell's kind, within Range (+ Tolerance) of the
-- caster, in line of sight; Access "public" (default) or "private" (only
-- when the caster may already loot and the fixture's building is open).
-- A fixture spell never creates a crime, never touches another player,
-- never changes an inventory; a persistent grant (rune lore) happens once.
--
-- Numbers marked [DEFAULT] (0.47 autonomous design); range 12 and the
-- light / clue seconds are the bible's (Utility_Magic_6).

export type KindDef = {
	spell: string, -- Config/Spells id that works on this kind
	sign: string, -- Config/Strings key of the floating label
}

local Kinds: { [string]: KindDef } = {
	Illuminate = { spell = "KindleLantern", sign = "Fixture.Sign.Illuminate" }, -- marked public lantern
	Levitate = { spell = "LiftFixture", sign = "Fixture.Sign.Levitate" }, -- marked unoccupied puzzle object
	Detect = { spell = "DetectResonance", sign = "Fixture.Sign.Detect" }, -- marked survey object
	Restore = { spell = "MendFixture", sign = "Fixture.Sign.Restore" }, -- marked damaged public fixture
	RuneRead = { spell = "ReadRune", sign = "Fixture.Sign.RuneRead" }, -- marked inscription
	Ground = { spell = "GroundConduit", sign = "Fixture.Sign.Ground" }, -- marked event conductor
}
for _, def in Kinds do
	table.freeze(def)
end

return table.freeze({
	Kinds = table.freeze(Kinds),
	Range = 12, -- studs from the caster (bible)
	-- Server slack on the range check (latency, part size): measured from the
	-- caster's root to the nearest point of the fixture. [DEFAULT]
	Tolerance = 3,
	LightSeconds = 30, -- Kindle Lantern (bible)
	Light = table.freeze({ brightness = 2.5, range = 26, color = Color3.fromRGB(255, 200, 120) }), -- [DEFAULT]
	ClueSeconds = 6, -- Detect Resonance glyph (bible)
	RuneSeconds = 10, -- how long a read rune's text floats for its reader [DEFAULT]
	LiftSeconds = 1.2, -- Lift Fixture glide to the next socket [DEFAULT]
	-- A character this close to the lifted object or its destination socket
	-- (nearest point of the part) blocks the lift. [DEFAULT]
	OccupiedPadding = 4,
	DefaultRepairSteps = 3, -- Mend Fixture casts to finish a repair [DEFAULT]
	DefaultGroundSteps = 2, -- Ground Conduit casts to settle a charged conductor [DEFAULT]
	-- Conductors charge on their own: 240-360 s after a charge ends the next
	-- one starts and lasts 120 s unless grounded first; a new server starts
	-- them charged so the first visitors meet the barrier. [DEFAULT]
	Charge = table.freeze({ minEvery = 240, maxEvery = 360, duration = 120, startCharged = true }),
})
