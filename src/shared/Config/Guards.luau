--!strict
-- AI enemy types (DESIGN §4, UPDATE_0.2 §7.1) [DEFAULT] values. AIService
-- runs them; attacks and specials live in src/server/Enemies.
-- Where they come from: Config/MapBuildings `guards` (building guards), parts
-- tagged "EnemySpawn" (camps, manor, mine, sewers: layout), or spawned at
-- runtime (constables, mimics, the golden goblin, the witch's toads).
-- All damage goes through CombatService. Enemies ignore Ghosts and police
-- (they chase Red players), except where noted.
--
--   attack       : "Melee" (default), "Ranged" (bolt at range, keeps distance),
--                  "None" (never attacks: golden goblin)
--   bomb         : also throws AoE bombs from range (Bandit Chief)
--   attackRange  : melee reach, or the range a Ranged/Bomb enemy shoots from
--   knockback    : studs/s pushback on hit (Brute)
--   slowImmune   : slows, roots and frog don't work on it (Golem)
--   barkRadius   : alerts other enemies this close when it spots you (Hound)
--   callsConstables : raises an alarm when it spots you (Patrol Captain)
--   hex          : turns its target into a frog now and then (Swamp Witch)
--   blinkOnHit   : jumps this far when hit (Swamp Witch)
--   summons      : spawns these with it (Swamp Witch's toads)
--   entangle     : roots its target now and then (Constables)
--   flees        : runs away from players instead of fighting (Golden Goblin)
--   drops        : on death the killer gets `rolls` of container `from` (+ `item`)
--   biteAnyone   : attacks whoever opened it, police included (Mimic)
--   size         : body scale (Giant Rat 0.6, Golem 1.6)
--   rank         : 0.46 WS.56 tactical rank 1-4 (Config/EnemyBehavior.Ranks:
--                  Minion / Soldier / Veteran / Elite); default 1
--   telegraph    : 0.46 WS.53 override of the attack's ground-marker windup
--                  (Config/EnemyBehavior.Telegraph by attack kind)
--   hazard       : 0.46 WS.56 zone it leaves (Config/EnemyBehavior.Hazards)
--                  when `on` lands; needs the Hazard trait (rank 4)
-- [DEFAULT] (0.46 autonomous design): rank, telegraph and hazard values.

export type GuardDef = {
	displayName: string,
	health: number,
	walkSpeed: number,
	aggroRange: number, -- studs: sees Red players this close (needs line of sight)
	leashRange: number, -- studs from its post: gives up the chase beyond this
	attackRange: number,
	damage: number,
	attackCooldown: number,
	color: Color3,
	attack: ("Melee" | "Ranged" | "None")?,
	bomb: { range: number, radius: number, damage: number, cooldown: number }?,
	knockback: number?,
	slowImmune: boolean?,
	barkRadius: number?,
	callsConstables: boolean?,
	hex: { cooldown: number, duration: number }?,
	blinkOnHit: number?,
	summons: { type: string, count: number }?,
	entangle: { cooldown: number, duration: number }?,
	flees: boolean?,
	drops: { from: string, rolls: number, item: string? }?,
	biteAnyone: boolean?,
	size: number?,
	lifetime: number?, -- despawns after this many seconds (goblin, constables)
	rank: number?,
	telegraph: { windup: number?, radius: number? }?,
	hazard: { kind: string, on: "Bomb" | "Melee" | "Ranged" | "Special" }?,
	family: string?, -- 0.47 E01: Config/Enemies047 behavior family (server/Enemies/Families runs it)
	enemy047: boolean?, -- 0.47 E01: a bible enemy (GDE.Enemy.*), type id = bible id
}

local Enemies047 = require(script.Parent.Enemies047)

local function constable(name: string, health: number, damage: number, color: Color3, rank: number): GuardDef
	return {
		displayName = name,
		health = health, -- includes their 2 plates
		walkSpeed = 16,
		aggroRange = 70,
		leashRange = 400,
		attackRange = 45,
		damage = damage,
		attackCooldown = 1.6,
		color = color,
		attack = "Ranged",
		entangle = { cooldown = 8, duration = 1.5 },
		lifetime = 90,
		rank = rank,
	}
end

local guards: { [string]: GuardDef } = {
	-- Original building guards
	Warden = {
		displayName = "Library Warden",
		health = 120,
		walkSpeed = 13,
		aggroRange = 40,
		leashRange = 60,
		attackRange = 5.5,
		damage = 14,
		attackCooldown = 1.2,
		color = Color3.fromRGB(60, 80, 140),
		rank = 2,
	},
	RestlessBones = { -- CONTENT_T1 §4: the Crypt
		displayName = "Restless Bones",
		health = 70,
		walkSpeed = 12,
		aggroRange = 35,
		leashRange = 45,
		attackRange = 5,
		damage = 10,
		attackCooldown = 1,
		color = Color3.fromRGB(215, 205, 180),
		rank = 1,
	},
	VaultKeeper = {
		displayName = "Vault Keeper",
		health = 180,
		walkSpeed = 14,
		aggroRange = 45,
		leashRange = 70,
		attackRange = 6,
		damage = 20,
		attackCooldown = 1.1,
		color = Color3.fromRGB(120, 40, 40),
		rank = 3,
	},

	-- Bandit camp (entering the camp turns you Red: HostileZone)
	Bandit = {
		displayName = "Bandit",
		health = 90,
		walkSpeed = 15,
		aggroRange = 45,
		leashRange = 70,
		attackRange = 5.5,
		damage = 12,
		attackCooldown = 1.1,
		color = Color3.fromRGB(110, 70, 40),
		rank = 2,
	},
	BanditArcher = {
		displayName = "Bandit Archer",
		health = 70,
		walkSpeed = 14,
		aggroRange = 60,
		leashRange = 70,
		attackRange = 40,
		damage = 10,
		attackCooldown = 1.8,
		color = Color3.fromRGB(80, 100, 50),
		attack = "Ranged",
		rank = 3,
	},
	BanditBrute = {
		displayName = "Bandit Brute",
		health = 160,
		walkSpeed = 12,
		aggroRange = 40,
		leashRange = 60,
		attackRange = 6.5,
		damage = 22,
		attackCooldown = 1.6,
		color = Color3.fromRGB(90, 50, 40),
		knockback = 60,
		size = 1.3,
		rank = 3,
	},
	BanditChief = {
		displayName = "Bandit Chief",
		health = 300,
		walkSpeed = 14,
		aggroRange = 55,
		leashRange = 80,
		attackRange = 6,
		damage = 18,
		attackCooldown = 1.3,
		color = Color3.fromRGB(150, 40, 40),
		bomb = { range = 30, radius = 8, damage = 25, cooldown = 5 },
		size = 1.2,
		drops = { from = "BanditChest", rolls = 1, item = "Key_BanditStrongbox" },
		rank = 4,
		hazard = { kind = "Embers", on = "Bomb" },
	},

	-- Lord's Manor
	GuardHound = {
		displayName = "Guard Hound",
		health = 60,
		walkSpeed = 26,
		aggroRange = 50,
		leashRange = 90,
		attackRange = 4.5,
		damage = 8,
		attackCooldown = 0.8,
		color = Color3.fromRGB(60, 45, 35),
		barkRadius = 60,
		size = 0.7,
		rank = 2,
	},
	ManorGuard = {
		displayName = "Manor Guard",
		health = 180,
		walkSpeed = 14,
		aggroRange = 45,
		leashRange = 70,
		attackRange = 6,
		damage = 20,
		attackCooldown = 1.1,
		color = Color3.fromRGB(40, 60, 110),
		rank = 3,
	},
	PatrolCaptain = {
		displayName = "Patrol Captain",
		health = 220,
		walkSpeed = 15,
		aggroRange = 60,
		leashRange = 120,
		attackRange = 40,
		damage = 16,
		attackCooldown = 1.6,
		color = Color3.fromRGB(30, 40, 90),
		attack = "Ranged",
		callsConstables = true,
		rank = 4,
	},

	-- Witch's hut
	SwampWitch = {
		displayName = "Swamp Witch",
		health = 180,
		walkSpeed = 13,
		aggroRange = 50,
		leashRange = 60,
		attackRange = 40,
		damage = 14,
		attackCooldown = 1.6,
		color = Color3.fromRGB(70, 110, 60),
		attack = "Ranged",
		hex = { cooldown = 15, duration = 1.5 },
		blinkOnHit = 10,
		summons = { type = "Toad", count = 5 },
		rank = 4,
		hazard = { kind = "Mire", on = "Special" },
	},
	Toad = {
		displayName = "Swamp Toad",
		health = 25,
		walkSpeed = 14,
		aggroRange = 30,
		leashRange = 40,
		attackRange = 4,
		damage = 4,
		attackCooldown = 1,
		color = Color3.fromRGB(80, 140, 60),
		size = 0.5,
		rank = 1,
	},

	-- Old mine / sewers
	MineGolem = {
		displayName = "Mine Golem",
		health = 400,
		walkSpeed = 10,
		aggroRange = 40,
		leashRange = 50,
		attackRange = 7,
		damage = 30,
		attackCooldown = 2.2,
		color = Color3.fromRGB(110, 100, 90),
		slowImmune = true,
		size = 1.6,
		rank = 4,
		hazard = { kind = "Rubble", on = "Melee" },
		telegraph = { windup = 0.7 }, -- slow, heavy slam
	},
	GiantRat = {
		displayName = "Giant Rat",
		health = 30,
		walkSpeed = 18,
		aggroRange = 35,
		leashRange = 60,
		attackRange = 4,
		damage = 5,
		attackCooldown = 0.8,
		color = Color3.fromRGB(90, 80, 75),
		size = 0.6,
		rank = 1,
	},

	-- 0.46 M10.4 night variants (Config/Night.Variants): spawn at the same
	-- EnemySpawn points only at night; legal creatures with better drops.
	-- [DEFAULT] stats (0.46 autonomous design).
	MoonRat = {
		displayName = "Moon Rat",
		health = 45,
		walkSpeed = 20,
		aggroRange = 40,
		leashRange = 60,
		attackRange = 4,
		damage = 7,
		attackCooldown = 0.8,
		color = Color3.fromRGB(150, 160, 210),
		size = 0.7,
		drops = { from = "SupplyCrate", rolls = 1 },
		rank = 1,
	},
	Nightstalker = {
		displayName = "Nightstalker",
		health = 90,
		walkSpeed = 27,
		aggroRange = 55,
		leashRange = 90,
		attackRange = 4.5,
		damage = 11,
		attackCooldown = 0.8,
		color = Color3.fromRGB(35, 30, 60),
		barkRadius = 60,
		size = 0.8,
		drops = { from = "SupplyCrate", rolls = 2 },
		rank = 3,
	},
	NightBandit = {
		displayName = "Night Raider",
		health = 110,
		walkSpeed = 16,
		aggroRange = 50,
		leashRange = 70,
		attackRange = 5.5,
		damage = 14,
		attackCooldown = 1.1,
		color = Color3.fromRGB(45, 35, 70),
		drops = { from = "BanditChest", rolls = 1 },
		rank = 2,
	},

	-- NPC police (ConstableService), by map tier
	ConstableT1 = constable("Constable", 170, 15, Color3.fromRGB(70, 110, 200), 2),
	ConstableT2 = constable("Sergeant", 220, 18, Color3.fromRGB(60, 90, 190), 3),
	ConstableT3 = constable("Inspector", 280, 22, Color3.fromRGB(50, 70, 170), 4),
	ConstableT4 = constable("Arcane Marshal", 350, 27, Color3.fromRGB(40, 50, 150), 4),

	-- Anywhere
	Mimic = {
		displayName = "Mimic",
		health = 150,
		walkSpeed = 14,
		aggroRange = 40,
		leashRange = 50,
		attackRange = 5,
		damage = 18,
		attackCooldown = 1,
		color = Color3.fromRGB(150, 100, 40),
		biteAnyone = true,
		drops = { from = "BuriedTreasure", rolls = 1 },
		rank = 2,
	},
	GoldenGoblin = {
		displayName = "Golden Goblin",
		health = 80,
		walkSpeed = 24,
		aggroRange = 50,
		leashRange = 1000,
		attackRange = 0,
		damage = 0,
		attackCooldown = 1,
		color = Color3.fromRGB(255, 200, 40),
		attack = "None",
		flees = true,
		size = 0.7,
		lifetime = 60,
		drops = { from = "VaultSafe", rolls = 1 },
		rank = 1,
	}, -- 3 Rare+ rolls
}

-- 0.47 E01: the 32 bible enemies (Config/Enemies047), one type per bible id.
-- Numbers: the bible stats_candidate + the family's movement / ranges
-- ([DEFAULT] 0.47 autonomous design). They spawn only with flag Enemies047.
for _, enemy in Enemies047.List do
	assert(not guards[enemy.id], `Duplicate enemy type {enemy.id}`)
	local family = Enemies047.Families[enemy.family]
	guards[enemy.id] = {
		displayName = enemy.name,
		health = enemy.stats.hp,
		walkSpeed = family.walkSpeed,
		aggroRange = family.aggro,
		leashRange = enemy.stats.leash,
		attackRange = family.range,
		damage = enemy.stats.damage,
		attackCooldown = enemy.stats.cooldown,
		color = family.color,
		attack = if enemy.family == "caster" then "Ranged" else "Melee",
		rank = 1,
		telegraph = { windup = enemy.stats.telegraph },
		family = enemy.family,
		enemy047 = true,
	}
end

return table.freeze(guards)
