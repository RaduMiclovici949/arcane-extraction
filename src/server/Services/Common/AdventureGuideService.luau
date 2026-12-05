--!strict
-- 0.48 WP02 Adventure Guide (Bible §11 / §20 / §30; docs/audits/0.48/GUIDE.md).
-- Owner of the save's `Experience.Guide` (v34, C-OWN):
--   Pins = { goalKey } (first = highlighted), Primary = the stable current
--   recommendation, Interests, Session, Dismissed[key] = os.time, Mode.
-- Flag Guide048: off = inert (no listener does anything, the remote is
-- refused, the saved record is never touched).
--
-- Deterministic: Config/Activities rows + Shared/Util/GuideRules on facts read
-- from the real owners (Util/GuideSources) and personal ambitions through
-- Shared/Util/GuideGoals. Grants nothing, authorizes nothing: following a
-- card goes through the owner's own remote, which still decides.
--
-- Re-evaluated only on real state transitions: profile load, owner hooks
-- (run start / end, school chosen, inventory, quests, contracts, Grimoire,
-- identity, onboarding skip), the TutorialStep / squad / level attributes, a
-- request, :Invalidate from another service, and one timer to the next KNOWN
-- boundary (a craft / study / research / garden finishing, a reentry
-- cooldown). Evaluations are coalesced per player (task.defer). No polling.
--
-- Remote RequestGuide(action, arg) -> GuideSnapshot / GuideCatalog:
--   View | Refresh                    re-send / ask for something else
--   Pin | Unpin | Highlight (goalKey) personal ambitions ("Spell:Fireball" ...)
--   Dismiss | Track (activityKey)     "Not now" / follow this one
--   Prefs ({ interests?, session?, mode? })   reversible, no penalty
--   Catalog (kind)                    aspirational previews of one kind
-- Validation: types -> ranges (GuideRules.request) -> RateLimit -> flag ->
-- loaded -> rules; a stale Track is re-checked and answered with the actual
-- reason. GuideSnapshot is a read model: text, destinations of known public
-- places, never hidden stats or protected metadata.
--
-- Other lanes: :RegisterSource(name, { facts = fn(player, data) -> facts?,
-- rows = { Activity }? }) adds facts / rows without editing this file, and
-- :Invalidate(player, reason) asks for a re-evaluation after their own fact.
-- 0.48 WP12: :OnGuideEvent(fn(player, event, info)) for the analytics lane:
-- "Shown" (a new primary card was sent), "Accepted" (Track / Pin committed),
-- "Dismissed", "Refused" (a stale Track); info = { key, category? }.
-- Fire-and-forget (task.spawn); nothing here reads a subscriber.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Activities = require(Shared.Config.Activities)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local GuideGoals = require(Shared.Util.GuideGoals)
local GuideRules = require(Shared.Util.GuideRules)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local GuideSources = require(Util.GuideSources)
local RateLimit = require(Util.RateLimit)

local AdventureGuideService = {}

export type Source = {
	facts: ((Player, any) -> { [string]: any }?)?,
	rows: { Activities.Activity }?,
}

local owners: { [string]: any } = {}
local DataService: any

local RequestGuide = Net.get("RequestGuide")
local Snapshot = Net.get("GuideSnapshot")
local Catalog = Net.get("GuideCatalog")
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.4)

local CATALOG_LIMIT = 200 -- [DEFAULT] (0.48 autonomous design) previews per kind
local MAX_TIMER = 6 * 3600 -- [DEFAULT] longest single wait to a known boundary

local sourceNames: { string } = {}
local sources: { [string]: Source } = {}
local extraRows: { Activities.Activity } = {}
local MIN_GAP = 1 -- [DEFAULT] seconds between two hook-driven evaluations of one player
local pending: { [Player]: boolean } = {}
local lastSent: { [Player]: number } = {}
local timers: { [Player]: thread } = {}
local tracked: { [Player]: boolean } = {}
local seenGoals: { [Player]: { [string]: number } } = {}
local goalDoneAt: { [Player]: number } = {}
local revs: { [Player]: number } = {}
local shownPrimary: { [Player]: string } = {}
local guideCallbacks: { (Player, string, { [string]: any }) -> () } = {}

