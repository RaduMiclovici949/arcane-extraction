--!strict
-- 0.48 WP04 production feedback (flag Feedback048; docs/audits/0.48/FEEDBACK.md).
-- Display only, after the server's own facts; never a fake success and never
-- a required minigame (PX03-070: every routine action stays one request):
--   * gathering: a node's prompt switching off after a committed harvest
--     (GatherService rest) -> the material's harvest motif, PX03-061;
--   * timed crafts (CraftJobs): started / ready / collected at the real
--     station, Cauldron = bubbling transformation, PX03-062 / 063;
--   * enchanting / runestones: an item's trait or socket really changed in
--     the InventorySnapshot -> runes over you, PX03-064;
--   * appraisal: the AppraisalReport's real fields revealed one step at a
--     time (instant under Reduced motion; absent fields skipped), PX03-065;
--   * research: a new id in HomeSnapshot.research.done, PX03-066;
--   * profession rank milestones (ProfessionSnapshot), PX03-069;
--   * station ambience by purpose (Workshop sparks, Cauldron bubbles,
--     Library pages...), PX03-068.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Items = require(Shared.Config.Items)
local Crafting = require(Shared.Config.Crafting)
local Research = require(Shared.Config.Research)
local Feedback = require(Shared.Config.Feedback)
local FeedbackRules = require(Shared.Util.FeedbackRules)
local FeedbackFx = require(script.Parent.Parent.Parent.Util.FeedbackFx)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local CraftFeedbackController = {}

-- A passive observer must never be the first listener of a snapshot remote:
-- Roblox hands events queued before any listener (the load-time snapshots) to
-- the FIRST connection only, and "CraftFeedback" sorts before their owners.
-- So it starts after every owner of the remotes it watches in this place.
CraftFeedbackController.StartAfter = if PlaceInfo.kind() == "Neighborhood"
	then {
		"InventoryController",
		"MenuController",
		"HomePagesController",
		"EstateController",
		"GardenController",
		"HomeController",
		"HomeStationsController",
	}
	elseif PlaceInfo.kind() == "Tavern" then {
		"InventoryController",
		"MenuController",
		"HomePagesController",
		"TradeWindowController",
	}
	else { "InventoryController", "MenuController", "HomePagesController" }

local SettingsController: any

local GOLD = Color3.fromRGB(255, 220, 130)
local AMBIENT_STUDS = 40 -- [DEFAULT] stations closer than this breathe
local AMBIENT_EVERY = 2.5 -- [DEFAULT] seconds between ambience puffs at full intensity
-- CraftJobs facility -> the station attribute it stands at
local FACILITY_STATION = { Tavern = "Workbench" } :: { [string]: string }

local jobs: { [string]: any } = {}
local lastJobsCheck = os.time()
local items: { [string]: { trait: any, rs: any, id: string } } = {}
local researchDone: any = nil
local tracks: any = nil

local function myRoot(): BasePart?
	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- The nearest station of that kind (else where you stand).
local function stationAt(kind: string): Vector3?
	local root = myRoot()
	local best: Vector3? = nil
	local bestDistance = math.huge
	for _, part in CollectionService:GetTagged(MapTags.Station) do
		if part:IsA("BasePart") and part:GetAttribute("Station") == kind then
			local d = if root then (part.Position - root.Position).Magnitude else 0
			if d < bestDistance then
				best, bestDistance = part.Position, d
			end
		end
	end
	return best or (root and root.Position)
end

local function facilityName(facility: string): string
	return (Crafting.FacilityNames :: any)[facility] or facility
end

local function show(kind: string, at: Vector3?, text: string, count: number, slot: string)
	if not at then
		return
	end
	local look = FeedbackRules.station(kind)
	FeedbackFx.motif(look.motif, at + Vector3.new(0, 2, 0), look.color, 1, count, 1.2)
	FeedbackFx.text(at, text, look.color, 2.5, 16)
	FeedbackFx.cue(slot, text)
end

---------------------------------------------------------------------------
-- Snapshots
---------------------------------------------------------------------------

local function onCraftJobs(snapshot: any)
	local nextJobs = if type(snapshot) == "table" and type(snapshot.jobs) == "table" then snapshot.jobs else {}
	for _, change in FeedbackRules.craftChanges(jobs, nextJobs) do
		local station = FACILITY_STATION[change.facility] or change.facility
		local name = facilityName(change.facility)
		if change.stage == "started" then
			show(
				station,
				stationAt(station),
				Text.format("Ui.Feedback.CraftStarted", { station = name }),
				4,
				"Craft.Start"
			)
		else
			show(
				station,
				stationAt(station),
				Text.format("Ui.Feedback.CraftCollected", { station = name }),
				8,
				"Craft.Done"
			)
			FeedbackFx.motif("Milestone", (stationAt(station) or Vector3.zero) + Vector3.new(0, 1, 0), GOLD, 1, 1, 1)
		end
	end
	jobs = table.clone(nextJobs)
