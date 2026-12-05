--!strict
-- 0.48 WP03 discovery rules (Bible §12, contract C-DISC; PX02-01..08,
-- PX02-39..46, PX01-25 / 26). Pure: DiscoveryService decides with it,
-- DiscoveryController and KnowledgeView draw with it, Lune tests pin it.
--
-- States (Experience.Discovery[featureId]): absent = unseen, 1 encountered,
-- 2 explained, 3 dismissed, 4 used. Events move a state forward only:
--   encounter : unseen -> encountered
--   explain   : unseen / encountered -> explained (a hint was actually shown)
--   dismiss   : unseen / encountered / explained -> dismissed ("Don't show again")
--   use       : anything -> used ("discover by doing": no tutorial needed)
-- `reset` (the player's own request) clears every state: hints come back.
-- Nothing here grants, unlocks or gates anything (PX02-02): a state only
-- decides whether a hint is offered.

local Discovery = require(script.Parent.Parent.Config.Discovery)

export type State = number -- 0 unseen (absent), 1..4
export type Mode = "Full" | "Brief" | "Off"
export type Event = "encounter" | "explain" | "dismiss" | "use"
export type Presentation = "card" | "toast"

local DiscoveryRules = {}

DiscoveryRules.UNSEEN = 0
DiscoveryRules.ENCOUNTERED = 1
DiscoveryRules.EXPLAINED = 2
DiscoveryRules.DISMISSED = 3
DiscoveryRules.USED = 4

local NAMES: { [number]: string } =
	{ [0] = "Unseen", [1] = "Encountered", [2] = "Explained", [3] = "Dismissed", [4] = "Used" }

function DiscoveryRules.name(state: number): string
	return NAMES[state] or "Unseen"
end

function DiscoveryRules.state(states: { [string]: any }?, featureId: string): State
	local value = if type(states) == "table" then states[featureId] else nil
	return if type(value) == "number" and value >= 1 and value <= 4 and value % 1 == 0 then value else 0
end

-- The next state after `event` (never goes back).
function DiscoveryRules.advance(current: State, event: Event): State
	if event == "use" then
		return 4
	elseif event == "dismiss" then
		return if current < 3 then 3 else current
	elseif event == "explain" then
		return if current < 2 then 2 else current
	elseif event == "encounter" then
		return if current < 1 then 1 else current
	end
	return current
end

-- Applies `event` to the saved map. True when the state changed.
function DiscoveryRules.apply(states: { [string]: number }, featureId: string, event: Event): boolean
	if not Discovery.ById[featureId] then
		return false
	end
	local before = DiscoveryRules.state(states, featureId)
	local after = DiscoveryRules.advance(before, event)
	if after == before then
		return false
	end
	states[featureId] = after
	return true
end

-- Is the feature live under the current flags? Gated / removed features never
-- hint and never list (Bible §12 "Removed/deferred features: never").
function DiscoveryRules.live(featureId: string, isOn: (string) -> boolean): boolean
	local feature = Discovery.ById[featureId]
	if not feature then
		return false
	end
	local flags = feature.flag
	if not flags then
		return true
	end
	for _, flag in flags do
		if isOn(flag) then
			return true
		end
	end
	return false
end

-- How a first-use hint is presented, or nil for none (Bible §12):
--   * safety-critical features explain before commitment in EVERY mode,
--     including Off, until explained (PX02-42);
--   * explained / dismissed / used features never hint again (PX02-45);
--   * Off = experienced player: no ordinary hints at all (PX02-05);
--   * Brief = one short toast, Full = the inline card with the advanced layer.
function DiscoveryRules.presentation(featureId: string, state: State, mode: string): Presentation?
	local feature = Discovery.ById[featureId]
	if not feature or state >= 2 then
		return nil
	end
	if feature.safety then
		return "card"
	end
	if mode == "Off" then
		return nil
	end
	-- PX01-26: an advanced system is never pushed as a card; a quiet line in
	-- Full, nothing in Brief (the Knowledge view still lists it once met)
	if feature.advanced then
		return if mode == "Full" then "toast" else nil
	end
	return if mode == "Brief" then "toast" else "card"
end

-- PX02-06: optional help after repeated struggle, offered once per session,
-- never to a player who dismissed the topic or chose Off.
function DiscoveryRules.offerHelp(featureId: string, state: State, mode: string, failures: number): boolean
	return Discovery.ById[featureId] ~= nil and mode ~= "Off" and state ~= 3 and failures >= Discovery.StruggleAfter
end

-- PX01-26: advanced topics are listed in the knowledge view once they have
-- been met (or on demand under "More topics"); ordinary topics always.
function DiscoveryRules.listed(featureId: string, state: State, showAll: boolean): boolean
	local feature = Discovery.ById[featureId]
	if not feature then
		return false
	end
	return showAll or not feature.advanced or state >= 1
end

function DiscoveryRules.validMode(mode: any): boolean
	return type(mode) == "string" and table.find(Discovery.Modes, mode) ~= nil
end

-- A saved record after load: unknown ids and bad values are dropped, the mode
-- falls back to Full (new features simply start unseen: PX02-46).
function DiscoveryRules.sanitize(states: any, mode: any): ({ [string]: number }, Mode)
	local clean: { [string]: number } = {}
	local kept = 0
	if type(states) == "table" then
		for _, feature in Discovery.List do
			local value = DiscoveryRules.state(states, feature.id)
			if value > 0 and kept < Discovery.MaxStates then
				clean[feature.id] = value
				kept += 1
			end
		end
	end
	return clean, (if DiscoveryRules.validMode(mode) then mode else "Full") :: Mode
end

export type Request = { action: string, arg: string? }

-- RequestDiscovery(action, arg) validation (types and ranges first).
--   Seen(featureId)    a hint was shown -> explained
--   Dismiss(featureId) "Don't show again" -> dismissed
--   Mode(mode)         Full | Brief | Off (applies at once)
--   Reset()            every hint comes back (states cleared)
--   View()             re-send the snapshot
function DiscoveryRules.request(action: any, arg: any): Request?
	if type(action) ~= "string" then
		return nil
	end
	if action == "Seen" or action == "Dismiss" then
		if type(arg) ~= "string" or #arg > 64 or not Discovery.ById[arg] then
			return nil
		end
		return { action = action :: string, arg = arg :: string } :: Request
	elseif action == "Mode" then
		if not DiscoveryRules.validMode(arg) then
			return nil
		end
		return { action = action :: string, arg = arg :: string } :: Request
	elseif action == "Reset" or action == "View" then
		if arg ~= nil then
			return nil
		end
		return { action = action :: string } :: Request
	end
	return nil
end

-- Case-insensitive search over the knowledge view's rows (title + texts).
function DiscoveryRules.matches(query: string, texts: { string }): boolean
	local needle = string.lower((string.gsub(query, "^%s*(.-)%s*$", "%1")))
	if needle == "" then
		return true
	end
	for _, text in texts do
		if string.find(string.lower(text), needle, 1, true) then
			return true
		end
	end
	return false
end

return table.freeze(DiscoveryRules)