local function guideEvent(player: Player, event: string, info: { [string]: any })
	for _, callback in guideCallbacks do
		task.spawn(callback, player, event, info)
	end
end

local function enabled(): boolean
	return FeatureFlags.isEnabled("Guide048")
end

local function flagOn(flag: string): boolean
	return FeatureFlags.isEnabled(flag)
end

local function rows(): { Activities.Activity }
	if #extraRows == 0 then
		return Activities.List
	end
	local all = table.clone(Activities.List)
	for _, row in extraRows do
		table.insert(all, row)
	end
	return all
end

local function rowOf(key: string): Activities.Activity?
	for _, row in rows() do
		if row.key == key then
			return row
		end
	end
	return nil
end

local function knownKey(key: string): boolean
	return rowOf(key) ~= nil
end

-- The saved record, sanitized in place (lazily created if a save lacks it).
local function guideOf(data: any): GuideRules.Guide
	if type(data.Experience) ~= "table" then
		data.Experience = {}
	end
	local record = data.Experience.Guide
	if type(record) ~= "table" then
		record = {}
		data.Experience.Guide = record
	end
	return record :: GuideRules.Guide
end

local function sanitize(data: any)
	local record = guideOf(data)
	local clean = GuideRules.sanitize(record, os.time(), knownKey)
	for key in table.clone(record) do
		if clean[key] == nil then
			record[key] = nil
		end
	end
	for key, value in clean :: any do
		record[key] = value
	end
end

local function facts(player: Player, data: any): { [string]: any }
	local f = GuideSources.collect(player, data, owners)
	for _, name in sourceNames do
		local source = sources[name]
		if source.facts then
			local ok, extra = pcall(source.facts, player, data)
			if ok and type(extra) == "table" then
				for key, value in extra do
					f[key] = value
				end
			elseif not ok then
				warn(`[AdventureGuideService] source {name} failed: {extra}`)
			end
		end
	end
	return f
end

---------------------------------------------------------------------------
-- Read model (resolved text; known public destinations only)
---------------------------------------------------------------------------

local function argsOf(row: Activities.Activity, f: { [string]: any }): { [string]: any }
	local args: { [string]: any } = {}
	local names: { [string]: string } = row.args or {}
	for name, factName in names do
		local value = f[factName]
		args[name] = if value ~= nil then value else ""
	end
	return args
end

-- 0.48 guidance: a Menu stop -> { destination, section } (Config/MenuGroups048).
local function navOf(stop: Activities.Stop): any
	return if stop.kind == "Menu" then (Activities.MenuNav :: any)[stop.id] else nil
end

local function card(row: Activities.Activity, pick: GuideRules.Pick?, f: { [string]: any }, place: string): any
	local stop = GuideRules.stop(row, place)
	local requires: { string } = {}
	for _, key in row.requires do
		table.insert(requires, Text.get(key))
	end
	local progress = if row.progress then f[row.progress] else nil
	return {
		key = row.key,
		category = row.category,
		title = Text.format(`Guide.Act.{row.key}.Title`, argsOf(row, f)),
		action = Text.get(`Guide.Action.{row.action}`),
		destination = {
			kind = stop.kind,
			id = stop.id,
			place = stop.place,
			here = stop.place == place or stop.place == "Any",
			label = Text.get(`Guide.Dest.{stop.kind}.{stop.id}`),
			placeLabel = Text.get(`Guide.Place.{stop.place}`),
		},
		nav = navOf(stop), -- 0.48 guidance: the book page a Menu destination opens (Util/Nav)
		duration = Text.get(`Guide.Duration.{row.duration or "Unknown"}`),
		risk = Text.get(`Guide.Risk.{row.risk}`),
		reward = Text.get(`Guide.Reward.{row.reward or "None"}`),
		why = if pick then Text.get(`Guide.Reason.{pick.reason}`) else nil,
		requires = requires,
		progress = if type(progress) == "number" then progress else nil,
		together = row.squad == "Either" and (tonumber(f.squadSize) or 1) >= 2,
	}
end

local function stepText(step: GuideGoals.Step): string
	return if step.args then Text.format(step.text, step.args) else Text.get(step.text)
