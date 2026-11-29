--!strict
-- Types for spell config (Config/Spells). Its own module so the element
-- files can annotate their lists without requiring init (a require loop).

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

return {}
