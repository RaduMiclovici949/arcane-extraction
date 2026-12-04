--!strict
-- 0.47 E closure (founder FA-0.47-06, OB-E-16 / OB-E-17): the boss pieces'
-- signature traits, their Witnessed variants and the challenge Witness Seals.
-- Data only; rules in Shared/Util/BossGearRules (pure), runtime in
-- BossGearService (Bosses047 flag). Each of the 16 permanent bosses drops a
-- Focus (wand) and a Wardcoat (armor); each piece has ONE trait drawn from
-- its boss's phases, arena and lore. A trait is a trigger + effects:
--
-- Focus triggers (your direct spell hits; Spells/Context.hit):
--   hit         every direct hit that deals damage (`element` filter,
--               `cooldown` global, `perTarget` per target)
--   nthHit      the `count`-th direct hit on one target within `window` s
--   farHit      a direct hit from at least `distance` studs
--   lowTarget   a direct hit on a target below `below` of its max health
--   slowedHit   a direct hit on a target that is Slowed or Rooted
--   shieldedHit a direct hit on a target holding a shield
--   elementSwap a direct hit whose element differs from your previous hit's
--               (within `window` s)
--   pressure    every accepted cast adds 1 pressure (`max`, gone after
--               `decay` s without a cast); a full gauge vents on the next hit
--   citation    `distinct` different spells cast within `window` s arm the
--               next direct hit (`cooldown` after it fires)
--   tone        every `every`-th accepted cast arms the next direct hit
--   kill        you kill something (any of your damage)
-- Wardcoat triggers (a hit you take; CombatService incoming modifier):
--   lowHealth   while below `below` of max health
--   calm        the first hit after `seconds` without taking damage
--   bigHit      a hit of at least `ratio` x your max health
--   nthTaken    every `count`-th hit you take
--   plateBreak  an armor plate breaks
--   elementTaken a hit of one of `element`
--   burstTaken  `count` hits within `window` s
--   indirectTaken / directTaken  area, tick and summon damage / projectile
--               and beam impacts
--   channeling  while you hold a spell channel or a Waygate extraction
--   crossHalf   a hit that would take you from above `at` to below it
--   lethal      a hit that would kill you
--
-- Effects (amounts are multiplied by the trait's `scale`: 1, or
-- WitnessedScale for the Witnessed variant):
--   amp (+damage fraction on that hit), burst, status, omen (telegraph mark),
--   stackSlow, zone, heal (fraction of damage dealt), arc, cooldowns, drain,
--   strip (shields), knockback, pull, interrupt, nova (area burst at the
--   victim), reduce (incoming multiplier), negate, haste, echo (defer a
--   fraction of the hit, it lands `delay` s later), mana (fraction of the
--   hit), shield, reflect, perPlate, calm, clamp, repel, survive.
--
-- PvP counterplay: every trait has a telegraph (status mark, visible zone or
-- the replicated "BossCharge" / "BossWardCharge" player attributes) and a
-- cooldown or a condition the opponent controls; StatCaps.BossTraits caps
-- the strength. Secondary damage and debuffs land only on targets the
-- wielder may already hurt without committing a new crime (a Ghost's trait
-- never turns them Red). Police runs ignore their own gear (as GearService).
--
-- Gear score (Util/GearScore through BossGearRules.score): a non-bound boss
-- piece adds ScorePerTrait, a Witnessed one ScoreWitnessed more.
-- All numbers [DEFAULT] (0.47 autonomous design), provisional until 0.65.

export type Effect = { [string]: any }
export type Trait = {
	id: string,
	key: string, -- boss key (BossKeys)
	boss: string, -- Config/Encounters boss id
	slot: "Wand" | "Armor",
	tier: number,
	displayName: string,
	description: string,
	trigger: { [string]: any },
	effects: { Effect },
	favours: { elements: { string }, paths: { string }, lineages: { string } },
	counterplay: string,
	telegraph: string,
	scale: number, -- 1, or WitnessedScale
	witnessed: boolean?,
	base: string?, -- Witnessed: the base trait id
	witnessedId: string?, -- base: its Witnessed variant id
}

local WitnessedScale = 1.25