end

local function textOf(step: GuideGoals.Step?): string?
	return if step then stepText(step) else nil
end

-- 0.48 guidance (founder: percentages alone are not guidance): every pinned
-- ambition says how it works, where it stands in numbers, the next step,
-- where to go (a known public stop; "Show me the way" when it is a station
-- here), the book page that shows it, what it gives, and for a collection the
-- next entries that may be shown (GuideGoals spoiler rules).
local function ambitionView(goal: GuideGoals.Goal, index: number, place: string): any
	local steps = {}
	local open: GuideGoals.Step? = nil
	for _, step in goal.steps do
		table.insert(steps, { text = stepText(step), done = step.done })
		if not step.done and not open then
			open = step
		end
	end
	local nextRow = if goal.next then rowOf(goal.next) else nil
	local name = goal.name
	if goal.kind == "Activity" and nextRow then
		name = Text.format(`Guide.Act.{nextRow.key}.Title`, {})
	end
	local where, station, nav = nil, nil, goal.nav
	local stops = (open and open.at) or (nextRow and nextRow.at)
	if goal.state == "active" and stops and #stops > 0 then
		local stop = GuideRules.stopIn(stops, place)
		local here = stop.place == place or stop.place == "Any"
		where = Text.get(`Guide.Dest.{stop.kind}.{stop.id}`)
		if not here then
			where = `{Text.get(`Guide.Place.{stop.place}`)}: {where}`
		end
		station = if stop.kind == "Station" and here then stop.id else nil
		nav = nav or navOf(stop)
	end
	local targets: { string } = {}
	local goalTargets: { GuideGoals.Step } = goal.targets or {}
	for _, target in goalTargets do
		table.insert(targets, stepText(target))
	end
	return {
		key = goal.key,
		kind = goal.kind,
		kindLabel = Text.get(`Guide.Kind.{goal.kind}`),
		name = name,
		tier = goal.tier,
		state = goal.state,
		stateLabel = Text.get(`Guide.Goal.{goal.state}`),
		why = if goal.reason then Text.get(`Guide.Why.{goal.reason}`) else nil,
		highlighted = index == 1,
		steps = steps,
		next = if nextRow then Text.format(`Guide.Act.{nextRow.key}.Title`, {}) else nil,
		how = textOf(goal.how),
		counts = textOf(goal.counts),
		progress = goal.progress,
		nextStep = if goal.state == "active" and open then stepText(open) else nil,
		where = where,
		station = station, -- a known public station in this place (Show me the way)
		nav = nav, -- { destination, section } for Util/Nav
		reward = textOf(goal.reward),
		targets = targets,
	}
end

-- Recognition after the owners' facts (PX02-24): a step or a whole ambition.
-- The first look at a pin only records where it stands (no toast on load).
local function celebrate(player: Player, goals: { GuideGoals.Goal })
	local seen = seenGoals[player]
	local first = seen == nil
	if not seen then
		seen = {}
		seenGoals[player] = seen
	end
	for _, goal in goals do
		local done = 0
		for _, step in goal.steps do
			if step.done then
				done += 1
			end
		end
		local mark = if goal.state == "done" then -1 else done
		local before = seen[goal.key]
		if not first and before ~= nil and before ~= -1 then
			if goal.state == "done" then
				goalDoneAt[player] = os.time()
				Notify:FireClient(
					player,
					Text.format("Guide.Celebrate.Goal", { name = goal.name }),
					"good",
					{ priority = "reward", key = `guide:goal:{goal.key}` }
				)
			elseif goal.state == "active" and done > before then
				Notify:FireClient(
					player,
					Text.format("Guide.Celebrate.Step", { name = goal.name }),
					"good",
					{ priority = "reward", key = `guide:step:{goal.key}` }
				)
			end
		end
		seen[goal.key] = mark
	end
end

---------------------------------------------------------------------------
-- Evaluation
---------------------------------------------------------------------------

local function schedule(player: Player, wait: any)
	local old = timers[player]
	if old then
		task.cancel(old)
		timers[player] = nil
	end
	if type(wait) ~= "number" or wait ~= wait or wait <= 0 then
		return
	end
	timers[player] = task.delay(math.min(wait + 1, MAX_TIMER), function()
		timers[player] = nil
		AdventureGuideService:Invalidate(player, "Timer")
	end)