end

local function checkReady()
	local now = os.time()
	for facility, job in jobs do
		if FeedbackRules.readyNow(job, lastJobsCheck, now) then
			local station = FACILITY_STATION[facility] or facility
			show(
				station,
				stationAt(station),
				Text.format("Ui.Feedback.CraftReady", { station = facilityName(facility) }),
				5,
				"Craft.Done"
			)
		end
	end
	lastJobsCheck = now
end

local function onInventory(snapshot: any)
	local stash = if type(snapshot) == "table" and type(snapshot.stash) == "table" then snapshot.stash else {}
	local nextItems: { [string]: { trait: any, rs: any, id: string } } = {}
	local root = myRoot()
	for _, item in stash do
		if type(item) == "table" and type(item.uid) == "string" and type(item.id) == "string" then
			nextItems[item.uid] = { trait = item.trait, rs = item.rs, id = item.id }
			local before = items[item.uid]
			if before and root then
				local template = (Items :: any)[item.id]
				local name = if template then template.displayName else item.id
				if item.trait ~= before.trait and item.trait ~= nil then
					-- PX03-064: the server committed a new enchantment
					FeedbackFx.motif("Runes", root.Position, Feedback.Stations.Enchanting.color, 1, 1, 1.2)
					FeedbackFx.motif("Sparkle", root.Position, Feedback.Stations.Enchanting.color, 1, 6, 1)
					FeedbackFx.text(root.Position, Text.format("Ui.Feedback.Enchanted", { item = name }), GOLD, 2.5, 16)
					FeedbackFx.cue("Enchant.Done")
				elseif item.rs ~= before.rs and item.rs ~= nil then
					FeedbackFx.motif("Runes", root.Position, GOLD, 0.8, 1, 1)
					FeedbackFx.text(root.Position, Text.format("Ui.Feedback.Socketed", { item = name }), GOLD, 2.5, 16)
					FeedbackFx.cue("Enchant.Done")
				end
			end
		end
	end
	items = nextItems
end

local function valueText(value: any): string
	if type(value) == "boolean" then
		return Text.get(if value then "Ui.Feedback.Yes" else "Ui.Feedback.No")
	elseif type(value) == "table" then
		local parts = {}
		for _, line in value do
			table.insert(parts, tostring(line))
		end
		return table.concat(parts, ", ")
	end
	return tostring(value)
end