-- boss id -> key, tier and the bible item-name prefix of its pieces
local Bosses: { { boss: string, key: string, tier: number, prefix: string } } = {
	{ boss = "H.B1", key = "WeirBell", tier = 1, prefix = "Weir Bell" },
	{ boss = "H.B2", key = "BlackstoneHound", tier = 1, prefix = "Blackstone Hound" },
	{ boss = "S.B1", key = "BellDiver", tier = 2, prefix = "Diver Bell" },
	{ boss = "S.B2", key = "Exchequer", tier = 2, prefix = "Exchequer Die" },
	{ boss = "M.B1", key = "ErrataChoir", tier = 3, prefix = "Errata Choir" },
	{ boss = "M.B2", key = "RelayCustodian", tier = 3, prefix = "Relay Custodian" },
	{ boss = "A.B1", key = "CrownProxy", tier = 4, prefix = "Crown Proxy" },
	{ boss = "A.B2", key = "LastAnchorage", tier = 4, prefix = "Last Anchorage" },
	{ boss = "GDE.Boss.01", key = "Reedwheel", tier = 1, prefix = "Reedwheel" },
	{ boss = "GDE.Boss.02", key = "Mournroot", tier = 1, prefix = "Duskroot" },
	{ boss = "GDE.Boss.03", key = "Galeheart", tier = 2, prefix = "Lowwater" },
	{ boss = "GDE.Boss.04", key = "Tempest", tier = 2, prefix = "Breakwatch" },
	{ boss = "GDE.Boss.05", key = "Asterion", tier = 3, prefix = "Starwatch" },
	{ boss = "GDE.Boss.06", key = "Gatekeeper", tier = 3, prefix = "Screeshard" },
	{ boss = "GDE.Boss.07", key = "Vharax", tier = 4, prefix = "Far Reliquary Wyrm" },
	{ boss = "GDE.Boss.08", key = "HorizonSentinel", tier = 4, prefix = "Horizonward" },
}

local function E(...: Effect): { Effect }
	return { ... }
end

local function fav(elements: { string }, paths: { string }, lineages: { string })
	return { elements = elements, paths = paths, lineages = lineages }
end

