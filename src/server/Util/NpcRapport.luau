--!strict
-- 0.47 D01 relationships, memory and rumors for the roster NPCs (pure,
-- unit-tested; NpcService talks). Verified state only: everything is read
-- from facts the profile already saves, nothing new is stored and nothing is
-- tracked privately per NPC.
--   facts read: Quests.Done (quests this NPC gave, quests of its district),
--               Receipts trail:<id> (a treasure trail completed),
--               a secret discovered (Shared/Util/ExploreRules.discovered,
--               the one discovery predicate the quest gates read too),
--               the RunState attribute (Red = wanted right now),
--               0.47 D seams: the NPC region's standing (Factions047 only,
--               Extras.Reputation Region<R>; dialogue tone only, gates nothing).
--   tiers [DEFAULT] (0.47 autonomous design):
--               trusted    = finished a quest this NPC gave, or TrustDistrictQuests
--                            quests of its district, or regional standing
--                            "Trusted" (Factions.Regional, 60)
--               acquainted = finished a quest of its district, or solved the
--                            mystery its rumor points to, or regional
--                            standing "Familiar" (20)
--               stranger   = otherwise
--   lines:      Red -> only the public-desk line and the greeting.
--               Otherwise (NpcDialogue precedence: active quest first) the
--               solved-mystery line (only after the trail / secret is really
--               done: no spoiler before discovery), the trust line (trusted),
--               the personal line (acquainted+), the rumor (until its target is
--               done: no clue after the source is spent) and the greeting.
--   rumors:     a rumor's bible target resolves to a live runtime secret
--               (Config/Secrets, catalog secrets; exploration secrets only
--               where the batch is built) with the treasure trail built for
--               it as fallback (server Config/TreasureTrails bibleSecret), or
--               to that trail alone.
--               Unresolved targets are seams: the NPC does not tell them.

local Shared = game:GetService("ReplicatedStorage").Shared
local Text = require(Shared.Util.Text)
local ExploreRules = require(Shared.Util.ExploreRules)
local Factions = require(Shared.Config.Factions)
local NpcDialogue = require(script.Parent.NpcDialogue)
local TreasureHunt = require(script.Parent.TreasureHunt)

local NpcRapport = {}

NpcRapport.TrustDistrictQuests = 3 -- [DEFAULT] (0.47 autonomous design)

export type Tier = "stranger" | "acquainted" | "trusted"
export type Target = { kind: "secret" | "trail", id: string, trail: string? } -- trail: fallback of a secret
export type Sources = { secrets: { [string]: boolean }, trails: { any } } -- trails: { id, bibleSecret }
export type Facts = {
	red: boolean,
	questsWithNpc: number,
	districtQuests: number,
	targetDone: boolean, -- the rumor's target (trail / secret) is completed
	regional: number, -- the NPC region's standing (0 unless Factions047)
}
export type QuestIndex = { [string]: { giver: string?, location: string? } }

-- giver / district of every quest the profile can have finished: the 0.4.2
-- catalog quests and the legacy Config/Quests (read only).
-- 0.47 D seams: `quests047` (Config/Quests047 ById) adds the 180 new
-- quests: their giver is the roster NPC, their district is `district`.
function NpcRapport.questIndex(
	catalog: { [string]: any },
	legacy: { [string]: any },
	quests047: { [string]: any }?
): QuestIndex
	local out: QuestIndex = {}
	for id, def in legacy do
		out[id] = { giver = def.giver }
	end
	for id, def in catalog do
		out[id] = { giver = def.giver, location = def.location }
	end
	if quests047 then
		for id, def in quests047 do
			out[id] = { giver = def.giver, location = def.district }
		end
	end
	return out
end

-- Where a rumor's bible target lives in the runtime, if anywhere.
-- A live secret wins; the trail built for it stays as its fallback.
function NpcRapport.resolve(target: string, sources: Sources): Target?
	local trailId: string? = nil
	for _, trail in sources.trails do
		if trail.bibleSecret == target then
			trailId = trail.id
			break
		end
	end
	if sources.secrets[target] then
		return { kind = "secret", id = target, trail = trailId }
	end
	return if trailId then { kind = "trail", id = trailId } else nil
