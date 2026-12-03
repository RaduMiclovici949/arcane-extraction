--!strict
-- 0.47 Chapter B01: pure rules for extraction route profiles
-- (Config/ExtractionRoutes). ExtractionService asks these before a channel
-- begins and while it runs; nothing here touches instances or saves.
-- The inherited checks (in a run, not downed, not already channeling, the
-- 8 s channel, damage / own cast / interrupt / distance cancels) stay in
-- ExtractionService and apply to every profile unchanged.

local RouteRules = {}

export type Verdict = string -- "ok" | "closed" | "noClue"
export type Facts = {
	open: boolean?, -- the channel part's "Open" attribute (nil = never windowed)
	clue: boolean, -- RouteRules.clueKnown for this player
}

-- Does this player hold the route clue `secretId`? A clue is an existing
-- discovery record (Atlas), a revealed secret puzzle, or the puzzle's first
-- stage solved (the in-run clue the player found at the site).
function RouteRules.clueKnown(progress: any, secretId: string?): boolean
	if secretId == nil or type(progress) ~= "table" then
		return false
	end
	local atlas = progress.Atlas
	if type(atlas) == "table" and atlas[secretId] then
		return true
	end
	local puzzles = progress.Puzzles
	local state = if type(puzzles) == "table" then puzzles[secretId] else nil
	if type(state) ~= "table" then
		return false
	end
	return state.revealed == true or (type(state.step) == "number" and state.step >= 2)
end

-- May a channel begin on a gate with this profile? (profile nil = no profile:
-- the inherited rules alone decide.)
function RouteRules.canBegin(profile: any?, facts: Facts): Verdict
	if facts.open == false then
		return "closed" -- inherited: a closed channel never begins
	end
	if not profile then
		return "ok"
	end
	local kind = profile.type
	if kind == "conditional" or kind == "secret_route" then
		-- only during the inherited live window: an un-windowed gate is closed
		if facts.open ~= true then
			return "closed"
		end
		if kind == "secret_route" and not facts.clue then
			return "noClue"
		end
	end
	return "ok"
end

-- Must a running channel stop? A window closing mid-channel cancels (as
-- before); the clue is checked only when the channel begins.
function RouteRules.shouldCancel(profile: any?, open: boolean?): boolean
	if open == false then
		return true
	end
	return profile ~= nil and (profile.type == "conditional" or profile.type == "secret_route") and open ~= true
end

-- The permanent gate to show this player, or nil when this gate is usable.
function RouteRules.fallbackFor(profile: any?, verdict: Verdict): string?
	if not profile or verdict == "ok" then
		return nil
	end
	return profile.fallback
end

-- What the gate's route sign says: "open", "closed", "recovery" or nil.
function RouteRules.signState(profile: any?, open: boolean?): string?
	if not profile then
		return nil
	end
	if profile.type == "emergency_recovery" then
		return "recovery"
	elseif profile.type == "conditional" or profile.type == "secret_route" then
		return if open == true then "open" else "closed"
	end
	return nil
end

-- Config validation: every problem as a line (empty = valid).
--   routes     : Config/ExtractionRoutes.List
--   gates      : every runtime gate id -> { permanent: boolean, windowed: boolean, region: string }
--   secrets    : catalog secret id -> region
function RouteRules.validate(routes: { any }, gates: { [string]: any }, secrets: { [string]: string }): { string }
	local problems: { string } = {}
	local perRegion: { [string]: { [string]: boolean } } = {}
	for _, route in routes do
		local gate = gates[route.gate]
		local fallback = gates[route.fallback]
		perRegion[route.region] = perRegion[route.region] or {}
		perRegion[route.region][route.type] = true
		if not gate then
			table.insert(problems, `{route.id}: gate {route.gate} is not a runtime gate`)
		elseif gate.region ~= route.region then
			table.insert(problems, `{route.id}: gate {route.gate} is not in {route.region}`)
		elseif (route.type == "conditional" or route.type == "secret_route") and not gate.windowed then
			table.insert(problems, `{route.id}: gate {route.gate} has no inherited live window`)
		elseif (route.type == "standard" or route.type == "emergency_recovery") and not gate.permanent then
			table.insert(problems, `{route.id}: gate {route.gate} must be permanent`)
		end
		if not fallback or not fallback.permanent or fallback.region ~= route.region then
			table.insert(problems, `{route.id}: fallback {route.fallback} is not a permanent gate of the region`)
		end
		if route.type == "secret_route" then
			if not route.clue or secrets[route.clue] ~= route.region then
				table.insert(problems, `{route.id}: clue {route.clue} is not a secret of {route.region}`)
			end
		elseif route.clue ~= nil then
			table.insert(problems, `{route.id}: only a secret route has a clue`)
		end
	end
	for region, kinds in perRegion do
		for _, kind in { "standard", "conditional", "secret_route", "emergency_recovery" } do
			if not kinds[kind] then
				table.insert(problems, `{region}: no {kind} route`)
			end
		end
	end
	return problems
end

return table.freeze(RouteRules)