-- [key] = { Focus = ..., Wardcoat = ... } (id, boss, slot, tier filled below)
local Designs: { [string]: any } = {
	-- Bellkeeper Under the Weir: three bell rings close the lane, then the
	-- clapper is exposed; hold at the high-water markers.
	WeirBell = {
		Focus = {
			displayName = "Third Ring",
			description = "Every 3rd direct hit on the same target within 6 s tolls: +8 damage and a short slow (0.8 s). The 2nd hit marks the target.",
			trigger = { on = "nthHit", count = 3, window = 6 },
			effects = E(
				{ kind = "burst", amount = 8 },
				{ kind = "status", id = "Slow", magnitude = 0.8, duration = 0.8 }
			),
			favours = fav({ "Arcane", "Frost" }, { "Arcanist", "Battlemage" }, { "Runekin", "Highborn" }),
			counterplay = "Break line of sight before the 3rd hit; the count resets after 6 s.",
			telegraph = "Omen mark on the target at the 2nd hit.",
		},
		Wardcoat = {
			displayName = "High-Water Mark",
			description = "While below 40% health, you take 15% less damage.",
			trigger = { on = "lowHealth", below = 0.4 },
			effects = E({ kind = "reduce", multiplier = 0.85 }),
			favours = fav({ "Earth", "Light" }, { "Lifebinder", "Spellwarden" }, { "Stoneborn", "Dawnfolk" }),
			counterplay = "Burst from above 40%; healing it back up ends the mark.",
			telegraph = "Health bar below 40% (visible to everyone).",
		},
	},
	-- The Blackstone Hound: a leash rattle precedes a straight charge; a broken
	-- gate breaks the charge.
	BlackstoneHound = {
		Focus = {
			displayName = "Long Leash",
			description = "Direct hits from 25+ studs deal +12% damage and slow the target for 1 s.",
			trigger = { on = "farHit", distance = 25 },
			effects = E(
				{ kind = "amp", amount = 0.12 },
				{ kind = "status", id = "Slow", magnitude = 0.85, duration = 1 }
			),
			favours = fav({ "Storm", "Light" }, { "Stormcaller", "Wayfarer" }, { "Skykin", "Windborn" }),
			counterplay = "Close the distance: inside 25 studs it does nothing.",
			telegraph = "The projectile travel itself; the slow shows on the target.",
		},
		Wardcoat = {
			displayName = "Broken Gate",
			description = "The first hit you take after 6 s without damage is reduced by 30%.",
			trigger = { on = "calm", seconds = 6 },
			effects = E({ kind = "reduce", multiplier = 0.7 }),
			favours = fav({ "Shadow" }, { "Trickster", "Wayfarer" }, { "Duskwalker", "Nightkin" }),
			counterplay = "Open with a weak hit to break the gate, then commit.",
			telegraph = "Shown in item info; the wearer's own out-of-combat state.",
		},
	},
	-- The Bell Diver: snagged weights drag it down; it surfaces on its line.
	BellDiver = {
		Focus = {
			displayName = "Snagged Weights",
			description = "Each direct hit adds a weight: the target is slowed 10% per weight (up to 3) for 2 s.",
			trigger = { on = "hit" },
			effects = E({ kind = "stackSlow", step = 0.1, max = 3, duration = 2 }),
			favours = fav({ "Frost", "Earth" }, { "Cryomancer", "Geomancer" }, { "Snowkin", "Northerner" }),
			counterplay = "Slow resistance (Frostweave) and cleanses shed the weights; they drop after 2 s.",
			telegraph = "The Slow status on the target, stronger per weight.",
		},
		Wardcoat = {
			displayName = "Diving Line",
			description = "A hit of 15%+ of your max health gives +25% speed for 2 s (every 10 s).",
			trigger = { on = "bigHit", ratio = 0.15, cooldown = 10 },
			effects = E({ kind = "haste", magnitude = 1.25, duration = 2 }),
			favours = fav({ "Storm" }, { "Wayfarer", "Trickster" }, { "Windborn", "Galeborn" }),
			counterplay = "Root or slow after the first big hit; it does not reduce damage.",
			telegraph = "Haste status on the wearer.",
		},
	},
	-- The Exchequer Golem: an audit window before the seals relock; the
	-- golem stamps the floor seals.
	Exchequer = {
		Focus = {
			displayName = "Audit Window",
			description = "Direct hits on targets below 35% health deal +18% damage.",
			trigger = { on = "lowTarget", below = 0.35 },
			effects = E({ kind = "amp", amount = 0.18 }),
			favours = fav({ "Shadow", "Fire" }, { "Nightweaver", "Battlemage" }, { "Shadeborn", "Duskwalker" }),
			counterplay = "Heal or shield above 35%; shields absorb the bonus.",
			telegraph = "The target's own health bar.",
		},
		Wardcoat = {
			displayName = "Stamped Seal",
			description = "Every 5th hit you take is stamped void (no damage).",
			trigger = { on = "nthTaken", count = 5 },
			effects = E({ kind = "negate" }),
			favours = fav({ "Arcane" }, { "Spellwarden", "Battlemage" }, { "Human", "Runeborn" }),
			counterplay = "Count the hits and spend the seal with a weak one.",
			telegraph = "BossWardCharge counts the hits toward the seal.",
		},
	},
	-- The Errata Choir: three wrong citations strike in order; take cover
	-- behind the credited shelves during the chorus.
	ErrataChoir = {
		Focus = {
			displayName = "Wrong Citation",
			description = "Casting 3 different spells within 8 s arms your next direct hit: +20% damage and it interrupts (every 8 s).",
			trigger = { on = "citation", distinct = 3, window = 8, cooldown = 8 },
			effects = E({ kind = "amp", amount = 0.2 }, { kind = "interrupt" }),
			favours = fav({ "Arcane", "Light" }, { "Arcanist", "Trickster" }, { "Runeborn", "Aetherborn" }),
			counterplay = "Watch BossCharge reach 3, then dodge or bait the armed hit.",
			telegraph = "BossCharge counts distinct spells (of BossChargeMax).",
		},
		Wardcoat = {
			displayName = "Credited Shelf",
			description = "Area, tick and summon damage on you is reduced by 25%.",
			trigger = { on = "indirectTaken" },
			effects = E({ kind = "reduce", multiplier = 0.75 }),
			favours = fav({ "Earth" }, { "Spellwarden", "Geomancer" }, { "Runekin", "Hillfolk" }),
			counterplay = "Use direct projectiles and beams.",
			telegraph = "Shown in item info; area spells visibly hit for less.",
		},
	},
	-- The Relay Custodian: it cycles power between contacts; isolate the live
	-- contact at the dry relay.
	RelayCustodian = {
		Focus = {
			displayName = "Return Current",
			description = "Each direct hit cycles power: your other spells' cooldowns tick 0.4 s faster (twice a second at most).",
			trigger = { on = "hit", cooldown = 0.5 },
			effects = E({ kind = "cooldowns", seconds = 0.4 }),
			favours = fav({ "Storm", "Arcane" }, { "Arcanist", "Spellwarden" }, { "Astral", "Aetherborn" }),
			counterplay = "Interrupt the rotation; it never lowers a spell below its own cast rhythm.",
			telegraph = "The cooldown sweep on the caster's hotbar; item info.",
		},
		Wardcoat = {
			displayName = "Isolation Lever",
			description = "A Storm or Arcane hit gives you a shield of 25% of it for 3 s (every 8 s).",
			trigger = { on = "elementTaken", element = { "Storm", "Arcane" }, cooldown = 8 },
			effects = E({ kind = "shield", ratio = 0.25, duration = 3 }),
			favours = fav({ "Storm", "Arcane" }, { "Arcanist", "Stormcaller" }, { "Thunderkin", "Runekin" }),
			counterplay = "Switch elements, or strip / ignore the shield.",
			telegraph = "The shield bubble.",
		},
	},
	-- The Crown's Proxy: it accepts only its own seals; hold the open hearing
	-- lane until the delegation completes.
	CrownProxy = {
		Focus = {
			displayName = "Restricted Lane",
			description = "A direct hit on a shielded target strips all its shields (every 10 s).",
			trigger = { on = "shieldedHit", cooldown = 10 },
			effects = E({ kind = "strip" }),
			favours = fav({ "Light", "Arcane" }, { "Battlemage", "Spellwarden" }, { "Highborn", "Human" }),
			counterplay = "Re-shield after the strip: 10 s cooldown.",
			telegraph = "The shield bubble breaks; BossCharge 1 = ready.",
		},
		Wardcoat = {
			displayName = "Hearing Lane",
			description = "While you hold a spell channel or a Waygate extraction, you take 25% less damage.",
			trigger = { on = "channeling" },
			effects = E({ kind = "reduce", multiplier = 0.75 }),
			favours = fav({ "Light" }, { "Luminary", "Spellwarden" }, { "Highborn", "Lightkin" }),
			counterplay = "Interrupt the channel (heavy hit, Wrong Citation, hard CC).",
			telegraph = "The channel / extraction bar is public.",
		},
	},
	-- The Keeper of Last Anchorage: an anchor tone names the berth that pulls;
	-- strike during neutral tension.
	LastAnchorage = {
		Focus = {
			displayName = "Anchor Tone",
			description = "Every 4th cast is toned: its next direct hit pulls the target toward you and roots it 0.6 s.",
			trigger = { on = "tone", every = 4 },
			effects = E({ kind = "pull", speed = 35 }, { kind = "status", id = "Root", duration = 0.6 }),
			favours = fav({ "Earth", "Shadow" }, { "Battlemage", "Geomancer" }, { "Abyssal", "Voidborn" }),
			counterplay = "BossCharge shows the tone; roots have diminishing returns.",
			telegraph = "BossCharge counts casts toward the tone (of BossChargeMax).",
		},
		Wardcoat = {
			displayName = "Neutral Tension",
			description = "A hit that would take you from above 50% to below it loses half of the part below 50% (every 20 s).",
			trigger = { on = "crossHalf", at = 0.5, cooldown = 20 },
			effects = E({ kind = "clamp", ratio = 0.5 }),
			favours = fav({ "Earth" }, { "Battlemage", "Spellwarden" }, { "Abyssal", "Stoneborn" }),
			counterplay = "Chip below 50% first, then burst; 20 s cooldown.",
			telegraph = "BossWardCharge 1 = tension ready.",
		},
	},
	-- Reedwheel, the Riverbound Colossus: the wheel surges across marked
	-- channels; the flood drives you to the raised platform.
	Reedwheel = {
		Focus = {
			displayName = "Channel Current",
			description = "A direct hit leaves a 6-stud current at the target for 3 s: 4 damage per second to foes in it (every 4 s).",
			trigger = { on = "hit", cooldown = 4 },
			effects = E({ kind = "zone", radius = 6, dps = 4, duration = 3 }),
			favours = fav({ "Storm", "Earth" }, { "Geomancer", "Stormcaller" }, { "Mosskin", "Sylvan" }),
			counterplay = "Step out of the visible current; it only hurts lawful targets.",
			telegraph = "A visible water-blue current disc.",
		},
		Wardcoat = {
			displayName = "Raised Platform",
			description = "When an armor plate breaks, gain a 12 HP shield for 4 s (every 12 s).",
			trigger = { on = "plateBreak", cooldown = 12 },
			effects = E({ kind = "shield", amount = 12, duration = 4 }),
			favours = fav({ "Earth" }, { "Spellwarden", "Battlemage" }, { "Stoneborn", "Hillfolk" }),
			counterplay = "Shield-ignoring and stripping spells; 12 s cooldown.",
			telegraph = "The shield bubble.",
		},
	},
	-- Mournroot, the Warden of the Forgotten: roots grip the erased; the echo
	-- ring repeats what was lost.
	Mournroot = {
		Focus = {
			displayName = "Heart Root",
			description = "Direct hits on Slowed or Rooted targets heal you for 12% of the damage.",
			trigger = { on = "slowedHit" },
			effects = E({ kind = "heal", ratio = 0.12 }),
			favours = fav({ "Frost", "Earth", "Shadow" }, { "Lifebinder", "Cryomancer" }, { "Mosskin", "Worldroot" }),
			counterplay = "Cleanse slows and roots; burning halves its healing.",
			telegraph = "The Slow / Root on the target.",
		},
		Wardcoat = {
			displayName = "Mourner's Echo",
			description = "A hit of 10%+ of your max health is split: 40% of it lands as an echo 3 s later (every 6 s).",
			trigger = { on = "bigHit", ratio = 0.1, cooldown = 6 },
			effects = E({ kind = "echo", ratio = 0.4, delay = 3 }),
			favours = fav({ "Earth", "Light" }, { "Lifebinder", "Spellwarden" }, { "Sylvan", "Elderkin" }),
			counterplay = "Keep up the pressure during the echo window; the echo always lands.",
			telegraph = "Echo status mark on the wearer until it lands.",
		},
	},
	-- The Galeheart Beneath Silverport: pressure builds until the valves vent;
	-- the cooling core stands in the overheat ring.
	Galeheart = {
		Focus = {
			displayName = "Pressure Valve",
			description = "Each cast adds pressure (4 max, gone after 5 s idle). At 4, your next direct hit vents: +20% damage and a knockback.",
			trigger = { on = "pressure", max = 4, decay = 5 },
			effects = E({ kind = "amp", amount = 0.2 }, { kind = "knockback", speed = 35 }),
			favours = fav({ "Storm", "Fire" }, { "Battlemage", "Stormcaller" }, { "Galeborn", "Windborn" }),
			counterplay = "BossCharge 4 announces the vent; keep distance from walls.",
			telegraph = "BossCharge counts pressure (of BossChargeMax).",
		},
		Wardcoat = {
			displayName = "Cooling Core",
			description = "Fire damage on you (burns too) is reduced by 20%, and 30% of it returns as mana.",
			trigger = { on = "elementTaken", element = { "Fire" } },
			effects = E({ kind = "reduce", multiplier = 0.8 }, { kind = "mana", ratio = 0.3 }),
			favours = fav({ "Frost", "Arcane" }, { "Cryomancer", "Arcanist" }, { "Icefolk", "Snowkin" }),
			counterplay = "Use any other element.",
			telegraph = "Shown in item info; fire hits visibly land for less.",
		},
	},
	-- Tempest, Sovereign of the Breakwater: lightning picks one of three
	-- lanes; the storm eye is the calm at the center.
	Tempest = {
		Focus = {
			displayName = "Lightning Lane",
			description = "Direct Storm hits arc 35% of their damage to the nearest other foe within 12 studs (every 2 s).",
			trigger = { on = "hit", element = { "Storm" }, cooldown = 2 },
			effects = E({ kind = "arc", ratio = 0.35, radius = 12 }),
			favours = fav({ "Storm" }, { "Stormcaller", "Battlemage" }, { "Thunderkin", "Stormforged" }),
			counterplay = "Spread out beyond 12 studs; 2 s cooldown.",
			telegraph = "The arc hit itself; item info.",
		},
		Wardcoat = {
			displayName = "Storm Eye",
			description = "After 3 hits within 4 s, you stand in the eye: 30% less damage for 4 s (every 15 s).",
			trigger = { on = "burstTaken", count = 3, window = 4, cooldown = 15 },
			effects = E({ kind = "calm", multiplier = 0.7, duration = 4 }),
			favours = fav({ "Storm" }, { "Battlemage", "Spellwarden" }, { "Stormforged", "TempestElf" }),
			counterplay = "One big hit instead of three small ones, or wait the 4 s out.",
			telegraph = "BossWardCharge 1 while the eye is open.",
		},
	},
	-- Asterion, the Unwritten Star: rotating beams; align the true stars, a
	-- false star bursts on the one who touches it.
	Asterion = {
		Focus = {
			displayName = "Aligned Stars",
			description = "A direct hit of a different element than your previous hit (within 5 s) deals +15% damage.",
			trigger = { on = "elementSwap", window = 5 },
			effects = E({ kind = "amp", amount = 0.15 }),
			favours = fav({ "Light", "Arcane", "Frost" }, { "Luminary", "Arcanist" }, { "Astral", "Starforged" }),
			counterplay = "Single-element pressure gets nothing; watch the alternation.",
			telegraph = "Item info; the caster's alternating spell colours.",
		},
		Wardcoat = {
			displayName = "False Star",
			description = "A direct hit on you bursts back: 15% of it as Light damage on the attacker (every 3 s).",
			trigger = { on = "directTaken", cooldown = 3 },
			effects = E({ kind = "reflect", ratio = 0.15, element = "Light" }),
			favours = fav({ "Light" }, { "Luminary", "Spellwarden" }, { "Celestian", "Seraphborn" }),
			counterplay = "Area damage does not trigger it; it never reflects onto someone you may not hurt.",
			telegraph = "The reflected hit; item info.",
		},
	},
	-- The Gatekeeper of the Broken Road: falling stones and closing arches; the
	-- keystone is exposed once the fragments fit.
	Gatekeeper = {
		Focus = {
			displayName = "Exposed Keystone",
			description = "Direct Earth or Nature hits expose the target: it takes 12% more damage from everyone for 3 s (6 s per target).",
			trigger = { on = "hit", element = { "Earth", "Nature" }, perTarget = 6 },
			effects = E({ kind = "status", id = "Frailty", magnitude = 0.12, duration = 3 }),
			favours = fav({ "Earth" }, { "Geomancer", "Battlemage" }, { "Stoneborn", "Hillfolk" }),
			counterplay = "Dispel or cleanse the Frailty; 6 s per target.",
			telegraph = "Frailty status on the target.",
		},
		Wardcoat = {
			displayName = "Fitted Stones",
			description = "Direct hits on you are reduced by 4% per intact armor plate (up to 4).",
			trigger = { on = "directTaken" },
			effects = E({ kind = "perPlate", amount = 0.04, max = 4 }),
			favours = fav({ "Earth" }, { "Spellwarden", "Battlemage" }, { "Stoneborn", "AncientEntkin" }),
			counterplay = "Break the plates first with area damage.",
			telegraph = "The plate bar.",
		},
	},
	-- Vharax, the Last Wyrm: rib sweeps and a coil pulse around the exposed
	-- skull; prisms refract its fire.
	Vharax = {
		Focus = {
			displayName = "Wyrmfire",
			description = "When you kill something, wyrmfire bursts from it: 18 Fire damage to foes within 10 studs (every 6 s).",
			trigger = { on = "kill", cooldown = 6 },
			effects = E({ kind = "nova", amount = 18, radius = 10, element = "Fire" }),
			favours = fav({ "Fire" }, { "Pyromancer", "Battlemage" }, { "Drakari", "Phoenixborn" }),
			counterplay = "Do not stand next to a dying ally; 6 s cooldown.",
			telegraph = "BossCharge 1 = ready.",
		},
		Wardcoat = {
			displayName = "Coil Pulse",
			description = "A hit while you are below 50% health pushes foes within 8 studs away (every 12 s).",
			trigger = { on = "lowHealth", below = 0.5, cooldown = 12 },
			effects = E({ kind = "repel", radius = 8, speed = 45 }),
			favours = fav({ "Fire", "Earth" }, { "Battlemage", "Pyromancer" }, { "Drakari", "Infernal" }),
			counterplay = "Fight it at range; 12 s cooldown.",
			telegraph = "BossWardCharge 1 = ready.",
		},
	},
	-- The Horizon Sentinel, Keeper of the Void: it drains the reserve; abort
	-- the cycle, and the spare relay keeps the line alive.
	HorizonSentinel = {
		Focus = {
			displayName = "Reserve Drain",
			description = "Direct hits drain 6 mana from a wizard (you gain half), or give you 3 mana against creatures (every 1 s).",
			trigger = { on = "hit", cooldown = 1 },
			effects = E({ kind = "drain", amount = 6, give = 0.5, npcMana = 3 }),
			favours = fav({ "Shadow", "Arcane" }, { "Nightweaver", "Arcanist" }, { "Voidborn", "Eclipse" }),
			counterplay = "Mana-light builds lose little; 1 s cooldown.",
			telegraph = "The victim's mana bar.",
		},
		Wardcoat = {
			displayName = "Spare Relay",
			description = "Once per run, a lethal hit is aborted if you have 30+ mana: you keep 1 HP, lose all mana and are untouchable for 1 s.",
			trigger = { on = "lethal", minMana = 30 },
			effects = E({ kind = "survive", health = 1, invulnerable = 1 }),
			favours = fav({ "Arcane" }, { "Arcanist", "Spellwarden" }, { "Aetherborn", "Voidborn" }),
			counterplay = "Drain their mana first (Reserve Drain, Mana Siphon); once per run.",
			telegraph = "BossWardCharge 1 = the relay is armed.",
		},
	},
}

