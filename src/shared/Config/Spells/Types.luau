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
-- healTaken: 0.47 G02 mastery (Ignite Scorch Mark): this application's healing
-- multiplier instead of the status default (Config/Statuses healTaken).
export type StatusApply = { id: string, duration: number, magnitude: number?, healTaken: number? }

export type SpellDef = {
	id: string,
	displayName: string,
	kind: Kind,
	element: Element?,
	tier: number, -- 1..4: tome tier, shop price, research house tier, loot tier
	source: Source,
	-- 0.47 H release: the Config/Features flag that releases this spell (its
	-- tome offers, research, loot and fixtures; Shared/Util/ReleaseGates). nil = always.
	flag: string?,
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
	-- finalRange / finalScale: 0.47 G02 mastery (Storm Relay): the last jump's reach and damage
	chain: { jumps: number, range: number, damage: { number }, finalRange: number?, finalScale: number? }?,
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

	-- 0.47A mechanics (all optional). Handlers: src/server/Spells/<Kind>,
	-- shared geometry: Util/SpellPatterns, reactive effects: Spells/Reactive.
	perTargetCap: number?, -- most damage one target takes from one cast (before gear)
	maxTargets: number?, -- Beam / Zone: at most this many targets per tick (nearest first)
	consumeMark: { status: string, bonus: number?, heal: number?, element: Element? }?, -- direct hit cashes in the caster's mark
	falloff: { number }?, -- Projectile pierce: damage of the 1st, 2nd... target hit
	firstStatusesOnly: boolean?, -- Projectile: statuses only on the first target
	fork: { count: number, range: number, damage: number }?, -- Projectile: side arcs from the first target
	impactRing: { inner: number, outer: number, damage: number }?, -- Projectile: second band on impact
	node: { duration: number, radius: number, damage: number }?, -- Projectile: relay node a later Storm hit sets off
	wake: Wake?, -- lingering ground patch (impact, landing, dash trail)
	pattern: { Strike }?, -- Area: timed shaped strikes (SpellPatterns)
	innerRadius: number?, -- Zone: safe middle (annulus)
	spokes: { count: number, width: number, length: number, sweep: number }?, -- Zone: rotating lines
	lanes: { count: number, width: number, length: number, spacing: number }?, -- Zone: alternating lanes
	rootAfterTicks: { ticks: number, duration: number }?, -- Zone: root after N ticks in a row, once
	firstContactRoot: number?, -- Zone: root seconds on a target's first contact, once
	entryPush: number?, -- Zone: one outward push (studs/s) when a target first enters
	heal: number?, -- Self: HP restored; Zone / Beam: HP per second
	allyCount: number?, -- Self / Zone: squadmates affected besides the caster
	cleanse: number?, -- Self: harmful statuses removed per target
	casterSpeed: number?, -- Beam: caster walk speed multiplier while channeling
	turnRate: number?, -- Beam: degrees per second the beam can turn
	tickInterval: number?, -- Beam: seconds between damage ticks (default 0.1)
	ward: { share: number, count: number, interval: number? }?, -- Shield: incoming projectiles lose `share` damage, `count` times
	onBreak: { damage: number?, radius: number?, slow: number?, slowSeconds: number?, decoy: number? }?, -- Shield broken by a hit
	onProjectileAbsorb: { speed: number, duration: number }?, -- Shield: first projectile absorbed hastes you
	selfSlow: number?, -- Shield: your speed multiplier while it lasts
	major: boolean?, -- Shield: doesn't stack with another major shield
	retaliate: { damage: number, radius: number, count: number, cooldown: number }?, -- Self: Searing Halo
	restoreAfterHit: { max: number, decoy: number }?, -- Self: Spectral Exchange
	structureHp: number?, -- Wall: spells break it after this much damage
	twin: number?, -- Wall: two segments with this gap (studs) between
	crossing: string?, -- Utility "Crossing": which tagged crossing anchors it can bridge (Ice / Root)
	fixture: string?, -- Utility "Fixture": which MagicFixture kind it works on (Config/Fixtures.Kinds)

	-- 0.47 G02 mastery (never in Config/Spells: only on the effective definition
	-- Shared/Util/MasteryRules.effective builds for an equipped mastery choice)
	masteryChoice: string?, -- the equipped choice id
	manaScale: number?, -- mana cost multiplier (with gear, under StatCaps manaCost)
	cooldownScale: number?, -- cooldown multiplier (with gear, under StatCaps cooldown)
	windUpScale: number?, -- wind-up multiplier (CombatRules.windUp)
	windUpAdd: number?, -- wind-up seconds added (only to a real wind-up)
	damageScale: number?, -- every hit of the cast (Context.hit, before gear and caps)
	directScale: number?, -- direct hits only (projectile impact, beam)
	wakeOn: ("Hit" | "Terrain")?, -- Projectile wake only on a target hit / only on terrain
	curve: number?, -- Projectile homing: launch this many degrees off heading
	arch: { radius: number, angles: { number } }?, -- Wall: segments on an arc (open center)
	drift: { speed: number, max: number }?, -- Zone: moves along the cast direction
	orbit: number?, -- Zone pull: onto this orbit radius instead of the center
	sweep: { angle: number, period: number }?, -- Beam: sweeps +-angle around the aim
	-- FA-0.47-13 adapted choices (OB-G-13..16)
	rewindHealCut: number?, -- Rewind: the heal back is this much smaller
	rebirth: { hidden: number?, revealed: number? }?, -- Phoenix: Invisible / Revealed seconds after rising
	graceHits: number?, -- Recall: heavy hits the channel holds through
	channelReveal: boolean?, -- Recall: Revealed while channeling
	scanRadius: number?, -- Night Eyes: containers glow only within this range (studs)
}

-- 0.47A lingering patch: damage / statuses per second to enemies inside.
export type Wake = {
	duration: number,
	radius: number,
	dps: number?,
	statuses: { StatusApply }?,
	cap: number?, -- per target, whole patch
	count: number?, -- Dash trail: patches along the path
}

-- 0.47A shaped strike (Util/SpellPatterns.Strike plus payload).
export type Strike = {
	at: number,
	shape: string, -- Circle / Ring / Sector / Line (checked at boot by SpellPatterns.validate)
	offset: { number }?,
	radius: number?,
	inner: number?,
	angle: number?,
	width: number?,
	length: number?,
	damage: number?,
	dismount: boolean?, -- riders hit by this strike are knocked off their brooms
}

return {}
