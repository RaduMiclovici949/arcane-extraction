--!strict
-- 0.47 B01: optional deep expeditions (DeepExpeditions + AuthoredWorld flags).
-- Owns the in-run deep route state of each player (never saved: a route
-- lives inside one run). Routes: Config/DeepExpeditions (12, 3 per region,
-- 3 stages each). Rules: Util/DeepRoute.
--
--   * Opt-in: the first stage's site has a "Deep expedition" marker; holding
--     its prompt starts the route (one route per run, never Watch duty runs).
--     Nobody is forced: normal extraction is always available.
--   * Each stage uses an existing interaction at a real catalog anchor:
--     search (hold), repair (RepairHolds holds), deliver (take at the stage
--     site, hand in at the district's public intake), defeat (kill one of
--     the district's own authored creatures).
--   * The active stage has a telegraphed local hazard that escalates with the
--     stage index (personal: only the route's owner is hurt; health through
--     CombatService).
--   * Between stages the player chooses: go deeper (RequestDeepExpedition
--     "Continue" or simply act at the next site) for more route credit, or
--     stop ("Stop") / extract through any valid gate with what is secured.
--   * Settlement step "DeepExpeditions": only an "Extracted" run pays, one
--     ReceiptService claim per cleared stage (deep:<runId>:<stage receipt>),
--     each rolling that stage's Config/LootTables container into the stash
--     (InventoryService:Deliver). Death, arrest or a safe return lose the
--     uncashed credit.
--
-- 0.49 (FA-0.49-02 F9 / F10): holding the first site starts the route and
-- counts as its first action; every prompt says what it does (Repair /
-- Search / Pick up / Hand in); the snapshot carries one action line, its
-- place and the site anchor (client pointer); "Stop" pauses (DeepRoute
-- resume: "Resume" or acting at the route's site); a lost route sends no
-- panel.
-- Remotes: RequestDeepExpedition(action: Continue | Stop | Resume | Status)
-- -> DeepExpeditionSnapshot.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.DeepExpeditions)
local Items = require(Shared.Config.Items)
local Maps = require(Shared.Config.Maps)
local Regions = require(Shared.Config.Regions)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Text = require(Shared.Util.Text)
local DisplayNames = require(Shared.Util.DisplayNames)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Build = require(Util.Build)
local Catalog = require(Util.AuthoredCatalog)
local DeepRoute = require(Util.DeepRoute)
local Journal = require(Util.AuthoredJournal)
local LootRoll = require(Util.LootRoll)
local MovementGuard = require(Util.MovementGuard)
local Prompts = require(Util.Prompts)
local RateLimit = require(Util.RateLimit)

local DeepExpeditionService = {}

local DataService: any
local RaidService: any
local ReceiptService: any
local InventoryService: any
local CombatService: any

local Notify = Net.get("Notify")
local rng = Random.new()
local canRequest = RateLimit.new(0.5)

type Role = { routeId: string, stage: number, kind: "stage" | "deliverTo" }
type Live = DeepRoute.State & { runId: string }

local states: { [Player]: Live } = {}
local startedRun: { [Player]: string } = {} -- runId a route was started in (one per run)
local hazards: { [Player]: BasePart } = {}
local roles: { [string]: { Role } } = {} -- anchor id -> what it is for, this region
local markers: { [string]: BasePart } = {} -- anchor id -> marker

local function enabled(): boolean
	return FeatureFlags.isEnabled("DeepExpeditions") and FeatureFlags.isEnabled("AuthoredWorld")
end

local function regionId(): string?
	local region = Regions.ByMapId[PlaceInfo.mapId() or Maps.Order[1]]
	return region and region.id
end

local function routeOf(state: Live): any
	return Config.ById[state.routeId]
end

local function stageOf(state: Live): any
	return routeOf(state).stages[state.stage]
end

local function districtName(id: string): string
	return Journal.Sites[id] or DisplayNames.district(id)
end

-- 0.49 (F9): the prompt verb of each stage interaction (one word the player
-- also reads in the panel: "Hold Repair at the purple marker").
local PROMPT_KEY: { [string]: string } = {
	repair = "DeepRoute049.Prompt.Repair",
	search = "DeepRoute049.Prompt.Search",
	take = "DeepRoute049.Prompt.Take",
	deliver = "DeepRoute049.Prompt.Deliver",
	defeat = "DeepRoute049.Prompt.Defeat",
}
local ACT_KEY: { [string]: string } = {
	repair = "DeepRoute049.Act.Repair",
	search = "DeepRoute049.Act.Search",
	take = "DeepRoute049.Act.Take",
	deliver = "DeepRoute049.Act.Deliver",
	defeat = "DeepRoute049.Act.Defeat",
}

-- 0.49 (F9): the next thing to do on this route as one line, where, and the
-- anchor of the site the client's pointer marks (nil = nothing to do now).
local function nextStep(state: Live): (string?, string?, string?, string?)
	local route = routeOf(state)
	local kind, anchor, index = DeepRoute.nextAction(state, route)
	if not kind then
		return nil, nil, nil, nil
	end
	local stage = route.stages[index] or stageOf(state)
	local action: string
	if kind == "next" then
		local verb = if stage.interaction == "deliver" then "take" else stage.interaction
		action = Text.format("DeepRoute049.Act.Next", { verb = Text.get(PROMPT_KEY[verb] or PROMPT_KEY.search) })
	else
		action = Text.format(ACT_KEY[kind], { done = state.progress, needed = Config.RepairHolds })
	end
	local site = if anchor then (Catalog.Anchors[anchor] or {}).site else nil
	return action, districtName(site or stage.district), anchor, kind
end

local function snapshot(player: Player)
	local state = states[player]
	local active = nil
	-- a lost or settled route has nothing left to show (0.49 F10: no stale panel)
	if state and state.status ~= "Lost" and state.status ~= "Settled" then
		local route = routeOf(state)
		local stage = stageOf(state)
		local action, place, anchor, kind = nextStep(state)
		active = {
			name = route.name,
			routeId = route.id,
			stage = state.stage,
			stages = #route.stages,
			cleared = state.cleared,
			status = state.status,
			objective = stage.objective,
			district = districtName(stage.district),
			interaction = stage.interaction,
			progress = state.progress,
			needed = if stage.interaction == "repair" then Config.RepairHolds else 1,
			carrying = state.carrying,
			deliverTo = if stage.deliverTo
				then districtName((Catalog.Anchors[stage.deliverTo] or {}).site or stage.district)
				else nil,
			-- 0.49 (F9): one action line, its place and the site to point at
			action = action,
			place = place,
			anchor = anchor,
			kind = kind,
		}
	end
	Net.get("DeepExpeditionSnapshot"):FireClient(player, { active = active })
end

---------------------------------------------------------------------------
-- The escalating local hazard of the active stage (telegraphed pulses).
---------------------------------------------------------------------------

local function stopHazard(player: Player)
	local part = hazards[player]
	hazards[player] = nil
	if part then
		part:Destroy()
	end
end

local function startHazard(player: Player, state: Live)
	stopHazard(player)
	local marker = markers[stageOf(state).anchor]
	if not marker then
		return
	end
	local tuning = DeepRoute.hazard(Config.Hazard, state.stage)
	local center = marker.Position + Vector3.new(Config.Hazard.offset, -1.4, Config.Hazard.offset)
	local part = Build.part(
		workspace,
		"DeepHazard",
		Vector3.new(tuning.radius * 2, 0.4, tuning.radius * 2),
		CFrame.new(center),
		Color3.fromRGB(150, 80, 230),
		Enum.Material.Neon
	)
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part:SetAttribute("OwnerUserId", player.UserId)
	part:SetAttribute("DeepStage", state.stage)
	CollectionService:AddTag(part, "DeepHazard") -- 0.49: the owner's "step off" cue
	hazards[player] = part
	local stage = state.stage
	task.spawn(function()
		local started = os.clock()
		local hitWindow = -1
		while hazards[player] == part and states[player] == state and state.stage == stage do
			local elapsed = (os.clock() - started) % tuning.period
			local live = elapsed >= Config.Hazard.warning and elapsed < Config.Hazard.warning + Config.Hazard.hot
			part.Transparency = if elapsed < Config.Hazard.warning then 0.55 elseif live then 0.1 else 0.9
			local window = math.floor((os.clock() - started) / tuning.period)
			if live and window ~= hitWindow and state.status == "Active" then
				local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				if humanoid and MovementGuard.withinRange(player, center, tuning.radius) then
					hitWindow = window
					-- the owner opted into this route: like a hunted creature hitting
					-- back at its Ghost hunter, the risk also reaches a Ghost
					-- (`provoked`); environment damage alone never hurts Ghosts
					CombatService:ApplyDamage(
						humanoid,
						{ amount = tuning.damage, cause = "a deep expedition hazard", provoked = true }
					)
				end
			end
			task.wait(0.3)
		end
		if part.Parent then
			part:Destroy()
		end
	end)
end

---------------------------------------------------------------------------
-- Stage actions
---------------------------------------------------------------------------

local function finishStage(player: Player, state: Live)
	stopHazard(player)
	local route = routeOf(state)
	if state.status == "Done" then
		Notify:FireClient(
			player,
			Text.format("DeepRoute049.Complete", { name = route.name, count = state.cleared }),
			"good"
		)
	else
		local nextStage = route.stages[state.stage + 1]
		Notify:FireClient(
			player,
			Text.format("DeepRoute049.Cleared", {
				stage = state.stage,
				count = state.cleared,
				place = districtName(nextStage.district),
			}),
			"good"
		)
	end
	snapshot(player)
end

local function act(player: Player, state: Live, action: DeepRoute.Action)
	local route = routeOf(state)
	local completed = DeepRoute.act(state, route, action, Config.RepairHolds)
	if completed then
		finishStage(player, state)
		return
	end
	if action == "take" and state.carrying then
		Notify:FireClient(
			player,
			Text.format("DeepExpedition.Carrying", { district = districtName(stageOf(state).district) }),
			"info"
		)
	elseif action == "repair" then
		Notify:FireClient(
			player,
			Text.format("DeepExpedition.Repairing", { done = state.progress, needed = Config.RepairHolds }),
			"info"
		)
	end
	snapshot(player)
end

local function goDeeper(player: Player, state: Live): boolean
	if not DeepRoute.advance(state, routeOf(state)) then
		return false
	end
	local action, place = nextStep(state)
	Notify:FireClient(
		player,
		Text.format("DeepRoute049.Deeper", {
			stage = state.stage,
			stages = #routeOf(state).stages,
			action = action or "",
			place = place or "",
		}),
		"info"
	)
	startHazard(player, state)
	snapshot(player)
	return true
end

-- 0.49 (F9): holding the first site's prompt starts the route AND counts as
-- its first action (no second, unexplained hold at the same marker).
local function begin(player: Player, routeId: string, firstAction: DeepRoute.Action?)
	local route = Config.ById[routeId]
	local data = DataService:GetData(player)
	local runId = data and data.Run and data.Run.Id
	local ok, why = DeepRoute.canStart(route, {
		enabled = enabled(),
		inRun = typeof(runId) == "string",
		police = RaidService:IsPolice(player),
		regionId = regionId(),
		startedThisRun = if runId and startedRun[player] == runId then 1 else 0,
		perRun = Config.PerRun,
	})
	if not ok then
		Notify:FireClient(
			player,
			if why == "already this run"
				then Text.get("DeepExpedition.OnePerRun")
				elseif why == "on duty" then Text.get("DeepExpedition.NotOnDuty")
				else Text.get("DeepExpedition.CantStart"),
			"bad"
		)
		return
	end
	local state: Live = DeepRoute.new(routeId, os.time()) :: any
	state.runId = runId :: string
	states[player] = state
	startedRun[player] = runId :: string
	local completed = firstAction ~= nil and DeepRoute.act(state, route, firstAction, Config.RepairHolds)
	if completed then
		finishStage(player, state) -- "Stage 1 cleared ..." says it started and what's next
		return
	end
	local action = nextStep(state)
	Notify:FireClient(
		player,
		Text.format("DeepRoute049.Started", {
			name = route.name,
			stages = #route.stages,
			action = action or "",
		}),
		"good"
	)
	startHazard(player, state)
	snapshot(player)
end

-- 0.49 (F10): Stopped -> back where it was paused (hazard again if a stage is under way).
local function resumeRoute(player: Player, state: Live): boolean
	if not DeepRoute.resume(state) then
		return false
	end
	if state.status == "Active" then
		startHazard(player, state)
	end
	local action = nextStep(state)
	Notify:FireClient(player, Text.format("DeepRoute049.Resumed", { action = action or "" }), "info")
	snapshot(player)
	return true
end

local function actionFor(stage: any, role: Role): DeepRoute.Action?
	if role.kind == "deliverTo" then
		return "deliver"
	elseif stage.interaction == "search" then
		return "search"
	elseif stage.interaction == "repair" then
		return "repair"
	elseif stage.interaction == "deliver" then
		return "take"
	end
	return nil -- defeat: the kill counts, the site explains
end

local function onSite(player: Player, anchorId: string)
	if not enabled() or not RaidService:IsInRun(player) then
		return
	end
	local state = states[player]
	for _, role in roles[anchorId] or ({} :: { Role }) do
		-- 0.49 (F10): a paused route picks up again by acting at its site
		if state and state.routeId == role.routeId and state.status == "Stopped" then
			resumeRoute(player, state)
		end
		if state and state.routeId == role.routeId then
			if state.status == "Choice" and role.kind == "stage" and role.stage == state.stage + 1 then
				goDeeper(player, state) -- acting at the next site = choosing to continue
			end
			if state.status == "Active" and role.stage == state.stage then
				local stage = stageOf(state)
				local action = actionFor(stage, role)
				if action ~= nil then
					act(player, state, action :: DeepRoute.Action)
				else
					Notify:FireClient(
						player,
						Text.format("DeepExpedition.DefeatHint", { district = districtName(stage.district) }),
						"info"
					)
				end
				return
			end
		elseif not state and role.stage == 1 and role.kind == "stage" then
			local first = Config.ById[role.routeId].stages[1]
			begin(player, role.routeId, actionFor(first, role))
			return
		end
	end
	Notify:FireClient(player, Text.get("DeepExpedition.NothingHere"), "info")
end

---------------------------------------------------------------------------
-- Site markers at the real catalog anchors of this region
---------------------------------------------------------------------------

local function placeMarker(anchor: BasePart, anchorId: string)
	if markers[anchorId] or not anchor:IsDescendantOf(workspace) then
		return
	end
	local list = roles[anchorId]
	local first = list[1]
	local route = Config.ById[first.routeId]
	local stage = route.stages[first.stage]
	local hold = if first.kind == "deliverTo"
		then Config.HoldSeconds.deliver
		else (Config.HoldSeconds :: any)[stage.interaction] or Config.HoldSeconds.start
	local marker = Build.part(
		workspace,
		"DeepExpeditionSite",
		Vector3.new(1.6, 3, 1.6),
		CFrame.new(anchor.Position + Vector3.new(3, 1.5, 3)),
		Color3.fromRGB(120, 90, 200),
		Enum.Material.SmoothPlastic
	)
	marker.CanCollide = false
	marker:SetAttribute("DeepAnchor", anchorId)
	marker:SetAttribute("DeepRoute", first.routeId)
	marker:SetAttribute("DeepStage", first.stage)
	CollectionService:AddTag(marker, "DeepExpeditionSite")
	if first.stage == 1 and first.kind == "stage" then
		Build.sign(marker, Text.format("DeepExpedition.Sign", { name = route.name }), Color3.new(1, 1, 1))
	end
	markers[anchorId] = marker
	-- 0.49 (F9): the prompt says what holding it does here ("Repair",
	-- "Search", "Pick up", "Hand in") and names the route
	local verb = if first.kind == "deliverTo"
		then "deliver"
		elseif stage.interaction == "deliver" then "take"
		else stage.interaction
	local prompt = Prompts.create(marker, {
		actionText = Text.get(PROMPT_KEY[verb] or "DeepExpedition.PromptAction"),
		objectText = route.name,
		holdDuration = hold,
		maxDistance = 10,
	})
	Prompts.onTriggered(prompt, function(player: Player)
		onSite(player, anchorId)
	end)
end

local function considerAnchor(part: Instance)
	if not part:IsA("BasePart") then
		return
	end
	local id = part:GetAttribute("Anchor")
	if typeof(id) == "string" and roles[id] then
		-- anchors are parented after tagging: wait a frame for the layout
		task.defer(function()
			if part:IsDescendantOf(workspace) then
				placeMarker(part, id)
			end
		end)
	end
end

local function indexRoles(region: string?)
	for _, route in Config.Routes do
		if route.region == region then
			for index, stage in route.stages do
				roles[stage.anchor] = roles[stage.anchor] or {}
				table.insert(roles[stage.anchor], { routeId = route.id, stage = index, kind = "stage" })
				if stage.deliverTo then
					roles[stage.deliverTo] = roles[stage.deliverTo] or {}
					table.insert(roles[stage.deliverTo], { routeId = route.id, stage = index, kind = "deliverTo" })
				end
			end
		end
	end
end

---------------------------------------------------------------------------
-- Settlement: pay cleared stages once, only after a successful extraction.
---------------------------------------------------------------------------

local function pay(player: Player, state: Live, index: number): boolean
	local stage = routeOf(state).stages[index]
	local region = Regions.ById[routeOf(state).region]
	local key = DeepRoute.receiptKey(state.runId, stage.receipt)
	local outcome = ReceiptService:Claim(player, key, Config.ReceiptKind, function()
		local ids = LootRoll.roll(stage.container, rng, 0, 0, stage.regionalPool, if region then region.tier else 1)
		for _, templateId in ids do
			local template = Items[templateId]
			local condition = if template and template.kind == "Valuable" then LootRoll.rollCondition(rng, 0) else nil
			local item = InventoryService:CreateLoot(templateId, condition)
			if item then
				InventoryService:Deliver(player, item, Text.get("DeepExpedition.Source"))
			end
		end
	end)
	return outcome == "committed"
end

-- 0.47 G04: OnRouteSettled(fn(player, info)) after a route's settlement
-- (expedition ladders, EndgameService). Deferred, so it runs after this
-- settlement step committed; info = { runId, routeId, startedAt, outcome,
-- role, ascensionRank, mapId, paid }. The listener verifies the stage
-- receipts itself (ReceiptService), it never trusts `paid`.
local settledCallbacks: { (Player, any) -> () } = {}
function DeepExpeditionService:OnRouteSettled(callback: (Player, any) -> ())
	table.insert(settledCallbacks, callback)
end

function DeepExpeditionService:Settle(player: Player, summary: any)
	local state = states[player]
	if not state then
		return
	end
	if summary.runId and summary.runId ~= state.runId then
		states[player] = nil -- a different run: this credit was never secured
		stopHazard(player)
		return
	end
	-- decide on a copy so a failed (rolled back) attempt can be retried
	local indexes = DeepRoute.settle(table.clone(state) :: any, summary.outcome)
	local paid = 0
	for _, index in indexes do
		if pay(player, state, index) then
			paid += 1
		end
	end
	DeepRoute.settle(state, summary.outcome)
	states[player] = nil
	stopHazard(player)
	local info = table.freeze({
		runId = state.runId,
		routeId = state.routeId,
		startedAt = state.startedAt,
		outcome = summary.outcome,
		role = summary.role,
		ascensionRank = summary.ascensionRank,
		mapId = summary.mapId,
		paid = #indexes,
	})
	for _, callback in settledCallbacks do
		task.defer(callback, player, info)
	end
	if summary.outcome == "Extracted" and paid > 0 then
		Notify:FireClient(
			player,
			Text.format("DeepExpedition.Paid", { name = routeOf(state).name, count = paid }),
			"good"
		)
	elseif summary.outcome ~= "Extracted" and state.cleared > 0 then
		Notify:FireClient(player, Text.format("DeepExpedition.Lost", { count = state.cleared }), "bad")
	end
	snapshot(player)
end

local function onRequest(player: Player, action: unknown)
	if typeof(action) ~= "string" or #(action :: string) > 16 then
		return
	end
	if not canRequest(player) or not enabled() then
		return
	end
	local state = states[player]
	if action == "Continue" and state then
		if not goDeeper(player, state) then
			snapshot(player)
		end
	elseif action == "Stop" and state then
		if DeepRoute.abandon(state) then
			stopHazard(player)
			Notify:FireClient(player, Text.format("DeepRoute049.Paused", { count = state.cleared }), "info")
		end
		snapshot(player)
	elseif action == "Resume" and state then
		if not resumeRoute(player, state) then
			snapshot(player)
		end
	elseif action == "Status" then
		snapshot(player)
	end
end

function DeepExpeditionService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
	ReceiptService = registry.ReceiptService
	InventoryService = registry.InventoryService
	CombatService = registry.CombatService
end

function DeepExpeditionService:Start()
	Net.get("RequestDeepExpedition").OnServerEvent:Connect(onRequest)
	RaidService:OnSettle("DeepExpeditions", function(player: Player, _data: any, summary: any)
		DeepExpeditionService:Settle(player, summary)
	end)
	-- 0.47 H (save v33, OB-G-52): the route of this run goes into the
	-- settlement record, so the expedition ladder (EndgameService step
	-- "EndgameLadder") can be verified on any server that settles it.
	RaidService:OnCapture("Deep", function(player: Player, _data: any, summary: any): any
		local state = states[player]
		if state and state.runId == summary.runId then
			return { RunId = state.runId, Route = state.routeId, StartedAt = state.startedAt }
		end
		return nil
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		states[player] = nil
		startedRun[player] = nil
		stopHazard(player)
	end)
	-- [DEFAULT] (0.47 autonomous design): the route's risk is the owner's
	-- life. A Ghost's death doesn't end the run (accepted rule), so the route
	-- ends here on any death: uncashed credit is lost, the run goes on.
	local function watchDeath(player: Player, character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
		if not humanoid then
			return
		end
		humanoid.Died:Connect(function()
			local state = states[player]
			if not state or state.status == "Settled" or state.status == "Lost" then
				return
			end
			DeepRoute.settle(state, "Died") -- status Lost: never pays
			stopHazard(player)
			if state.cleared > 0 then
				Notify:FireClient(player, Text.format("DeepExpedition.Lost", { count = state.cleared }), "bad")
			end
			state.cleared = 0
			snapshot(player)
		end)
	end
	local function watchPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			watchDeath(player, character)
		end)
		if player.Character then
			task.spawn(watchDeath, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	if not enabled() then
		return
	end
	indexRoles(regionId())
	CollectionService:GetInstanceAddedSignal(MapTags.Anchor):Connect(considerAnchor)
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		considerAnchor(part)
	end
	-- defeat stages: one of the stage district's own authored creatures
	CombatService:OnKilled(function(humanoid: Humanoid, killer: Player?)
		local state = killer and states[killer]
		if not killer or not state or state.status ~= "Active" then
			return
		end
		local enemyId = humanoid.Parent and humanoid.Parent:GetAttribute("AuthoredEnemyId")
		local enemy = typeof(enemyId) == "string" and Catalog.Enemies[enemyId]
		local stage = stageOf(state)
		if enemy and stage.interaction == "defeat" and enemy.habitat == stage.district then
			act(killer, state, "kill")
		end
	end)
end

return DeepExpeditionService
