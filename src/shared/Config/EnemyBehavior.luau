--!strict
-- 0.46 WP16 enemy behaviour data (WS.53 visible states + telegraphs, WS.56
-- ranks by tactics and hazard combinations). AIService runs it through the
-- pure rules in ServerScriptService/Server/Util/EnemyTactics; the client
-- (EnemyIntentController) only draws it. Per-type overrides live on the
-- enemy in Config/Guards (`rank`, `telegraph`, `hazard`).
-- [DEFAULT] (0.46 autonomous design) for every number and icon here.

export type StateId =
	"Idle"
	| "Investigate"
	| "Chase"
	| "Telegraph"
	| "Attack"
	| "Leash"
	| "Flee"
	| "Retreat"
	| "Cover"
	| "Patrol"
	| "Recover"
export type Shape = "Circle" | "Square" | "Diamond" | "Pill"
export type StateLook = { icon: string, label: string, color: Color3, shape: Shape? }
export type TelegraphKind = "Melee" | "Ranged" | "Special"
export type TelegraphDef = { windup: number, radius: number?, grace: number? }
export type TraitId = "CallAllies" | "Flank" | "Kite" | "Combo" | "Cover" | "RetreatHeal" | "Hazard"
export type HazardDef = {
	displayName: string,
	radius: number,
	seconds: number,
	damagePerSecond: number?,
	status: string?, -- Config/Statuses id, refreshed while inside
	magnitude: number?,
	color: Color3,
	material: Enum.Material,
	glyph: string,
}
export type ComboDef = {
	id: string,
	displayName: string,
	hazard: string, -- Hazards id the target stands in
	trigger: "Knockback" | "Melee" | "Ranged" | "Special", -- what the second enemy hits it with
	damage: number?,
	status: string?,
	seconds: number?,
	magnitude: number?,
}

-- Okabe-Ito colour-blind-safe palette; every state also has its own glyph,
-- shape and word, so colour is never the only cue.
local YELLOW = Color3.fromRGB(240, 228, 66)
local ORANGE = Color3.fromRGB(230, 159, 0)
local VERMILLION = Color3.fromRGB(213, 94, 0)
local SKY = Color3.fromRGB(86, 180, 233)
local GREEN = Color3.fromRGB(0, 158, 115)
local GREY = Color3.fromRGB(190, 190, 190)
local PURPLE = Color3.fromRGB(204, 121, 167)