local PIECES: { [string]: string } = { Focus = "Wand", Wardcoat = "Armor" }
local Traits: { [string]: Trait } = {}
local Pieces: { [string]: { Focus: string, Wardcoat: string } } = {}
local ByBoss: { [string]: { boss: string, key: string, tier: number, prefix: string } } = {}
local Seals: { [string]: string } = {} -- boss id -> Witness Seal item id
local SealBoss: { [string]: string } = {} -- Witness Seal item id -> boss id

for _, entry in Bosses do
	ByBoss[entry.boss] = entry
	local seal = `BossSeal_{entry.key}`
	Seals[entry.boss] = seal
	SealBoss[seal] = entry.boss
	local ids = {} :: any
	for piece, slot in PIECES do
		local design = Designs[entry.key][piece]
		assert(design, `BossGear047: {entry.key} has no {piece}`)
		local id = `Boss.{entry.key}.{piece}`
		local witnessedId = `{id}.Witnessed`
		local base = table.clone(design)
		base.id = id
		base.key = entry.key
		base.boss = entry.boss
		base.slot = slot
		base.tier = entry.tier
		base.scale = 1
		base.witnessedId = witnessedId
		local variant = table.clone(design)
		variant.id = witnessedId
		variant.key = entry.key
		variant.boss = entry.boss
		variant.slot = slot
		variant.tier = entry.tier
		variant.scale = WitnessedScale
		variant.witnessed = true
		variant.base = id
		variant.displayName = `Witnessed {design.displayName}`
		variant.description = `{design.description} Witnessed: effects 25% stronger.`
		Traits[id] = table.freeze(base) :: any
		Traits[witnessedId] = table.freeze(variant) :: any
		ids[piece] = id
	end
	Pieces[entry.boss] = table.freeze(ids)
end

return table.freeze({
	Version = 1,
	Bosses = table.freeze(Bosses),
	ByBoss = table.freeze(ByBoss),
	Traits = table.freeze(Traits),
	Pieces = table.freeze(Pieces),
	Seals = table.freeze(Seals),
	SealBoss = table.freeze(SealBoss),
	WitnessedScale = WitnessedScale,
	-- gear score of a boss piece on top of its tier (Util/GearScore)
	ScorePerTrait = 1,
	ScoreWitnessed = 1,
	-- Witness attunement (GearProjectService "Attune"): one Witness Seal of
	-- the same boss + gold by the piece's tier; Tavern or home, never in a run
	AttuneGold = table.freeze({ 150, 450, 1200, 3000 }),
})
