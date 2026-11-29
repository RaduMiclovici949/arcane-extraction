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
--   Utility    : Knock, Telekinesis, Dispel
--   SingleUse  : burns the equipped tome when it triggers
--   Police     : only in the police-issued loadout (Config/Roles)
-- "Payload" fields (damage, statuses, knockback...) apply to every target hit.
-- color/size are placeholder VFX so a polish pass can swap effects later.

export type Element = "Fire" | "Frost" | "Storm" | "Arcane" | "Shadow" | "Earth" | "Light"
export type Kind =
	"Projectile"
	| "Status"
	| "Beam"
	| "Area"
	| "Zone"
	| "Wall"
	| "Shield"
	| "Dash"
	| "Teleport"
	| "Self"
	| "Summon"
	| "Utility"
	| "SingleUse"
	| "Police"
export type Source = "Buy" | "Research" | "Loot" | "Issued"

-- A status to apply (Config/Statuses). magnitude meaning depends on the status.
export type StatusApply = { id: string, duration: number, magnitude: number? }

export type SpellDef = {
	id: string,
	displayName: string,
	kind: Kind,
	element: Element?,
	tier: number, -- 1..4: tome tier, shop price, research house tier, loot tier
	source: Source,
	manaCost: number, -- per cast (Beam: per second)
	cooldown: number, -- seconds
	description: string,
	color: Color3, -- placeholder VFX color
	size: number?, -- placeholder VFX scale (default 1)
	loud: boolean?, -- flag for the later noise system

	-- Payload (every target hit)
	damage: number?, -- Beam/Zone: per second
	statuses: { StatusApply }?,
	knockback: number?, -- studs/second away from the source
	knockUp: number?, -- studs/second upward
	dismount: boolean?, -- knocks riders off brooms
	interrupt: boolean?, -- breaks channels (extraction, scrolls, beams)
	extinguish: boolean?, -- removes Burn
	lifesteal: number?, -- caster heals this share of damage dealt
	manaSteal: number?, -- Beam: mana drained per second (given to the caster)
	combo: { element: Element, multiplier: number }?, -- bonus vs targets with a status of that element
	vsNpcMultiplier: number?, -- bonus vs guards and other NPCs

	-- Projectile / Status
	speed: number?,
	range: number?, -- also Beam length, Utility reach
	radius: number?, -- projectile hit radius; Area/Zone radius
	pierce: number?, -- extra targets it passes through
	homing: number?, -- turn rate, degrees/second
	gravity: number?, -- studs/s² (lobbed)
	pellets: { count: number, spread: number }?, -- spread in degrees
	chain: { jumps: number, range: number, damage: { number } }?,
	impactRadius: number?, -- damage everyone in this radius on impact
	breach: boolean?, -- impact opens a nearby locked door (loud)

	-- Beam
	coneAngle: number?, -- degrees; nil = straight line
	width: number?, -- line beam width
	maxDuration: number?, -- channel ends by itself after this

	-- Area / Zone
	center: ("Self" | "Target")?,
	castRange: number?, -- how far away a Target center / wall may be
	delay: number?, -- marker shown this long before it lands
	strikes: { count: number, interval: number, radius: number }?, -- Storm Call
	duration: number?, -- Zone / Wall / Shield / Summon lifetime
	blocksProjectiles: boolean?, -- Sanctuary
	blocksVision: boolean?, -- Blizzard, Mist Veil (blocks guard line of sight)
	pull: number?, -- studs/second toward the center
	castPenalty: number?, -- damage to anyone who casts inside (Static Field)
	allies: boolean?, -- affects caster + squadmates instead of enemies

	-- Wall
	length: number?,
	height: number?,
	thickness: number?,
	blocksMovement: boolean?,
	blocksSpells: boolean?,
	touchDps: number?,

	-- Shield
	absorb: number?,
	reflect: boolean?, -- reflect the next projectile within `duration`

	-- Dash / Teleport / Summon / Utility / SingleUse / Police
	mode: string?, -- which variant (see each element file)
	distance: number?,
	allyTarget: boolean?, -- Self: may target a squadmate you aim at
	freeCasts: number?, -- Overcharge
	regenPause: number?, -- Overcharge: no mana regen this long after
	reviveHealth: number?, -- Phoenix Rebirth
	channelSeconds: number?, -- Recall Sigil, Bind, Knock
	healthThreshold: number?, -- Bind: target must be at or below this share
	timeSaved: number?, -- Knock: seconds faster than a break-in
}

local Statuses = require(script.Parent.Statuses)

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

for _, file in { script.Fire, script.Frost, script.Storm, script.Arcane, script.Shadow, script.Earth, script.Light, script.Extra } do
	local list = require(file) :: { SpellDef }
	for _, def in list do
		assert(not Spells[def.id], `Duplicate spell id {def.id}`)
		assert(def.tier >= 1 and def.tier <= 4, `Bad tier on spell {def.id}`)
		local required = REQUIRED[def.kind]
		assert(required, `Unknown spell kind {def.kind} on {def.id}`)
		for _, field in required do
			assert((def :: any)[field] ~= nil, `Spell {def.id} ({def.kind}) needs {field}`)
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
