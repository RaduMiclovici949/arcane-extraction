--!strict
-- Boss encounters (0.3 completion, F02). Records follow the 0.4.2 catalog
-- shape (content/0.4.2/catalog/bosses.json, Codex-owned): id, region, name,
-- arena (logical anchor), phases (three beats), reward, personalSettlement.
-- Only the RUNTIME binding lives here: which enemy type stands in until the
-- 0.5 model exists, health scale, and the claim reward. One representative
-- fixture (H.B1) is bound; the other seven bind through the import adapter
-- when their arenas are bound.
--
-- Arenas: logical anchor -> map position. Empty until the Hollowmere
-- crosswalk is accepted (Codex G0-02), so live spawns FAIL CLOSED; Studio
-- tests start an encounter at a given position (EncounterService hook).

export type Binding = {
	id: string, -- catalog boss id (e.g. "H.B1")
	displayName: string,
	region: string,
	arena: string, -- logical anchor
	phases: { string },
	enemy: string, -- Config/Guards stand-in type
	healthScale: number,
	rewardGold: number, -- candidate personal claim (run gold, secured by extracting)
	wipeSeconds: number, -- no living contributor near the arena this long = failed attempt
	arenaRadius: number,
	bosses047: boolean?, -- 0.47 E02 new permanent boss (Config/Bosses047; Bosses047 flag)
}

local list: { Binding } = {
	{
		id = "EB.EV14.H", -- F06: the Hollow King event's Hollowmere variant
		displayName = "The Hollow King",
		region = "H",
		arena = "H.EV14",
		phases = {
			"The crown wakes: the dead rise around the green",
			"The Hollow King walks; stay out of his path",
			"The crown cracks: strike it together",
		},
		enemy = "MineGolem",
		healthScale = 6,
		rewardGold = 400,
		wipeSeconds = 60,
		arenaRadius = 150,
	},
	{
		id = "H.B1",
		displayName = "Bellkeeper Under the Weir",
		region = "H",
		arena = "H.D07",
		phases = {
			"Three bell rings close the downstream lane",
			"Hold at the high-water markers until the sluice opens",
			"Turn two legal release wheels; punish the exposed clapper",
		},
		enemy = "BanditChief",
		healthScale = 4,
		rewardGold = 300,
		wipeSeconds = 60,
		arenaRadius = 120,
	},
}

-- 0.47 E02: the eight new permanent bosses bind here too (stand-in body,
-- arena radius, wipe time), generated from Config/Bosses047 so ConfigCheck
-- validates them like every other binding. They spawn only with the
-- Bosses047 flag (EncounterService); phases / stats live in Bosses047.
local Bosses047 = require(script.Parent.Bosses047)
for _, boss in Bosses047.List do
	local phases: { string } = {}
	for _, phase in boss.phases do
		table.insert(phases, phase.telegraph)
	end
	table.insert(list, {
		id = boss.id,
		displayName = boss.name,
		region = boss.region,
		arena = boss.habitat,
		phases = phases,
		enemy = boss.enemy,
		healthScale = 1, -- base health is stats.hp (bible stats_candidate), not the body's
		rewardGold = 0, -- rewards: signature roll + jackpot draw (activity award)
		wipeSeconds = Bosses047.WipeSeconds,
		arenaRadius = Bosses047.ArenaRadius,
		bosses047 = true,
	})
end

local byId: { [string]: Binding } = {}
for _, def in list do
	assert(not byId[def.id], `Duplicate encounter {def.id}`)
	assert(#def.phases == 3, `Encounter {def.id}: three phases`)
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	Version = 1,
	List = table.freeze(list),
	ById = table.freeze(byId),
	Arenas = table.freeze({} :: { [string]: Vector3 }), -- bound by the accepted crosswalk only
	-- 0.45 (D8, founder F03 2026-12-02): a permanent boss defeated on this
	-- server can be challenged again only after its respawn time. F02 grants a
	-- reward per genuine spawn; without a respawn time players could spawn one
	-- at will. 30 minutes is an APPROVED PROVISIONAL value (balance in 0.47).
	PermanentRespawnSeconds = 1800, -- default for any boss not listed below
	-- Per boss (catalog ids; tune in 0.47). Checked by Util/ConfigCheck.
	RespawnSecondsByBoss = table.freeze({
		["H.B1"] = 1800,
		["H.B2"] = 1800,
		["S.B1"] = 1800,
		["S.B2"] = 1800,
		["M.B1"] = 1800,
		["M.B2"] = 1800,
		["A.B1"] = 1800,
		["A.B2"] = 1800,
		-- 0.47 E02 new permanent bosses: same provisional 30 min [DEFAULT] (0.47 autonomous design)
		["GDE.Boss.01"] = 1800,
		["GDE.Boss.02"] = 1800,
		["GDE.Boss.03"] = 1800,
		["GDE.Boss.04"] = 1800,
		["GDE.Boss.05"] = 1800,
		["GDE.Boss.06"] = 1800,
		["GDE.Boss.07"] = 1800,
		["GDE.Boss.08"] = 1800,
	} :: { [string]: number }),
})