end

-- Builds the decision and the read model; persists only the stable primary.
local function evaluate(player: Player, refresh: boolean?): any?
	local data = DataService:GetData(player)
	if not data then
		return nil
	end
	local guide = guideOf(data)
	local f = facts(player, data)
	local members: { { [string]: any } } = {}
	local squad = owners.SquadService and owners.SquadService:GetMembers(player)
	for _, member in squad or {} do
		local memberData = if member ~= player then DataService:GetData(member) else nil
		if memberData then
			table.insert(members, facts(member, memberData))
		end
	end
	local view = GuideSources.view(player, data, owners, f)
	local all = rows()
	local goals: { GuideGoals.Goal } = {}
	local goalNext: { [string]: boolean } = {}
	for _, key in guide.Pins do
		local goal = GuideGoals.resolve(key, view, all)
		table.insert(goals, goal)
		if goal.state == "active" and goal.next then
			goalNext[goal.next] = true
		end
	end
	celebrate(player, goals)
	local doneAt = goalDoneAt[player]
	f.goalDone = doneAt ~= nil and os.time() - doneAt < Activities.StopPointSeconds
	local highlighted = goals[1]
	local place = PlaceInfo.kind()
	local ctx: GuideRules.Ctx = {
		facts = f,
		members = members,
		flagOn = flagOn,
		place = place,
		now = os.time(),
		guide = guide,
		tracked = tracked[player],
		refresh = refresh,
		pinNext = if highlighted and highlighted.state == "active" then highlighted.next else nil,
		goalNext = goalNext,
	}
	local decision = GuideRules.decide(all, ctx)
	if not decision.status then
		local key = if decision.primary then decision.primary.key else ""
		if guide.Primary ~= key then
			guide.Primary = key
			tracked[player] = nil
		end
	end
	schedule(player, f.nextChange)
	local byKey: { [string]: Activities.Activity } = {}
	for _, row in all do
		byKey[row.key] = row
	end
	local function cardOf(pick: GuideRules.Pick): any
		return card(byKey[pick.key], pick, f, place)
	end
	local alternatives, browse, locked, ambitions = {}, {}, {}, {}
	for _, pick in decision.alternatives do
		table.insert(alternatives, cardOf(pick))
	end
	for _, pick in decision.eligible do
		table.insert(browse, cardOf(pick))
	end
	for _, row in decision.locked do
		local entry = card(byKey[row.key], nil, f, place)
		entry.why = row.detail or Text.get(`Guide.Why.{row.reason}`)
		table.insert(locked, entry)
	end
	for index, goal in goals do
		table.insert(ambitions, ambitionView(goal, index, place))
	end
	revs[player] = (revs[player] or 0) + 1
	local empty = decision.status == nil and decision.primary == nil
	return {
		rev = revs[player],
		place = place,
		mode = guide.Mode,
		status = if decision.status then Text.get(`Guide.Status.{decision.status}`) else nil,
		primary = if decision.primary then cardOf(decision.primary) else nil,
		alternatives = alternatives,
		all = browse,
		locked = locked,
		empty = if empty then Text.get("Guide.Empty") else nil,
		stopPoint = if decision.stopPoint then Text.get("Guide.StopPoint") else nil,
		ambitions = ambitions,
		maxPins = Activities.MaxPins,
		prefs = { interests = table.clone(guide.Interests), session = guide.Session, mode = guide.Mode },
	}
end

local function send(player: Player, refresh: boolean?)
	local snapshot = evaluate(player, refresh)
	if snapshot then
		Snapshot:FireClient(player, snapshot)
		local primary = snapshot.primary
		if primary and shownPrimary[player] ~= primary.key then
			shownPrimary[player] = primary.key
			guideEvent(player, "Shown", { key = primary.key, category = primary.category })
		end
	end
end

-- WP12 hook (see the header). Fire-and-forget.
function AdventureGuideService:OnGuideEvent(callback: (Player, string, { [string]: any }) -> ())
	table.insert(guideCallbacks, callback)