return table.freeze({
	-- WS.53: replicated as the model attribute "AIState"; Idle shows nothing
	States = table.freeze({
		Idle = { icon = "", label = "", color = GREY },
		Investigate = { icon = "?", label = "Searching", color = YELLOW, shape = "Circle" },
		Chase = { icon = "!", label = "Hunting", color = ORANGE, shape = "Diamond" },
		Telegraph = { icon = "!!", label = "Attack coming", color = VERMILLION, shape = "Square" },
		Attack = { icon = "!", label = "Fighting", color = ORANGE, shape = "Diamond" },
		Leash = { icon = "<<", label = "Giving up", color = GREY, shape = "Pill" },
		Flee = { icon = ">>", label = "Fleeing", color = SKY, shape = "Pill" },
		Retreat = { icon = "+", label = "Regrouping", color = GREEN, shape = "Circle" },
		Cover = { icon = "#", label = "Taking cover", color = PURPLE, shape = "Square" },
		-- 0.47 E01 (Config/Enemies047 families): walking its route; the counter window
		Patrol = { icon = "..", label = "Patrolling", color = GREY, shape = "Pill" },
		Recover = { icon = "*", label = "Exposed", color = GREEN, shape = "Diamond" },
	} :: { [StateId]: StateLook }),

	-- WS.53: every attack waits this long after its ground marker appears.
	-- Melee: a ring of the enemy's reach; you are hit only if still inside
	-- reach + grace. Ranged / Special: a circle on where you stood; you are
	-- hit only if still inside it. Config/Guards `telegraph` overrides.
	Telegraph = table.freeze({
		Melee = { windup = 0.45, grace = 1.5 },
		Ranged = { windup = 0.6, radius = 5 },
		Special = { windup = 0.8, radius = 5 },
	} :: { [TelegraphKind]: TelegraphDef }),
	MinWindup = 0.3, -- accessibility floor: no attack is ever faster than this
	MarkerColors = table.freeze({ Melee = ORANGE, Ranged = VERMILLION, Special = PURPLE } :: { [string]: Color3 }),

	-- WS.56: a rank is a set of tactics, not more health. Config/Guards
	-- `rank` (1-4); an authored "elite" spawn is one rank higher (max 4).
	Ranks = table.freeze({
		{ id = "Minion", traits = {} :: { TraitId } },
		{ id = "Soldier", traits = { "CallAllies" } :: { TraitId } },
		{ id = "Veteran", traits = { "CallAllies", "Flank", "Kite", "Combo" } :: { TraitId } },
		{
			id = "Elite",
			traits = { "CallAllies", "Flank", "Kite", "Combo", "Cover", "RetreatHeal", "Hazard" } :: { TraitId },
		},
	}),
	-- Which attack kinds a trait applies to (others ignore it).
	TraitAttacks = table.freeze({
		CallAllies = { Melee = true, Ranged = true },
		Flank = { Melee = true },
		Kite = { Ranged = true },
		Combo = { Melee = true, Ranged = true },
		Cover = { Ranged = true },
		RetreatHeal = { Melee = true, Ranged = true },
		Hazard = { Melee = true, Ranged = true },
	} :: { [TraitId]: { [string]: boolean } }),
	Traits = table.freeze({
		CallAllies = { radius = 45 }, -- on first sight, allies of the same side this close join in
		Flank = { angle = 55, engagedWithin = 10 }, -- approach from the side while an ally holds the front
		Kite = { min = 0.45, max = 0.85, strafe = 8 }, -- hold a band of attackRange and strafe between shots
		Cover = { below = 0.5, radius = 14, seconds = 3, cooldown = 12, samples = 8 }, -- break line of sight when hurt
		-- fraction of max health. 0.49 F7 (D49-E1) [DEFAULT] (0.49 autonomous design):
		-- was 6 %/s for 4 s every 25 s (24 % a retreat, 18 HP/s on a 300 HP chief,
		-- more than a starter's sustained 10 DPS). Now at most 15 % once per fight,
		-- and nothing while it is being hit (hurtPause): pressure stops the mend.
		RetreatHeal = { below = 0.35, seconds = 3, healPerSecond = 0.05, cooldown = 30, hurtPause = 1.5, perFight = 1 },
	}),

	-- 0.49 F19 (D49-E2): commitment and hysteresis, so the replicated "AIState"
	-- changes only on real transitions. [DEFAULT] (0.49 autonomous design).
	--   holdSeconds : a calm or engaged state stays at least this long before it
	--                 gives way to another calm / engaged one (Chase <-> Attack,
	--                 Idle <-> Patrol ...). Events and reactions never wait:
	--                 HardStates either side, or calm -> engaged / Investigate.
	--   rangeExit   : "in range" (Attack) holds until the target is this many
	--                 times the attack range away (enter at 1x)
	--   targetGrace : a target that stands out of reach (past the leash margin,
	--                 or far out of sight range) is kept this long before the
	--                 enemy gives up (it may step back in)
	--   leashMargin : studs past the leash a target it already fights may stand
	--                 (it is still noticed only inside the leash). The Hollowmere
	--                 bible enemies have a 34-stud leash and see 26-32 studs: a
	--                 player one step back fully reset them before
	--   homeEnter / homeExit : studs from its post; at home within homeEnter,
	--                 away again only past homeExit
	Commit = table.freeze({
		holdSeconds = 1,
		rangeExit = 1.3,
		targetGrace = 2.5,
		leashMargin = 12,
		homeEnter = 3,
		homeExit = 6,
	}),
	HardStates = table.freeze({
		Telegraph = true,
		Recover = true,
		Retreat = true,
		Cover = true,
		Flee = true,
		Leash = true,
	} :: { [string]: boolean }),
	EngagedStates = table.freeze({ Chase = true, Attack = true } :: { [string]: boolean }),

	-- 0.49 F14 (D49-E3): one overhead stack per enemy, drawn by the client
	-- (EnemyIntentController), bottom up: health, name + rank, state word,
	-- badge, then the instructions. Instructions show only in the states that
	-- need them: the wind-up (what to watch, how to counter) and the exposed
	-- window (the counter). The stack starts headGap studs above the head
	-- (clear of the rising damage numbers) and grows upward.
	-- [DEFAULT] (0.49 autonomous design)
	Stack = table.freeze({
		headGap = 3.6,
		width = 240,
		Instructions = table.freeze({
			Telegraph = table.freeze({ "Tell", "Counter", "Elite" }),
			Recover = table.freeze({ "Counter", "Elite" }),
		} :: { [string]: { string } }),
	}),

	-- WS.56 hazard zones an enemy with the Hazard trait leaves (Config/Guards
	-- `hazard = { kind, on }`). They hurt only players that enemy would attack.
	Hazards = table.freeze({
		Embers = {
			displayName = "Embers",
			radius = 7,
			seconds = 5,
			damagePerSecond = 4,
			color = VERMILLION,
			material = Enum.Material.Neon,
			glyph = "^^",
		},
		Mire = {
			displayName = "Mire",
			radius = 8,
			seconds = 6,
			status = "Slow",
			magnitude = 0.6,
			color = GREEN,
			material = Enum.Material.Mud,
			glyph = "~~",
		},
		Rubble = {
			displayName = "Rubble",
			radius = 6,
			seconds = 5,
			status = "Slow",
			magnitude = 0.75,
			color = GREY,
			material = Enum.Material.Slate,
			glyph = "::",
		},
	} :: { [string]: HazardDef }),
	-- A hit of `trigger` from an enemy with the Combo trait on a target
	-- standing in `hazard` adds this. Composed by data: any enemy that leaves
	-- the hazard plus any other that lands the trigger.
	Combos = table.freeze({
		{
			id = "Scorched",
			displayName = "Scorched!",
			hazard = "Embers",
			trigger = "Knockback",
			damage = 12,
			status = "Burn",
			seconds = 3,
			magnitude = 4,
		},
		{ id = "Pinned", displayName = "Pinned!", hazard = "Mire", trigger = "Ranged", status = "Root", seconds = 1.2 },
		{ id = "Crushed", displayName = "Crushed!", hazard = "Rubble", trigger = "Melee", damage = 10 },
		{
			id = "Bogged",
			displayName = "Bogged down!",
			hazard = "Mire",
			trigger = "Melee",
			status = "Slow",
			seconds = 2,
			magnitude = 0.4,
		},
	} :: { ComboDef }),
})