-- PX03-065: the report's real fields, one at a time (never invented).
local appraisalGui: ScreenGui? = nil
local appraisalToken = 0
local function onAppraisal(report: any)
	local steps = FeedbackRules.appraisalSteps(report)
	if #steps == 0 then
		return
	end
	appraisalToken += 1
	local token = appraisalToken
	if appraisalGui then
		appraisalGui:Destroy()
	end
	local g = Ui.screen("AppraisalStages", 4)
	local box = Instance.new("Frame")
	box.AnchorPoint = Vector2.new(1, 0.5)
	box.Position = UDim2.new(1, -16, 0.45, 0)
	box.Size = UDim2.fromOffset(280, 24 * (#steps + 1) + 8)
	box.BackgroundColor3 = Color3.fromRGB(25, 22, 30)
	box.BackgroundTransparency = 0.25
	box.Active = false -- never blocks clicks or movement
	box.Parent = g
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 2)
	layout.Parent = box
	local function line(text: string, order: number)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.new(1, -12, 0, 22)
		label.Font = Enum.Font.GothamMedium
		label.TextSize = 15
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextColor3 = GOLD
		label.LayoutOrder = order
		label.Text = text
		label.Parent = box
	end
	g.Parent = LocalPlayer:WaitForChild("PlayerGui")
	appraisalGui = g
	if type(report.name) == "string" then
		line(report.name, 0)
	end
	local stepSeconds = if FeedbackFx.fx().motion then Feedback.Appraisal.StepSeconds else 0
	task.spawn(function()
		for i, step in steps do
			if token ~= appraisalToken then
				return -- a newer report replaced this one (stale)
			end
			line(Text.format(`Ui.Feedback.Appraise.{step.field}`, { value = valueText(step.value) }), i)
			FeedbackFx.cue("Appraise.Step")
			if stepSeconds > 0 then
				task.wait(stepSeconds)
			end
		end
		task.wait(5)
		if token == appraisalToken and g.Parent then
			g:Destroy()
		end
	end)
end

local function onHome(snapshot: any)
	local research = if type(snapshot) == "table" then snapshot.research else nil
	local done = if type(research) == "table" then research.done else nil
	if researchDone ~= nil then
		for _, id in FeedbackRules.newlyDone(researchDone, done) do
			local def = (Research.ById :: any)[id]
			local name = if def then def.displayName else id
			-- PX03-066: knowledge discovered (after the server marked it done)
			show(
				"Library",
				stationAt("Library"),
				Text.format("Ui.Feedback.ResearchDone", { name = name }),
				8,
				"Research.Done"
			)
			FeedbackFx.banner(
				Text.format("Ui.Feedback.ResearchDone", { name = name }),
				Feedback.Stations.Library.color,
				3
			)
		end
	end
	researchDone = done or {}
end

local function onProfessions(snapshot: any)
	local nextTracks = if type(snapshot) == "table" then snapshot.tracks else nil
	if tracks ~= nil then
		local root = myRoot()
		for _, up in FeedbackRules.rankUps(tracks, nextTracks) do
			local text = Text.format("Ui.Feedback.RankUp", { track = up.name, rank = up.rank })
			FeedbackFx.banner(text, GOLD, 3)
			if root then
				FeedbackFx.motif("Milestone", root.Position, GOLD, 1.2, 1, 1.2, true)
				FeedbackFx.motif("Sparkle", root.Position, GOLD, 1, 8, 1)
			end
			FeedbackFx.cue("Profession.Rank", text)
		end
	end
	tracks = nextTracks
end

---------------------------------------------------------------------------
-- Gathering and station ambience
---------------------------------------------------------------------------

local function watchGatherPart(part: Instance)
	if not part:IsA("BasePart") or type(part:GetAttribute("GatherId")) ~= "string" then
		return
	end
	local prompt = part:FindFirstChildWhichIsA("ProximityPrompt", true)
	if not prompt then
		return
	end
	prompt:GetPropertyChangedSignal("Enabled"):Connect(function()
		if prompt.Enabled then
			return
		end
		-- PX03-061: the node rests only after the server committed the harvest
		local motif = FeedbackRules.gatherMotif(part:GetAttribute("GatherItem"))
		FeedbackFx.motif(motif, part.Position, part.Color, 1, 6, 0.8)
		FeedbackFx.motif("Sparkle", part.Position, GOLD, 0.8, 3, 0.8)
		FeedbackFx.cue("Gather.Harvest")
	end)
end

local function watchGathering(folder: Instance)
	for _, child in folder:GetChildren() do
		task.spawn(watchGatherPart, child)
	end
	folder.ChildAdded:Connect(function(child)
		task.delay(0.5, watchGatherPart, child) -- prompt + attributes arrive with it
	end)
end

local lastAmbient = 0
local function ambience()
	local fx = FeedbackFx.fx()
	local now = os.clock()
	if fx.scale <= 0 or now - lastAmbient < AMBIENT_EVERY / fx.scale then
		return
	end
	lastAmbient = now
	local root = myRoot()
	if not root then
		return
	end
	for _, part in CollectionService:GetTagged(MapTags.Station) do
		local kind = part:GetAttribute("Station")
		if part:IsA("BasePart") and type(kind) == "string" and Feedback.Stations[kind] then
			if (part.Position - root.Position).Magnitude <= AMBIENT_STUDS then
				local look = Feedback.Stations[kind]
				FeedbackFx.motif(look.motif, part.Position + Vector3.new(0, 2.5, 0), look.color, 0.6, 2, 1.6)
			end
		end
	end
end

function CraftFeedbackController:Init(registry)
	SettingsController = registry.SettingsController
end

function CraftFeedbackController:Start()
	if not FeedbackFx.enabled() then
		return -- flag off: unchanged
	end
	FeedbackFx.setPrefs(SettingsController:All())
	Net.get("CraftJobs").OnClientEvent:Connect(onCraftJobs)
	Net.get("InventorySnapshot").OnClientEvent:Connect(onInventory)
	Net.get("AppraisalReport").OnClientEvent:Connect(onAppraisal)
	Net.get("HomeSnapshot").OnClientEvent:Connect(onHome)
	Net.get("ProfessionSnapshot").OnClientEvent:Connect(onProfessions)
	local existing = workspace:FindFirstChild("Gathering")
	if existing then
		watchGathering(existing)
	end
	workspace.ChildAdded:Connect(function(child: Instance)
		if child.Name == "Gathering" then
			watchGathering(child)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			checkReady()
			ambience()
		end
	end)
end

return CraftFeedbackController