end

-- Asks for a re-evaluation (coalesced and spaced at least MIN_GAP apart, so a
-- burst of owner events is one evaluation; nothing happens while the flag is off).
function AdventureGuideService:Invalidate(player: Player, _reason: string?)
	if not enabled() or pending[player] then
		return
	end
	pending[player] = true
	local wait = math.max(0, (lastSent[player] or -math.huge) + MIN_GAP - os.clock())
	local function run()
		if not pending[player] then
			return
		end
		pending[player] = nil
		if player.Parent ~= nil then
			lastSent[player] = os.clock()
			send(player)
		end
	end
	if wait > 0 then
		task.delay(wait, run)
	else
		task.defer(run)
	end
end

-- Another lane's facts and / or rows (validated now: an invalid row fails
-- the boot of the lane that registered it, never silently).
function AdventureGuideService:RegisterSource(name: string, source: Source)
	assert(type(name) == "string" and not sources[name], `guide source {name} registered twice`)
	local added: { Activities.Activity } = source.rows or {}
	for _, row in added do
		local problem = GuideRules.validate(row)
		assert(problem == nil, `guide source {name}: row {row.key}: {problem}`)
		assert(rowOf(row.key) == nil, `guide source {name}: duplicate row {row.key}`)
		table.insert(extraRows, row)
	end
	sources[name] = source
	table.insert(sourceNames, name)
	table.sort(sourceNames)
end

-- The decision for tests / other read-only callers (no write except Primary).
function AdventureGuideService:Snapshot(player: Player): any?
	if not enabled() then
		return nil
	end
	return evaluate(player, false)
end

---------------------------------------------------------------------------
-- Remote
---------------------------------------------------------------------------

local function answer(player: Player, text: string)
	Notify:FireClient(player, text, "info", { priority = "action", key = "guide:answer" })
end

local function whyText(reason: string?, detail: string?): string
	return detail or Text.get(`Guide.Why.{reason or "Unavailable"}`)
end

local function onRequest(player: Player, action: unknown, arg: unknown)
	-- types -> ranges -> rate limit -> flag / state -> rules
	local request = GuideRules.request(action, arg)
	if not request then
		return
	end
	if not canRequest(player) or not enabled() then
		return
	end
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local guide = guideOf(data)
	local kind = request.action
	if kind == "Refresh" then
		send(player, true)
		return
	elseif kind == "Pin" then
		local f = facts(player, data)
		local goal = GuideGoals.resolve(request.arg, GuideSources.view(player, data, owners, f), rows())
		if goal.state ~= "active" then
			local reason = if goal.state == "done" then "Done" else goal.reason
			answer(player, Text.format("Guide.Answer.CantPin", { why = whyText(reason, nil) }))
			return
		end
		local refusal = GuideRules.pin(guide, request.arg)
		if refusal == "Duplicate" then
			answer(player, Text.get("Guide.Answer.Duplicate"))
		elseif refusal == "Full" then
			answer(player, Text.format("Guide.Answer.Full", { max = Activities.MaxPins }))
		elseif refusal == nil then
			answer(player, Text.format("Guide.Answer.Pinned", { name = goal.name }))
			guideEvent(player, "Accepted", { key = request.arg })
		end
	elseif kind == "Unpin" then
		if GuideRules.unpin(guide, request.arg) then
			answer(player, Text.get("Guide.Answer.Unpinned"))
		end
	elseif kind == "Highlight" then
		GuideRules.highlight(guide, request.arg)
	elseif kind == "Dismiss" then
		if not knownKey(request.arg) then
			return
		end
		GuideRules.dismiss(guide, request.arg, os.time())
		tracked[player] = nil
		answer(player, Text.get("Guide.Answer.Dismissed"))
		local row = rowOf(request.arg)
		guideEvent(player, "Dismissed", { key = request.arg, category = row and row.category })
	elseif kind == "Track" then
		-- a stale card: re-check now, answer with the actual reason
		local row = rowOf(request.arg)
		if not row then
			answer(player, Text.format("Guide.Answer.NotNow", { why = whyText("Expired", nil) }))
			guideEvent(player, "Refused", { key = request.arg })
			return
		end
		local f = facts(player, data)
		local members: { { [string]: any } } = {}
		for _, member in (owners.SquadService and owners.SquadService:GetMembers(player)) or {} do
			local memberData = if member ~= player then DataService:GetData(member) else nil
			if memberData then
				table.insert(members, facts(member, memberData))
			end
		end
		local ok, reason, detail = GuideRules.check(row, {
			facts = f,
			members = members,
			flagOn = flagOn,
			place = PlaceInfo.kind(),
			now = os.time(),
			guide = guide,
		})
		if not ok then
			answer(player, Text.format("Guide.Answer.NotNow", { why = whyText(reason, detail) }))
			guideEvent(player, "Refused", { key = request.arg, category = row.category })
			send(player)
			return
		end
		guide.Primary = row.key
		guide.Dismissed[row.key] = nil
		tracked[player] = true
		guideEvent(player, "Accepted", { key = row.key, category = row.category })
		answer(
			player,
			Text.format("Guide.Answer.Tracked", { title = Text.format(`Guide.Act.{row.key}.Title`, argsOf(row, f)) })
		)
	elseif kind == "Prefs" then
		GuideRules.applyPrefs(guide, request.arg)
		answer(player, Text.get("Guide.Answer.Prefs"))
	elseif kind == "Catalog" then
		local f = facts(player, data)
		local view = GuideSources.view(player, data, owners, f)
		Catalog:FireClient(player, { kind = request.arg, rows = GuideGoals.catalog(request.arg, view, CATALOG_LIMIT) })
		return
	end
	send(player)
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

