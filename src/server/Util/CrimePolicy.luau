--!strict
-- Central crime classifier (Update 0.3 WP1 stub -> WP5 action matrix).
-- Pure. Every player action that could be legal or criminal asks
--
--   CrimePolicy.classify(action, context) -> Verdict
--
-- Fails closed: unknown actions and systems not built yet (available =
-- false) are denied. Context fields are server facts only, never client
-- claims. Indirect impacts (reflection, telekinesis, environment) are
-- classified as the action of the player who caused them (actor).
-- Live use is gated by the CrimePolicy feature flag (StateService).
--
-- States: "Ghost" (protected, can't fight), "Red" (criminal this
-- expedition, irreversible), "Police" (Arcane Watch on duty). Crime status is
-- individual: a squad mate's crime doesn't make you Red; knowingly helping an
-- active criminal (healing / reviving a Red player) does.

export type Verdict = {
	allowed: boolean,
	crime: boolean, -- doing it makes the actor Red
	reason: string, -- why (for logs, tests and the UI)
}

export type Context = {
	actorState: string?, -- "Ghost" | "Red" | "Police"
	targetState: string?, -- for actions on another player
	sameSquad: boolean?, -- actor and target are in the same squad
	restricted: boolean?, -- the place/container/item belongs to someone
	targetDowned: boolean?, -- target is downed (arrest / finish / revive)
	actorCorrupt: boolean?, -- officer whose authority was revoked (A16)
	secondsSinceDamage: number?, -- for surrender
}

type Rule = {
	available: boolean,
	decide: (Context) -> (boolean, boolean, string), -- allowed, crime, reason
}

local SURRENDER_CALM_SECONDS = 5

local function always(crime: boolean, reason: string): (Context) -> (boolean, boolean, string)
	return function(_context)
		return true, crime, reason
	end
end

local Actions: { [string]: Rule } = {
	BreakIn = { available = true, decide = always(true, "breaking into a building is a crime") },
	SearchContainer = {
		available = true,
		decide = function(c)
			if c.actorState == "Police" then
				return false, false, "the Watch doesn't loot"
			end
			return true, c.restricted == true, if c.restricted then "restricted property" else "public container"
		end,
	},
	PickUpItem = {
		available = true,
		decide = function(c)
			if c.actorState == "Police" then
				return false, false, "the Watch doesn't loot"
			end
			return true, c.restricted == true, if c.restricted then "restricted item" else "public item"
		end,
	},
	SellToMerchant = { available = true, decide = always(true, "0.2 rule: selling loot in a map turns you Red") },
	AttackPlayer = {
		available = true,
		decide = function(c)
			local a, t = c.actorState, c.targetState
			if a == "Ghost" then
				return false, false, "ghosts can't fight"
			elseif t == "Ghost" then
				return false, false, "ghosts are protected"
			elseif c.sameSquad then
				return false, false, "no friendly fire in a squad"
			elseif a == "Police" and c.actorCorrupt then
				return false, false, "authority revoked"
			elseif a == "Police" and t ~= "Red" then
				return false, false, "the Watch only engages criminals"
			elseif a == "Red" and (t == "Red" or t == "Police") then
				return true, false, "fight between combatants"
			elseif a == "Police" and t == "Red" then
				return true, false, "the Watch engages a criminal"
			end
			return false, false, "not allowed"
		end,
	},
	HealPlayer = {
		available = true,
		decide = function(c)
			if c.targetState == "Red" and c.actorState ~= "Red" then
				if c.actorState == "Police" then
					return false, false, "the Watch doesn't aid criminals"
				end
				return true, true, "knowingly assisting a criminal"
			end
			return true, false, "help"
		end,
	},
	RevivePlayer = {
		available = true,
		decide = function(c)
			if not c.targetDowned then
				return false, false, "target isn't downed"
			end
			if c.targetState == "Red" and c.actorState ~= "Red" then
				if c.actorState == "Police" then
					return false, false, "the Watch arrests downed criminals"
				end
				return true, true, "knowingly assisting a criminal"
			end
			return true, false, "revive"
		end,
	},
	Arrest = {
		available = true,
		decide = function(c)
			if c.actorState ~= "Police" or c.actorCorrupt then
				return false, false, "only an officer with authority can arrest"
			elseif c.targetState ~= "Red" then
				return false, false, "only criminals can be arrested"
			elseif not c.targetDowned then
				return false, false, "the criminal must be downed or surrendered"
			end
			return true, false, "arrest"
		end,
	},
	Surrender = {
		available = true,
		decide = function(c)
			if c.actorState ~= "Red" then
				return false, false, "only criminals surrender"
			end
			if (c.secondsSinceDamage or 0) < SURRENDER_CALM_SECONDS then
				return false, false, "can't surrender mid-fight"
			end
			return true, false, "surrender"
		end,
	},
	ReportCrime = { available = true, decide = always(false, "report") },
	-- bribery tuning is subject to testing: not available yet
	Bribe = { available = false, decide = always(true, "bribery") },
}

local CrimePolicy = {}

CrimePolicy.Version = 2
CrimePolicy.Actions = Actions
CrimePolicy.SurrenderCalmSeconds = SURRENDER_CALM_SECONDS

function CrimePolicy.classify(action: string, context: Context?): Verdict
	local rule = Actions[action]
	if not rule then
		return { allowed = false, crime = false, reason = `unknown action {action}` }
	end
	if not rule.available then
		return { allowed = false, crime = false, reason = `{action} is not available yet` }
	end
	local allowed, crime, reason = rule.decide(context or {})
	return { allowed = allowed, crime = allowed and crime, reason = reason }
end

return CrimePolicy
