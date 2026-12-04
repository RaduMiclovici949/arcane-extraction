--!strict
-- 0.47 E02: the eight new permanent bosses (bible Encounters_80 kind
-- "permanent_boss", GDE.Boss.01-08), the 16 summon contracts and the four
-- wandering variants. Data only; runtime: server Util/BossArena047 (phases),
-- Util/BossRules047 (pure rules), EncounterService (spawn, contribution,
-- settlement), behind the Bosses047 flag. The eight inherited bosses
-- (H.B1..A.B2) and the nine event / quest variants are unchanged and are not
-- listed here: they are never re-counted as new permanent bosses.
--
-- A boss has three phases, each with its own telegraphed, MARKED hazard and
-- its own counter mechanic (`mechanic.verb`). Phase changes are server
-- health thresholds only (bible hp_above 0.7 / 0.35): while a phase's
-- mechanic is unsolved the boss is protected; solving it exposes the boss for
-- `ExposeSeconds`, then the mechanic re-arms (never auto-credited). Damage
-- can never skip a phase (health stops at the threshold).
-- Verbs:
--   ground  operate each part only while it is visibly charged (charge cycles)
--   turn    operate every named control, any order
--   path    stand in the lit safe zone when the marked zones fire (rounds)
--   fit     lift a loose piece and fit it into its marked socket
--   align   operate the markers that match the shown sign; a false one bursts
--   abort   operate the abort lever before each cycle's deadline
--   strike  break the exposed weak point (spells / wand strike), optionally
--           only while its window is open
-- Hazards (marked, telegraphed `telegraphSeconds` before they fire; a player
-- inside when one fires takes `stats.damage` and loses the challenge):
--   lanes {marked, of}, pulse {radius}, ring {inner, outer}, flood {island},
--   squares {marked} (of a 3 x 3 grid)
-- [DEFAULT] (0.47 autonomous design): stand-in bodies, verbs and hazard
-- shapes per bible telegraph / counter, every number marked below.

export type Hazard = {
	kind: "lanes" | "pulse" | "ring" | "flood" | "squares",
	marked: number?,
	of: number?,
	radius: number?,
	inner: number?,
	outer: number?,
	island: number?,
}
export type Mechanic = {
	verb: "ground" | "turn" | "path" | "fit" | "align" | "abort" | "strike",
	parts: { string }?, -- ground / turn / fit (pieces) / strike (one weak point)
	sockets: { string }?, -- fit
	shape: ("lanes" | "wedge" | "grid")?, -- path
	count: number?, -- path zones / align markers / abort cycles
	safe: number?, -- path (grid): safe squares per round
	rounds: number?, -- path
	window: boolean?, -- strike: only while the window is open
}
export type Phase = {
	threshold: number, -- the phase ends at this health fraction (0 = defeat)
	telegraph: string,
	counter: string,
	hazard: Hazard?,
	mechanic: Mechanic,
}
export type Boss = {
	id: string,
	name: string,
	region: string,
	district: string,
	habitat: string, -- bible GDE.Site.* (Config/Exploration047 when explored)
	-- bible Encounters_80 `exit`: "<site id>.<room id>", the built exit room the
	-- recovery lane + permanent gate lead toward (0.47 E OB-E-31; unbuilt =
	-- the arena is not placed and Start_ refuses: Util/BossRules047.exitRoom)
	exit: string,
	family: string,
	signature: string,
	enemy: string, -- Config/Guards stand-in body
	stats: { hp: number, damage: number, telegraphSeconds: number, cooldownSeconds: number, leash: number },
	title: string, -- Config/Cosmetics title granted for the challenge
	phases: { Phase },
}

local function stats(hp: number, damage: number)
	-- bible stats_candidate: telegraph 1.4 s, attack cooldown 4 s, leash 60
	return { hp = hp, damage = damage, telegraphSeconds = 1.4, cooldownSeconds = 4, leash = 60 }
end