local OWNERS = {
	"RaidService",
	"TutorialService",
	"SpellbookService",
	"InventoryService",
	"ExpeditionService",
	"QueueService",
	"HubBountyService",
	"QuestService",
	"SchoolStudyService",
	"ProfessionService",
	"SquadService",
	"ContractService",
	"ProgressionService",
	"IdentityService",
	"OnboardingService",
}

function AdventureGuideService:Init(registry)
	DataService = registry.DataService
	for _, name in OWNERS do
		owners[name] = registry[name]
	end
end

local function watch(player: Player)
	for _, attribute in { "TutorialStep", "Level" } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			AdventureGuideService:Invalidate(player, attribute)
		end)
	end
	-- join / leave squad: every member's friend-compatible suggestions change
	player:GetAttributeChangedSignal("SquadMembers"):Connect(function()
		AdventureGuideService:Invalidate(player, "Squad")
		local members = owners.SquadService:GetMembers(player)
		for _, member in members or {} do
			if member ~= player then
				AdventureGuideService:Invalidate(member, "Squad")
			end
		end
	end)
end

function AdventureGuideService:Start()
	local function invalidator(reason: string): (Player, ...any) -> ()
		return function(player: Player)
			AdventureGuideService:Invalidate(player, reason)
		end
	end
	DataService:OnLoaded(function(player: Player, data: any)
		if enabled() then
			sanitize(data) -- save reload: malformed or stale fields fall back
			AdventureGuideService:Invalidate(player, "Loaded")
		end
	end)
	owners.RaidService:OnRunStarted(invalidator("RunStarted"))
	owners.RaidService:OnRunEnded(invalidator("RunEnded"))
	owners.SpellbookService:OnSchoolChosen(invalidator("SchoolChosen"))
	owners.InventoryService:OnChanged(invalidator("Inventory"))
	owners.QuestService:OnChanged(invalidator("Quests"))
	owners.ContractService:OnCompleted(invalidator("Contract"))
	owners.ProgressionService:OnGrimoireChanged(invalidator("Grimoire"))
	owners.IdentityService:OnChanged(invalidator("Identity"))
	owners.OnboardingService:OnSkipped(invalidator("Onboarding"))
	RequestGuide.OnServerEvent:Connect(onRequest)
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		local timer = timers[player]
		if timer then
			task.cancel(timer)
		end
		timers[player] = nil
		pending[player] = nil
		lastSent[player] = nil
		tracked[player] = nil
		seenGoals[player] = nil
		goalDoneAt[player] = nil
		revs[player] = nil
		shownPrimary[player] = nil
	end)
end

return AdventureGuideService