end

-- Read-only facts for one NPC from a loaded profile. `hasReceipt` checks a
-- receipt key (ReceiptService:Has). `factions`: Factions047 is on (the
-- region's standing is read; npc.region names the region).
function NpcRapport.facts(
	npc: { id: string, district: string, region: string? },
	data: any,
	quests: QuestIndex,
	target: Target?,
	hasReceipt: (string) -> boolean,
	red: boolean,
	factions: boolean?
): Facts
	local facts: Facts = { red = red, questsWithNpc = 0, districtQuests = 0, targetDone = false, regional = 0 }
	if factions and npc.region and type(data) == "table" and type(data.Extras) == "table" then
		local standing = type(data.Extras.Reputation) == "table" and data.Extras.Reputation or {}
		local points = standing[Factions.Regional.KeyPrefix .. npc.region]
		facts.regional = if type(points) == "number" and points == points then points else 0
	end
	local done = type(data) == "table" and type(data.Quests) == "table" and data.Quests.Done or nil
	if type(done) == "table" then
		for questId, finished in done do
			local def = if finished then quests[questId] else nil
			if def then
				if def.giver == npc.id then
					facts.questsWithNpc += 1
				end
				if def.location == npc.district then
					facts.districtQuests += 1
				end
			end
		end
	end
	if target then
		if target.kind == "trail" then
			facts.targetDone = hasReceipt(TreasureHunt.trailReceipt(target.id))
		else
			-- the secret itself, or the trail built for it (same mystery)
			facts.targetDone = ExploreRules.discovered(if type(data) == "table" then data else nil, target.id)
				or (target.trail ~= nil and hasReceipt(TreasureHunt.trailReceipt(target.trail)))
		end
	end
	return facts
end

local REGIONAL = Factions.Regional.Thresholds -- 0 / 20 Familiar / 60 Trusted / 120

function NpcRapport.tier(facts: Facts): Tier
	local regional = facts.regional or 0
	if
		facts.questsWithNpc >= 1
		or facts.districtQuests >= NpcRapport.TrustDistrictQuests
		or regional >= REGIONAL[3]
	then
		return "trusted"
	elseif facts.districtQuests >= 1 or facts.targetDone or regional >= REGIONAL[2] then
		return "acquainted"
	end
	return "stranger"
end

-- Every line the NPC has for this player now (NpcDialogue.pick steps through).
function NpcRapport.lines(
	npc: { id: string, name: string, rumor: string? },
	facts: Facts,
	target: Target?,
	context: NpcDialogue.Context
): { string }
	local key = `NpcRoster.{npc.id}`
	local greeting = Text.get(`{key}.Greeting`)
	if facts.red then
		return { Text.get("NpcRoster.Crime"), greeting }
	end
	local tier = NpcRapport.tier(facts)
	local rumor: string? = nil
	if npc.rumor and target and not facts.targetDone then
		local text = Text.get(`NpcRoster.{npc.rumor}`)
		rumor = if target.kind == "trail" then Text.format("NpcRapport.TrailHint", { text = text }) else text
	end
	local personal = if tier ~= "stranger"
		then Text.format("NpcRapport.Personal", { name = npc.name, text = Text.get(`{key}.Personal`) })
		else nil
	local lines =
		NpcDialogue.lines({ greeting = greeting, work = personal, offDuty = personal, rumor = rumor }, context)
	local memory: { string } = {}
	if facts.targetDone then
		table.insert(memory, Text.get(`{key}.Success`))
	end
	if tier == "trusted" then
		table.insert(memory, Text.get(`{key}.Trust`))
	end
	local at = if context.quest then 2 else 1
	for i, line in memory do
		table.insert(lines, at + i - 1, line)
	end
	return lines
end

return table.freeze(NpcRapport)