local bosses: { Boss } = {
	{
		id = "GDE.Boss.01",
		name = "Reedwheel, the Riverbound Colossus",
		region = "H",
		district = "H.D04",
		habitat = "GDE.Site.H.D04.6",
		exit = "GDE.Site.H.D04.4.exit",
		family = "wheelkeeper",
		signature = "The Reedwheel",
		enemy = "MineGolem",
		stats = stats(1700, 22),
		title = "TitleWitnessReedwheel",
		phases = {
			{
				threshold = 0.7,
				telegraph = "The wheel surges across the marked channels",
				counter = "Ground the gear",
				hazard = { kind = "lanes", marked = 2, of = 3 },
				mechanic = { verb = "ground", parts = { "River gear" } },
			},
			{
				threshold = 0.35,
				telegraph = "The gears jam",
				counter = "Operate the two bypass handles",
				hazard = { kind = "pulse", radius = 12 },
				mechanic = { verb = "turn", parts = { "West bypass handle", "East bypass handle" } },
			},
			{
				threshold = 0,
				telegraph = "The flood rises",
				counter = "Strike the stalled axle",
				hazard = { kind = "flood", island = 10 },
				mechanic = { verb = "strike", parts = { "Stalled axle" } },
			},
		},
	},
	{
		id = "GDE.Boss.02",
		name = "Mournroot, the Warden of the Forgotten",
		region = "H",
		district = "H.D08",
		habitat = "GDE.Site.H.D08.6",
		exit = "GDE.Site.H.D08.4.exit",
		family = "mourner",
		signature = "The Duskroot",
		enemy = "Warden",
		stats = stats(1700, 22),
		title = "TitleWitnessMournroot",
		phases = {
			{
				threshold = 0.7,
				telegraph = "Ivy marks three paths",
				counter = "Follow the lit path",
				mechanic = { verb = "path", shape = "lanes", count = 3, rounds = 2 },
			},
			{
				threshold = 0.35,
				telegraph = "Echoes mourn at the stones",
				counter = "Restore the two name plaques",
				hazard = { kind = "ring", inner = 8, outer = 16 },
				mechanic = {
					verb = "fit",
					parts = { "Erased name", "Second erased name" },
					sockets = { "First name plaque", "Second name plaque" },
				},
			},
			{
				threshold = 0,
				telegraph = "Roots cover the arena",
				counter = "Break the exposed heart root",
				hazard = { kind = "squares", marked = 5 },
				mechanic = { verb = "strike", parts = { "Heart root" }, window = true },
			},
		},
	},
	{
		id = "GDE.Boss.03",
		name = "The Galeheart Beneath Silverport",
		region = "S",
		district = "S.D07",
		habitat = "GDE.Site.S.D07.6",
		exit = "GDE.Site.S.D07.4.exit",
		family = "siphon",
		signature = "The Lowwater",
		enemy = "BanditBrute",
		stats = stats(3400, 30),
		title = "TitleWitnessGaleheart",
		phases = {
			{
				threshold = 0.7,
				telegraph = "Pressure builds at two valves",
				counter = "Vent the charged valves",
				hazard = { kind = "pulse", radius = 9 },
				mechanic = { verb = "ground", parts = { "West valve", "East valve" } },
			},
			{
				threshold = 0.35,
				telegraph = "Water sweeps through the marked channels",
				counter = "Take the dry walkway",
				mechanic = { verb = "path", shape = "lanes", count = 4, rounds = 2 },
			},
			{
				threshold = 0,
				telegraph = "The regulator overheats",
				counter = "Strike the cooling core",
				hazard = { kind = "ring", inner = 6, outer = 18 },
				mechanic = { verb = "strike", parts = { "Cooling core" }, window = true },
			},
		},
	},
	{
		id = "GDE.Boss.04",
		name = "Tempest, Sovereign of the Breakwater",
		region = "S",
		district = "S.D10",
		habitat = "GDE.Site.S.D10.6",
		exit = "GDE.Site.S.D10.4.exit",
		family = "tempest",
		signature = "The Breakwatch",
		enemy = "BanditChief",
		stats = stats(3400, 30),
		title = "TitleWitnessTempest",
		phases = {
			{
				threshold = 0.7,
				telegraph = "Wind flags mark the wave lines",
				counter = "Move into the safe gap",
				mechanic = { verb = "path", shape = "lanes", count = 3, rounds = 3 },
			},
			{
				threshold = 0.35,
				telegraph = "The lightning rods overcharge",
				counter = "Ground the two rods",
				hazard = { kind = "lanes", marked = 1, of = 3 },
				mechanic = { verb = "ground", parts = { "North rod", "South rod" } },
			},
			{
				threshold = 0,
				telegraph = "The storm eye opens",
				counter = "Strike during the calm eye",
				hazard = { kind = "ring", inner = 14, outer = 26 },
				mechanic = { verb = "strike", parts = { "Storm eye" }, window = true },
			},
		},
	},
	{
		id = "GDE.Boss.05",
		name = "Asterion, the Unwritten Star",
		region = "M",
		district = "M.D05",
		habitat = "GDE.Site.M.D05.6",
		exit = "GDE.Site.M.D05.4.exit",
		family = "constellation",
		signature = "The Starwatch",
		enemy = "SwampWitch",
		stats = stats(7000, 40),
		title = "TitleWitnessAsterion",
		phases = {
			{
				threshold = 0.7,
				telegraph = "Three lens beams rotate",
				counter = "Follow the safe wedge",
				mechanic = { verb = "path", shape = "wedge", count = 3, rounds = 3 },
			},
			{
				threshold = 0.35,
				telegraph = "False stars mark traps",
				counter = "Align the true star markers",
				mechanic = { verb = "align", count = 4 },
			},
			{
				threshold = 0,
				telegraph = "The central lens darkens",
				counter = "Strike the darkened lens",
				hazard = { kind = "ring", inner = 10, outer = 20 },
				mechanic = { verb = "strike", parts = { "Darkened lens" }, window = true },
			},
		},
	},
	{
		id = "GDE.Boss.06",
		name = "The Gatekeeper of the Broken Road",
		region = "M",
		district = "M.D09",
		habitat = "GDE.Site.M.D09.6",
		exit = "GDE.Site.M.D09.4.exit",
		family = "arch",
		signature = "The Screeshard",
		enemy = "MineGolem",
		stats = stats(7000, 40),
		title = "TitleWitnessGatekeeper",
		phases = {
			{
				threshold = 0.7,
				telegraph = "Stones fall on the marked squares",
				counter = "Follow the survey marks",
				mechanic = { verb = "path", shape = "grid", count = 9, safe = 3, rounds = 2 },
			},
			{
				threshold = 0.35,
				telegraph = "Fragmented arches close the lanes",
				counter = "Fit the two loose fragments",
				hazard = { kind = "lanes", marked = 2, of = 4 },
				mechanic = {
					verb = "fit",
					parts = { "Loose fragment", "Second loose fragment" },
					sockets = { "West arch socket", "East arch socket" },
				},
			},
			{
				threshold = 0,
				telegraph = "The keystone descends",
				counter = "Hit the exposed keystone",
				hazard = { kind = "squares", marked = 4 },
				mechanic = { verb = "strike", parts = { "Exposed keystone" } },
			},
		},
	},
	{
		id = "GDE.Boss.07",
		name = "Vharax, the Last Wyrm",
		region = "A",
		district = "A.D09",
		habitat = "GDE.Site.A.D09.6",
		exit = "GDE.Site.A.D09.4.exit",
		family = "wyrm",
		signature = "The Far Reliquary Wyrm",
		enemy = "GuardHound",
		stats = stats(12500, 52),
		title = "TitleWitnessVharax",
		phases = {
			{
				threshold = 0.7,
				telegraph = "The rib sweep marks the next platform",
				counter = "Retreat through the marked safe lane",
				mechanic = { verb = "path", shape = "lanes", count = 4, rounds = 3 },
			},
			{
				threshold = 0.35,
				telegraph = "Relic prisms pulse in rings",
				counter = "Stabilize the two relic prisms",
				hazard = { kind = "ring", inner = 6, outer = 14 },
				mechanic = { verb = "ground", parts = { "West relic prism", "East relic prism" } },
			},
			{
				threshold = 0,
				telegraph = "The wyrm coils around the failing pedestal",
				counter = "Strike the exposed skull after the coil",
				hazard = { kind = "pulse", radius = 14 },
				mechanic = { verb = "strike", parts = { "Exposed skull" }, window = true },
			},
		},
	},
	{
		id = "GDE.Boss.08",
		name = "The Horizon Sentinel, Keeper of the Void",
		region = "A",
		district = "A.D08",
		habitat = "GDE.Site.A.D08.6",
		exit = "GDE.Site.A.D08.4.exit",
		family = "interlock",
		signature = "The Horizonward",
		enemy = "ManorGuard",
		stats = stats(12500, 52),
		title = "TitleWitnessHorizon",
		phases = {
			{
				threshold = 0.7,
				telegraph = "The reserve drains visibly",
				counter = "Abort the two test cycles",
				mechanic = { verb = "abort", count = 2 },
			},
			{
				threshold = 0.35,
				telegraph = "The beam sweeps the marked lanes",
				counter = "Ground the spare relay",
				hazard = { kind = "lanes", marked = 2, of = 3 },
				mechanic = { verb = "ground", parts = { "Spare relay" } },
			},
			{
				threshold = 0,
				telegraph = "Emergency mode exposes the relay",
				counter = "Strike during the reset window",
				hazard = { kind = "ring", inner = 8, outer = 18 },
				mechanic = { verb = "strike", parts = { "Exposed relay" }, window = true },
			},
		},
	},
}

