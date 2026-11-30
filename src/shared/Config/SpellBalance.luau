--!strict
-- Spell balance v0.1 (0.3 completion; approved starting model, combat
-- calibration still open). Generated from the handoff's
-- balance/SPELL_CATALOGUE_v0.1.csv: proposed mana, cooldown, windup and,
-- for damaging spells, the per-hit / per-second damage. Applied only while
-- the CombatModel flag is on (SpellService + Spells/Context); off = the 0.25
-- numbers in Config/Spells. Every id must exist in Config/Spells (ConfigCheck).

export type Balance = { manaCost: number?, cooldown: number?, windup: number?, damage: number? }

return table.freeze({
	Version = 1,
	ById = table.freeze({
		Fireball = { manaCost = 20, cooldown = 1.2, windup = 0.15, damage = 22 }, -- 22 hit
		EmberSpray = { manaCost = 18, cooldown = 1, windup = 0.2, damage = 24 }, -- 24/s; max 3s
		FlameWall = { manaCost = 35, cooldown = 14, windup = 0.45, damage = 14 }, -- 14/s for 4s
		FireBomb = { manaCost = 30, cooldown = 8, windup = 0.45, damage = 30 }, -- 30 hit
		Ignite = { manaCost = 30, cooldown = 10, windup = 0.3, damage = 8 }, -- 8/s for 5s; healing -40%
		Meteor = { manaCost = 70, cooldown = 30, windup = 0.5, damage = 48 }, -- 48 hit; 1.5s warning after release
		PhoenixRebirth = { manaCost = 0 }, -- 25 HP revive
		FrostBolt = { manaCost = 15, cooldown = 1.5, windup = 0.15, damage = 14 }, -- 14 hit; 30% slow 1.5s
		IceShards = { manaCost = 18, cooldown = 1.6, windup = 0.15, damage = 5 }, -- 5x5; max25
		FrostNova = { manaCost = 30, cooldown = 12, windup = 0.25, damage = 8 }, -- 8 hit; root 1.25s
		GlacialWard = { manaCost = 25, cooldown = 14, windup = 0.15 }, -- 40 shield 4s
		IceWall = { manaCost = 30, cooldown = 15, windup = 0.3 }, -- 4s blocks movement/projectiles
		FrozenTomb = { manaCost = 40, cooldown = 30, windup = 0.15 }, -- 3s invulnerable; no actions
		Blizzard = { manaCost = 50, cooldown = 22, windup = 0.5, damage = 8 }, -- 8/s 5s; 30% slow
		PermafrostLance = { manaCost = 45, cooldown = 12, windup = 0.65, damage = 38 }, -- 38 hit; +25% frost combo
		Spark = { manaCost = 6, cooldown = 0.45, windup = 0.08, damage = 5 }, -- 5 hit
		Gust = { manaCost = 15, cooldown = 8, windup = 0.2 }, -- Knockback; dismount; extinguish
		LightningDash = { manaCost = 20, cooldown = 10, windup = 0.15, damage = 12 }, -- 12 hit per target once
		StaticField = { manaCost = 30, cooldown = 14, windup = 0.35 }, -- 8 per cast attempt max once/s; 3s field
		Thunderbolt = { manaCost = 35, cooldown = 3.5, windup = 0.45, damage = 36 }, -- 36 hit
		ChainLightning = { manaCost = 40, cooldown = 8, windup = 0.4 }, -- 26/17/9; +25% first hit frost combo
		Overcharge = { manaCost = 0, cooldown = 45, windup = 0.35 }, -- Next 3 eligible casts discounted 50%; max total 45 mana saved; 8s window
		StormCall = { manaCost = 80, cooldown = 35, windup = 0.6, damage = 26 }, -- 3x26; 1s spacing; individual warnings
		ArcaneWard = { manaCost = 20, cooldown = 12, windup = 0.15 }, -- 30 shield 3s
		Knock = { manaCost = 15, cooldown = 20, windup = 0.2 }, -- Silent entry; 2s saved
		ArcaneMissile = { manaCost = 12, cooldown = 0.9, windup = 0.15, damage = 9 }, -- 9 hit; limited homing
		Blink = { manaCost = 20, cooldown = 10, windup = 0.15 }, -- Visible safe destination
		Dispel = { manaCost = 20, cooldown = 12, windup = 0.25 }, -- Clear eligible magic and own debuffs
		ManaSiphon = { manaCost = 0, cooldown = 14, windup = 0.3, damage = 5 }, -- 5/s; steal up to 12/s for 2s
		Telekinesis = { manaCost = 25, cooldown = 14, windup = 0.3 }, -- Search remotely or pull 10 studs
		ArcaneBarrage = { manaCost = 40, cooldown = 12, windup = 0.45, damage = 7 }, -- 6x7; max42
		Rewind = { manaCost = 50, cooldown = 45, windup = 0.3 }, -- Return 3s; restore at most 40 HP
		RecallSigil = { manaCost = 0, windup = 10 }, -- Extract on completion
		NightEyes = { manaCost = 10, cooldown = 30, windup = 0.15 }, -- 8s container highlights
		ShadowBolt = { manaCost = 18, cooldown = 1.4, windup = 0.15, damage = 18 }, -- 18 hit; mark 5s
		MistVeil = { manaCost = 30, cooldown = 18, windup = 0.3 }, -- Smoke 5s
		CurseOfFrailty = { manaCost = 20, cooldown = 12, windup = 0.25 }, -- +15% damage taken 5s
		SoulLeech = { manaCost = 30, cooldown = 9, windup = 0.3, damage = 23 }, -- 23 hit; heal 50% actual HP damage
		Vanish = { manaCost = 40, cooldown = 30, windup = 0.2 }, -- 4s invisibility
		Hex = { manaCost = 50, cooldown = 28, windup = 0.45 }, -- Frog 1.5s; no casting and slow
		ShadowStep = { manaCost = 35, cooldown = 17, windup = 0.25 }, -- Teleport behind eligible target
		EarthSpike = { manaCost = 22, cooldown = 2.5, windup = 0.2, damage = 24 }, -- 24 hit; 0.5s warning; knock-up
		StoneSkin = { manaCost = 25, cooldown = 20, windup = 0.15 }, -- 25 temporary armor 10s
		Entangle = { manaCost = 25, cooldown = 12, windup = 0.25, damage = 5 }, -- 5 hit; root 1.25s
		Regrowth = { manaCost = 30, cooldown = 16, windup = 0.25 }, -- 40 HP over 4s
		ThornBarrier = { manaCost = 35, cooldown = 18, windup = 0.4, damage = 12 }, -- 12/s touch for 5s
		Quake = { manaCost = 50, cooldown = 20, windup = 0.4, damage = 28 }, -- 28 hit; dismount; channel interrupt
		WildGrowth = { manaCost = 60, cooldown = 32, windup = 0.5 }, -- 50 HP over 5s per eligible ally
		RadiantBeam = { manaCost = 18, cooldown = 2, windup = 0.3, damage = 20 }, -- 20/s; max3s; 2x guards only
		Sanctuary = { manaCost = 70, cooldown = 45, windup = 0.5 }, -- 4s bidirectional projectile barrier
		Illusion = { manaCost = 25, cooldown = 15, windup = 0.2 }, -- Decoy 4s
		Glamour = { manaCost = 40, cooldown = 40, windup = 0.3 }, -- 15s disguise
		FeatherFall = { manaCost = 10, cooldown = 15, windup = 0.1 }, -- Slow fall 5s
		MirrorShield = { manaCost = 30, cooldown = 16, windup = 0.15 }, -- Reflect next eligible projectile within 1.5s
		Silence = { manaCost = 35, cooldown = 20, windup = 0.3 }, -- No cast 1.5s
		GravityWell = { manaCost = 60, cooldown = 30, windup = 0.5 }, -- Pull for 2s
		CatForm = { manaCost = 30, cooldown = 30, windup = 0.25 }, -- 10s fast quiet; no cast/loot
		OwlFamiliar = { manaCost = 25, cooldown = 30, windup = 0.3 }, -- 8s scout; caster stationary
		MimicTrap = { manaCost = 30, cooldown = 24, windup = 0.4 }, -- 60s trap; 16 hit; root 1.25s
		PhaseDoor = { manaCost = 40, cooldown = 30, windup = 0.5 }, -- Cross one eligible wall
		Bind = { manaCost = 0, cooldown = 3, windup = 3 }, -- Arrest downed/surrendered eligible Red
		SirenLight = { manaCost = 15, cooldown = 20, windup = 0.2 }, -- Reveal eligible Red 3s
	} :: { [string]: Balance }),
})
