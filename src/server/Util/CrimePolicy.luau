--!strict
-- Central crime classifier, interface stub (Update 0.3 WP1; WP5 fills it in).
-- Pure. Every player action that could be legal or criminal will ask
--
--   CrimePolicy.classify(action, context) -> Verdict
--
-- WP1 rules: the action table describes today's (0.25) behavior as data and
-- fails closed: an unknown action, or one whose system isn't built yet
-- (available = false), is denied. Nothing calls this for real decisions
-- until the CrimePolicy feature flag is on (WP5); StateService decides until
-- then. Context fields are server facts only, never client claims.

export type Verdict = {
	allowed: boolean,
	crime: boolean, -- doing it makes the actor Red
	reason: string, -- why (for logs, tests and the UI)
}

export type Context = {
	actorState: string?, -- "Ghost" | "Red" | "Police"
	targetState: string?, -- for actions on another player
	restricted: boolean?, -- the place/container belongs to someone (house, shop, vault)
}

type Rule = {
	available: boolean, -- false = system not built yet: always denied
	crime: boolean | (Context) -> boolean,
	note: string,
}

local Actions: { [string]: Rule } = {
	-- 0.25 behavior
	BreakIn = { available = true, crime = true, note = "breaking into a building turns you Red" },
	SearchContainer = {
		available = true,
		crime = function(context)
			return context.restricted == true
		end,
		note = "searching restricted property is a crime; public containers aren't",
	},
	SellToMerchant = { available = true, crime = true, note = "0.2 rule: selling loot in a map turns you Red" },
	AttackPlayer = {
		available = true,
		crime = function(context)
			-- attacking a Red player or acting as police isn't a new crime
			return context.actorState ~= "Police" and context.targetState ~= "Red"
		end,
		note = "attacking a non-Red player is a crime",
	},
	-- WP5 systems: denied until built
	Surrender = { available = false, crime = false, note = "WP5" },
	Arrest = { available = false, crime = false, note = "WP5" },
	Bribe = { available = false, crime = true, note = "WP5" },
	ReportCrime = { available = false, crime = false, note = "WP5" },
	ReviveCriminal = { available = false, crime = true, note = "WP5: knowingly assisting" },
}

local CrimePolicy = {}

CrimePolicy.Version = 1
CrimePolicy.Actions = Actions

function CrimePolicy.classify(action: string, context: Context?): Verdict
	local rule = Actions[action]
	if not rule then
		return { allowed = false, crime = false, reason = `unknown action {action}` }
	end
	if not rule.available then
		return { allowed = false, crime = false, reason = `{action} is not available yet ({rule.note})` }
	end
	local crime = rule.crime
	local isCrime = if type(crime) == "function" then crime(context or {}) else crime
	return { allowed = true, crime = isCrime, reason = rule.note }
end

return CrimePolicy