-- bible Boss_Summon_Contracts_16: an optional ritual at the boss's arena. It
-- starts the encounter only for a player holding a verified regional clue
-- (an explored secret: ExploreRules.discovered) and only through the
-- encounter's own scheduler (one instance, respawn time, eligibility). It
-- never resets, rerolls or adds a reward.
export type Summon = { id: string, boss: string, ritual: string }
local summons: { Summon } = {}
-- the inherited bosses' ritual districts are their arena districts (bible)
for _, row in
	{
		{ "H.B1", "H.D07" },
		{ "H.B2", "H.D10" },
		{ "S.B1", "S.D05" },
		{ "S.B2", "S.D04" },
		{ "M.B1", "M.D07" },
		{ "M.B2", "M.D10" },
		{ "A.B1", "A.D06" },
		{ "A.B2", "A.D10" },
	}
do
	table.insert(summons, { id = `GDE.Summon.{row[1]}`, boss = row[1], ritual = `GDE.Ritual.{row[2]}` })
end
for _, boss in bosses do
	table.insert(summons, { id = `GDE.Summon.{boss.id}`, boss = boss.id, ritual = `GDE.Ritual.{boss.district}` })
end

-- bible Wandering_Boss_Variants_4: one active instance per region walking its
-- route; a public district warning (never a player position); the boss's own
-- contribution, reward and respawn time; never a new permanent boss.
export type Wandering = {
	id: string,
	boss: string,
	region: string,
	route: { string }, -- district ids, in order
	event: string, -- bible eligible event (the events lane calls TryStartWandering)
	chance: number, -- bible spawn_probability_candidate
}
local wandering: { Wandering } = {
	{
		id = "GDE.Wandering.H",
		boss = "GDE.Boss.01",
		region = "H",
		route = { "H.D04", "H.D03", "H.D05" },
		event = "GDE.Event.H.Chain.2",
		chance = 0.05,
	},
	{
		id = "GDE.Wandering.S",
		boss = "GDE.Boss.03",
		region = "S",
		route = { "S.D07", "S.D06", "S.D08" },
		event = "GDE.Event.S.Chain.2",
		chance = 0.05,
	},
	{
		id = "GDE.Wandering.M",
		boss = "GDE.Boss.05",
		region = "M",
		route = { "M.D05", "M.D04", "M.D10" },
		event = "GDE.Event.M.Chain.2",
		chance = 0.05,
	},
	{
		id = "GDE.Wandering.A",
		boss = "GDE.Boss.07",
		region = "A",
		route = { "A.D09", "A.D08", "A.D10" },
		event = "GDE.Event.A.Chain.2",
		chance = 0.05,
	},
}

