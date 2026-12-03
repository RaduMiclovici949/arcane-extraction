--!strict
-- Boss encounter rules (0.3 completion, F02 / bosses.json personalSettlement).
-- Pure, unit-tested.
--   * Three beats: phase 1 above 2/3 health, 2 above 1/3, then 3.
--   * One ENCOUNTER INSTANCE id for the whole spawn; each wipe starts a new
--     ATTEMPT (its contribution is cleared), the instance id stays, so a
--     claim is at most once per character per instance (receipt key
--     "boss:<instanceId>"), whichever attempt succeeds.
--   * Only contributors to the SUCCESSFUL attempt are eligible; idle
--     presence never counts (Util/Contribution).

local Contribution = require(script.Parent.Contribution)

local EncounterRules = {}

-- Respawn time of one permanent boss (Config/Encounters; per boss, else the
-- default).
function EncounterRules.respawnSeconds(config: any, bossId: string): number
	return config.RespawnSecondsByBoss[bossId] or config.PermanentRespawnSeconds
end

-- May a permanent (non-quest, non-event) boss spawn again? `defeatedAt` = the
-- last successful kill on this server (nil = never). Pure.
function EncounterRules.respawnReady(defeatedAt: number?, now: number, respawnSeconds: number): boolean
	return defeatedAt == nil or now - defeatedAt >= respawnSeconds
end

function EncounterRules.phase(healthFraction: number): number
	local f = if healthFraction == healthFraction then healthFraction else 1
	if f > 2 / 3 then
		return 1
	elseif f > 1 / 3 then
		return 2
	end
	return 3
end

export type Instance = {
	id: string,
	attempt: number,
	ledger: Contribution.Ledger,
	done: boolean,
}

-- 0.46 (M10.7): difficulty scales with PARTICIPATING players (credited in
-- the active attempt, never presence): 1 -> x1, 2 -> x1.5 HP / x1.25
-- damage, 3+ -> x2 HP / x1.5 damage (the approved limits).
function EncounterRules.scale(participants: number): (number, number)
	if participants ~= participants or participants <= 1 then
		return 1, 1
	elseif participants == 2 then
		return 1.5, 1.25
	end
	return 2, 1.5
end

function EncounterRules.participants(instance: Instance): number
	local n = 0
	for _, count in instance.ledger.actions do
		if count > 0 then
			n += 1
		end
	end
	return n
end

function EncounterRules.new(instanceId: string): Instance
	return { id = instanceId, attempt = 1, ledger = Contribution.new(`{instanceId}#1`), done = false }
end

-- A full wipe: this attempt's credit is cleared, the instance continues.
function EncounterRules.wipe(instance: Instance)
	if instance.done then
		return
	end
	Contribution.close(instance.ledger, false)
	instance.attempt += 1
	instance.ledger = Contribution.new(`{instance.id}#{instance.attempt}`)
end

-- Terminal success: returns the eligible user ids (once).
function EncounterRules.succeed(instance: Instance): { number }
	if instance.done then
		return {}
	end
	instance.done = true
	Contribution.close(instance.ledger, true)
	return Contribution.eligible(instance.ledger, true)
end

function EncounterRules.receiptKey(instance: Instance): string
	return `boss:{instance.id}`
end

return EncounterRules
