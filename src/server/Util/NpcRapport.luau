--!strict
-- 0.47 D01 relationships, memory and rumors for the roster NPCs (pure,
-- unit-tested; NpcService talks). Verified state only: everything is read
-- from facts the profile already saves, nothing new is stored and nothing is
-- tracked privately per NPC.
--   facts read: Quests.Done (quests this NPC gave, quests of its district),
--               Receipts trail:<id> (a treasure trail completed),
--               Progress.Atlas[<secret>] (a secret discovered),
--               the RunState attribute (Red = wanted right now).
--   tiers [DEFAULT] (0.47 autonomous design):
--               trusted    = finished a quest this NPC gave, or TrustDistrictQuests
--                            quests of its district
--               acquainted = finished a quest of its district, or solved the
--                            mystery its rumor points to
--               stranger   = otherwise
--   lines:      Red -> only the public-desk line and the greeting.
--               Otherwise (NpcDialogue precedence: active quest first) the
--               solved-mystery line (only after the trail / secret is really
--               done: no spoiler before discovery), the trust line (trusted),
--               the personal line (acquainted+), the rumor (until its target is
--               done: no clue after the source is spent) and the greeting.
--   rumors:     a rumor's bible target resolves to a live runtime secret
--               (Config/Secrets, catalog secrets) or the treasure trail built
--               for that secret (server Config/TreasureTrails bibleSecret).
--               Unresolved targets are seams: the NPC does not tell them.

local Shared = game:GetService("ReplicatedStorage").Shared
local Text = require(Shared.Util.Text)
local NpcDialogue = require(script.Parent.NpcDialogue)
local TreasureHunt = require(script.Parent.TreasureHunt)

local NpcRapport = {}

NpcRapport.TrustDistrictQuests = 3 -- [DEFAULT] (0.47 autonomous design)

export type Tier = "stranger" | "acquainted" | "trusted"
export type Target = { kind: "secret" | "trail", id: string }
export type Sources = { secrets: { [string]: boolean }, trails: { any } } -- trails: { id, bibleSecret }
export type Facts = {
	red: boolean,
	questsWithNpc: number,
	districtQuests: number,
	targetDone: boolean, -- the rumor's target (trail / secret) is completed
}
export type QuestIndex = { [string]: { giver: string?, location: string? } }

-- giver / district of every quest the profile can have finished: the 0.4.2
-- catalog quests and the legacy Config/Quests (read only).
function NpcRapport.questIndex(catalog: { [string]: any }, legacy: { [string]: any }): QuestIndex
	local out: QuestIndex = {}
	for id, def in legacy do
		out[id] = { giver = def.giver }
	end
	for id, def in catalog do
		out[id] = { giver = def.giver, location = def.location }
	end
	return out
end

-- Where a rumor's bible target lives in the runtime, if anywhere.
function NpcRapport.resolve(target: string, sources: Sources): Target?
	if sources.secrets[target] then
		return { kind = "secret", id = target }
	end
	for _, trail in sources.trails do
		if trail.bibleSecret == target then
			return { kind = "trail", id = trail.id }
		end
	end
	return nil
end

-- Read-only facts for one NPC from a loaded profile. `hasReceipt` checks a
-- receipt key (ReceiptService:Has).
function NpcRapport.facts(
	npc: { id: string, district: string },
	data: any,
	quests: QuestIndex,
	target: Target?,
	hasReceipt: (string) -> boolean,
	red: boolean
): Facts
	local facts: Facts = { red = red, questsWithNpc = 0, districtQuests = 0, targetDone = false }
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
			local atlas = type(data) == "table" and type(data.Progress) == "table" and data.Progress.Atlas or nil
			facts.targetDone = type(atlas) == "table" and atlas[target.id] ~= nil
		end
	end
	return facts
end

function NpcRapport.tier(facts: Facts): Tier
	if facts.questsWithNpc >= 1 or facts.districtQuests >= NpcRapport.TrustDistrictQuests then
		return "trusted"
	elseif facts.districtQuests >= 1 or facts.targetDone then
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