-- 0.47 E catalogue audit (FA-0.47-03): the bible challenge title of the eight
-- inherited permanent bosses (Encounters_80 expansion_challenge.title). Their
-- challenge (OB-E-11) grants it like a new boss's `title`; ids in Config/Cosmetics.
local inheritedTitles: { [string]: string } = {
	["H.B1"] = "TitleWitnessBellkeeper",
	["H.B2"] = "TitleWitnessBlackstoneHound",
	["S.B1"] = "TitleWitnessBellDiver",
	["S.B2"] = "TitleWitnessExchequerGolem",
	["M.B1"] = "TitleWitnessErrataChoir",
	["M.B2"] = "TitleWitnessRelayCustodian",
	["A.B1"] = "TitleWitnessCrownsProxy",
	["A.B2"] = "TitleWitnessLastAnchorage",
}

local byId: { [string]: Boss } = {}
for _, boss in bosses do
	assert(not byId[boss.id] and #boss.phases == 3, `Bosses047: bad boss {boss.id}`)
	byId[boss.id] = boss
end
local summonByBoss: { [string]: Summon } = {}
for _, summon in summons do
	summonByBoss[summon.boss] = summon
end
local wanderingById: { [string]: Wandering } = {}
for _, variant in wandering do
	assert(byId[variant.boss], `Bosses047: wandering {variant.id} needs a new boss`)
	wanderingById[variant.id] = variant
end

local function deepFreeze(t: any): any
	for _, v in t do
		if type(v) == "table" and not table.isfrozen(v) then
			deepFreeze(v)
		end
	end
	return table.freeze(t)
end

return deepFreeze({
	List = bosses,
	ById = byId,
	Summons = summons,
	SummonByBoss = summonByBoss,
	Wandering = wandering,
	WanderingById = wanderingById,
	InheritedTitles = inheritedTitles,
	-- [DEFAULT] (0.47 autonomous design)
	ArenaRadius = 60, -- bible leash 60
	WipeSeconds = 40,
	ExposeSeconds = 20, -- a solved mechanic exposes the boss this long, then re-arms
	ChargeOnSeconds = 3, -- ground: a part stays charged this long ...
	ChargeOffSeconds = 2, -- ... then rests (one charged part at a time)
	AbortSeconds = 12, -- abort: a cycle's deadline
	StrikeHealth = 0.06, -- strike: weak point breaks after this share of the boss's base health
	WindowOpenSeconds = 4, -- strike window open / closed
	WindowClosedSeconds = 3,
	WanderDwellSeconds = 240, -- an unengaged wanderer moves to the next route stop
	WanderOffset = Vector3.new(30, 0, 50), -- a wandering stop, from its route district center
	SiteGap = 25, -- arena center: studs out from its habitat site's door wall (no district fallback, OB-E-09)
})
