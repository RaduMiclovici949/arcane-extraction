--!strict
-- 0.47 E closure (OB-D-02): site tools (Config/FieldKit047 SiteTools,
-- FieldKit047 flag). Two authored D site interactions read with a carried
-- tool (template field siteTool, kind "Tool"; the tool is never used up):
--   CargoSeal   : Cargo Inspection Lens at the Bondwake Inspection Hall
--                 (GDE.Site.S.D03.5, work room): three cargo seals, one damaged
--                 this session. The lens says whether a seal is damaged, and
--                 nothing about any loot.
--   AnchorPlumb : Anchor Alignment Plumb at the Horizonward Threshold Gantry
--                 (GDE.Site.A.D08.5, work room): three marked maintenance
--                 anchors; the plumb shows each one's orientation.
-- Fixtures are built only where the authored site is built (its
-- "<site>.work" anchor from Util/ExploreWorld; no substitute site,
-- FA-0.47-02). Each fixture is a server-checked prompt (Util/Prompts):
-- distance + hold + cooldown there, then state (alive, in a run) -> rules
-- (carries the tool) here. A reading goes to the reader only (Notify).
-- Finishing a survey (the damaged seal found / every anchor read) in a run
-- credits Explorer standing once ever (FactionService:Credit, receipt
-- fac:tool:<id>; nothing while Factions047 is off). Public fixtures: no
-- crime, Ghosts may read them. Progress lives in memory for the run.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FieldKit = require(Shared.Config.FieldKit047)
local Exploration = require(Shared.Config.Exploration047)
local MapTags = require(Shared.Util.MapTags)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Build = require(Util.Build)
local Prompts = require(Util.Prompts)
local FieldKitRules = require(Util.FieldKitRules)
local FactionCredit = require(Util.FactionCredit)

local SiteToolService = {}
SiteToolService.OptionalDependencies = { "FactionService" }

local InventoryService: any
local RaidService: any
local FactionService: any -- optional

local Notify = Net.get("Notify")

local COLOR = Color3.fromRGB(205, 190, 150)

local rng = Random.new()
local readings: { [string]: { number } } = {} -- tool id -> session readings
local built: { [string]: Folder } = {} -- tool id -> its fixtures
local read: { [Player]: { [string]: { [number]: boolean } } } = {} -- this run

local function carries(player: Player, tool: FieldKit.SiteTool): boolean
	return InventoryService:CarriesWhere(player, function(template: any): boolean
		return template.siteTool == tool.id
	end)
end

local function onRead(player: Player, tool: FieldKit.SiteTool, index: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or not RaidService:IsInRun(player) then
		return
	end
	if not carries(player, tool) then
		Notify:FireClient(player, Text.get(`SiteTool.{tool.id}.NeedTool`), "info")
		return
	end
	local values = readings[tool.id]
	local value = tool.readings[values[index]]
	Notify:FireClient(
		player,
		Text.format(`SiteTool.{tool.id}.Reading`, {
			n = index,
			reading = Text.get(`SiteTool.{tool.id}.Reading.{value}`),
		}),
		"good"
	)
	local mine = read[player] or {}
	read[player] = mine
	local done = mine[tool.id] or {}
	mine[tool.id] = done
	local was = FieldKitRules.surveyDone(tool, values, done)
	done[index] = true
	if not was and FieldKitRules.surveyDone(tool, values, done) then
		Notify:FireClient(player, Text.get(`SiteTool.{tool.id}.Done`), "good")
		local site = Exploration.SiteById[tool.site]
		local credit = FactionCredit.forSiteTool(tool.id, site and site.region)
		if FactionService and credit then
			FactionService:Credit(player, credit)
		end
	end
end

-- Builds a tool's fixtures in its site room (once, when the site is built).
local function build(tool: FieldKit.SiteTool)
	if built[tool.id] then
		return
	end
	local site = Exploration.SiteById[tool.site]
	local room = nil
	for _, candidate in site and site.rooms or {} do
		if candidate.id == tool.room then
			room = candidate
		end
	end
	if not room then
		warn(`[SiteToolService] {tool.id}: room {tool.room} of {tool.site} not found`)
		return
	end
	readings[tool.id] = FieldKitRules.readings(tool, rng)
	local folder = Instance.new("Folder")
	folder.Name = `SiteTool {tool.id}`
	folder.Parent = workspace
	built[tool.id] = folder
	for index, at in FieldKitRules.fixturePositions(room.at, room.size, tool.fixtures) do
		local part = Build.part(folder, `{tool.id}:{index}`, Vector3.new(1.6, 2.5, 1.6), CFrame.new(at), COLOR)
		part:SetAttribute("SiteTool", tool.id)
		part:SetAttribute("Fixture", index)
		Build.sign(part, Text.format(`SiteTool.{tool.id}.Sign`, { n = index }), COLOR, { maxDistance = 40 })
		local prompt = Prompts.create(part, {
			actionText = Text.get(`SiteTool.{tool.id}.Action`),
			objectText = Text.format(`SiteTool.{tool.id}.Sign`, { n = index }),
			holdDuration = FieldKit.FixtureHold,
			maxDistance = FieldKit.FixtureReach,
		})
		Prompts.onTriggered(prompt, function(player)
			onRead(player, tool, index)
		end)
	end
end

local function onAnchor(instance: Instance)
	local id = instance:GetAttribute("Anchor")
	if type(id) ~= "string" or not instance:IsDescendantOf(workspace) then
		return
	end
	for _, tool in FieldKit.SiteTools do
		if id == tool.site .. ".work" then
			build(tool)
		end
	end
end

-- Session readings (tests, Studio checks): tool id -> reading names.
function SiteToolService:Readings(): { [string]: { string } }
	local out: { [string]: { string } } = {}
	for id, values in readings do
		local tool = FieldKit.SiteToolById[id]
		local names: { string } = {}
		for i, value in values do
			names[i] = tool.readings[value]
		end
		out[id] = names
	end
	return out
end

function SiteToolService:Init(registry)
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
	FactionService = registry.FactionService
end

function SiteToolService:Start()
	if not FeatureFlags.isEnabled(FieldKit.Flag) then
		return
	end
	RaidService:OnRunEnded(function(player)
		read[player] = nil
	end)
	Players.PlayerRemoving:Connect(function(player)
		read[player] = nil
	end)
	CollectionService:GetInstanceAddedSignal(MapTags.Anchor):Connect(onAnchor)
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		onAnchor(part)
	end
end

return SiteToolService
