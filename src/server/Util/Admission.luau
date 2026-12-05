--!strict
-- Expedition admission rules (Update 0.3 WP3). Pure, unit-tested.
-- QueueService asks this for every member (solo or squad) when the
-- Admission flag is on. All inputs are server facts.
--
--   check(member, target) -> nil (admitted) | reason
--   squadPower(members)  -> highest member power (matchmaking uses it)
--
-- Rules: the map must be bound to an open region (Config/Regions +
-- crosswalk + flag); wizard level >= region minLevel; every equipped item's
-- tier <= region tier (A03: owning higher-tier gear is fine, deploying it
-- isn't); no reentry to the same map within the cooldown (A14).

local Expedition = require(game:GetService("ReplicatedStorage").Shared.Config.Expedition)

export type Member = {
	name: string,
	level: number,
	equippedTiers: { number },
	lastMapId: string?,
	lastSettledAt: number?,
	power: number,
}

export type Target = {
	mapId: string,
	region: { id: string, displayName: string, tier: number, minLevel: number }?,
	regionOpen: boolean,
	now: number,
}

local Admission = {}

-- The refusal and its kind (0.48 WP02: the Adventure Guide shows the actual
-- reason): nil = admitted; else (text, "Closed" | "Level" | "Gear" | "Cooldown").
function Admission.verdict(member: Member, target: Target): (string?, string?)
	local region = target.region
	if not region or not target.regionOpen then
		return "That region isn't open yet.", "Closed"
	end
	if member.level < region.minLevel then
		return `{region.displayName} needs wizard level {region.minLevel}. {member.name} is level {member.level}.`,
			"Level"
	end
	for _, tier in member.equippedTiers do
		if tier > region.tier then
			return `{member.name} has tier {tier} gear equipped; {region.displayName} allows tier {region.tier} and below.`,
				"Gear"
		end
	end
	if member.lastMapId == target.mapId and member.lastSettledAt then
		local wait = Expedition.ReentryCooldownSeconds - (target.now - member.lastSettledAt)
		if wait > 0 then
			return `{member.name} can re-enter {region.displayName} in {math.ceil(wait)}s.`, "Cooldown"
		end
	end
	return nil, nil
end

function Admission.check(member: Member, target: Target): string?
	local text = Admission.verdict(member, target)
	return text
end

function Admission.squadPower(members: { Member }): number
	local best = 0
	for _, member in members do
		best = math.max(best, member.power)
	end
	return best
end

-- A13: still beginner-protected after `completed` meaningful runs?
function Admission.isBeginner(completed: number): boolean
	return completed < Expedition.BeginnerRuns
end

-- Did this run count as meaningful (A13)? Instant empty returns don't.
function Admission.isMeaningful(outcome: string, durationSeconds: number, itemCount: number): boolean
	if durationSeconds >= Expedition.MeaningfulSeconds then
		return true
	end
	return outcome == "Died" or outcome == "Arrested" or (outcome == "Extracted" and itemCount > 0)
end

return Admission
