--!strict
-- 0.47 D03 exploration rules (pure, tests/Explore047). ExplorationService
-- holds the per-player progress in memory; these decide what an input does.
--
-- Secret steps are ordered: the next step advances; a step already done
-- changes nothing; any later step resets the trail to the start (a safe
-- reset: nothing is consumed or lost, no receipt is written).
-- Rites are ordered fixture spells at one site: Read Rune, Detect Resonance,
-- Ground Conduit. The wrong spell or order resets the rite.

local ExploreRules = {}

export type Outcome = "advance" | "known" | "reset"

ExploreRules.StepCount = 3
ExploreRules.RiteKinds = table.freeze({ "RuneRead", "Detect", "Ground" })

-- `done` = steps already done (0-3); `step` = the step the player used.
function ExploreRules.step(done: number, step: number): (Outcome, number)
	if step == done + 1 then
		return "advance", step
	elseif step <= done then
		return "known", done
	end
	return "reset", 0
end

-- `done` = rite fixtures already used in order; `index` = the fixture's place
-- in the rite; `kind` = the fixture spell that landed on it.
function ExploreRules.rite(done: number, index: number, kind: string): (Outcome, number)
	if ExploreRules.RiteKinds[index] ~= kind then
		return "reset", 0
	end
	if index == done + 1 then
		return "advance", index
	elseif index <= done then
		return "known", done
	end
	return "reset", 0
end

-- Once per account across Ascension (FD46-03): the receipt (pruned after
-- its retention window) plus the durable claim key in Quests.ItemClaims.
function ExploreRules.receiptKey(secretId: string): string
	return "discovery:" .. secretId
end

function ExploreRules.claimKey(secretId: string): string
	return "CLAIM." .. secretId
end

-- Has this save already been rewarded for the secret?
function ExploreRules.solved(data: any, secretId: string): boolean
	local claims = data and data.Quests and data.Quests.ItemClaims
	local receipts = data and data.Receipts
	return (type(claims) == "table" and claims[ExploreRules.claimKey(secretId)] == true)
		or (type(receipts) == "table" and receipts[ExploreRules.receiptKey(secretId)] ~= nil)
end

-- 0.47 D seams: THE discovery predicate. Quest finale gates (QuestRules047
-- via QuestService) and NPC rumors (Util/NpcRapport) read only this, so the
-- secret record has one owner and one reading. An exploration secret
-- (GDE.Secret.*) counts once its reward was claimed (receipt or durable
-- claim, above); an older catalog / legacy secret counts once it is in
-- Progress.Atlas (AchievementService), as before.
function ExploreRules.discovered(data: any, secretId: string): boolean
	if ExploreRules.solved(data, secretId) then
		return true
	end
	if string.match(secretId, "^GDE%.Secret%.") then
		return false
	end
	local atlas = data and data.Progress and data.Progress.Atlas
	return type(atlas) == "table" and atlas[secretId] ~= nil
end

-- "Rite:<riteId>:<index>" -> riteId, index (fixture part names, Util/ExploreWorld)
function ExploreRules.parseRite(name: string): (string?, number?)
	local id, index = string.match(name, "^Rite:(.+):(%d)$")
	return id, if index then tonumber(index) else nil
end

return table.freeze(ExploreRules)
