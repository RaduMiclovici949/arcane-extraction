--!strict
-- 0.47 H (OB-G-26): the legendary journeys' finale scenes (Config/
-- JourneyFinales047, Collections047 flag). One interaction per journey at its
-- authored public site in its region:
--   * the finale stands in its site room when that site is built (the
--     "<site>.work" anchor, Util/ExploreWorld, as the site counters do); no
--     site, no finale, no substitute (FA-0.47-02). Greybox body per finale
--     (FA-0.47-08), replaced by ServerStorage.MapAssets[<asset>] if present.
--   * its prompt (server-checked: Util/Prompts distance + hold) performs the
--     scene: flag -> built + reach -> alive, in a run, not on Watch duty ->
--     rules (CollectionRules.finaleReady: the journey's five verified facts
--     are done and the finale is not performed yet) -> ReceiptService:Claim
--     "legendfinale:<journey>" granting the permanent marker
--     "LegendFinale_<journey>" (UnlockService; an owned marker refuses, so a
--     pruned receipt never pays twice).
--   * then RegionalCollectionService:Evaluate pays the journey (its title and
--     journal marker, unchanged): the journey completes on this real fact.
-- Legal for everyone (public sites, no crime); nothing else is saved here.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Finales = require(Shared.Config.JourneyFinales047)
local Collections = require(Shared.Config.Collections047)
local Exploration = require(Shared.Config.Exploration047)
local CollectionRules = require(Shared.Util.CollectionRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local Text = require(Shared.Util.Text)
local DisplayNames = require(Shared.Util.DisplayNames)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Build = require(Util.Build)
local Prompts = require(Util.Prompts)
local MovementGuard = require(Util.MovementGuard)

local JourneyFinaleService = {}

local DataService: any
local RaidService: any
local ReceiptService: any
local UnlockService: any
local RegionalCollectionService: any

local Notify = Net.get("Notify")

local folder: Folder? = nil
local stands: { [string]: BasePart } = {} -- journey id -> its finale's base part

local function enabled(): boolean
	return FeatureFlags.isEnabled(Finales.Flag)
end

-- The room a finale stands in (nil = its site or room is not authored).
function JourneyFinaleService.room(finale: Finales.Finale): any?
	local site = Exploration.SiteById[finale.site]
	if not site or site.region ~= finale.region then
		return nil
	end
	for _, room in site.rooms or {} do
		if room.id == finale.room then
			return room
		end
	end
	return nil
end

-- Distinct greybox bodies (FA-0.47-08): base part (prompt) + attached parts.
local function body(parent: Instance, finale: Finales.Finale, at: Vector3): BasePart
	local color = finale.color
	local base = Build.part(
		parent,
		finale.journey,
		Vector3.new(4, 1, 4),
		CFrame.new(at + Vector3.new(0, 0.5, 0)),
		Color3.fromRGB(90, 90, 96),
		Enum.Material.Slate
	)
	local top = at + Vector3.new(0, 1, 0)
	if finale.shape == "Bell" then
		local frame =
			Build.part(parent, "BellFrame", Vector3.new(0.6, 7, 4), CFrame.new(top + Vector3.new(0, 3.5, 0)), color)
		frame.Material = Enum.Material.Wood
		local bell = Build.part(parent, "Bell", Vector3.new(3, 3, 3), CFrame.new(top + Vector3.new(0, 4, 0)), color)
		bell.Shape = Enum.PartType.Ball
		bell.Material = Enum.Material.Metal
	elseif finale.shape == "Beacon" then
		Build.part(parent, "BeaconPost", Vector3.new(1, 6, 1), CFrame.new(top + Vector3.new(0, 3, 0)), color)
		local lamp =
			Build.part(parent, "BeaconLamp", Vector3.new(2, 2, 2), CFrame.new(top + Vector3.new(0, 7, 0)), color)
		lamp.Material = Enum.Material.Neon
	elseif finale.shape == "StarDial" then
		local dial = Build.part(
			parent,
			"StarDial",
			Vector3.new(0.4, 5, 5),
			CFrame.new(top + Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			color
		)
		dial.Shape = Enum.PartType.Cylinder
		local star = Build.part(parent, "Star", Vector3.new(1, 1, 1), CFrame.new(top + Vector3.new(0, 5.5, 0)), color)
		star.Material = Enum.Material.Neon
	else -- LockLever
		Build.part(parent, "LockFrame", Vector3.new(4, 5, 1), CFrame.new(top + Vector3.new(0, 2.5, 0)), color)
		Build.part(
			parent,
			"Lever",
			Vector3.new(0.6, 3, 0.6),
			CFrame.new(top + Vector3.new(1.2, 4, -0.8)) * CFrame.Angles(math.rad(30), 0, 0),
			color
		)
	end
	return base
end

-- Performs the finale of `journeyId` for `player` (prompt handler; exposed
-- for tests). Returns nil when performed, else the Strings key of the reason.
function JourneyFinaleService:Perform(player: Player, journeyId: string): string?
	-- flag
	if not enabled() then
		return "JourneyFinale.Off"
	end
	local finale = Finales.ByJourney[journeyId]
	local journey = Collections.JourneyById[journeyId]
	local stand = stands[journeyId]
	-- built + reach
	if not finale or not journey or not stand or not stand:IsDescendantOf(workspace) then
		return "JourneyFinale.NotHere"
	end
	if not MovementGuard.withinRange(player, stand.Position, Finales.Reach) then
		return "JourneyFinale.NotHere"
	end
	-- state
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local data = DataService:GetData(player)
	if not humanoid or humanoid.Health <= 0 or not data then
		return "JourneyFinale.NotHere"
	end
	if not RaidService:IsInRun(player) or RaidService:IsPolice(player) then
		return "JourneyFinale.OnDuty"
	end
	-- rules
	if CollectionRules.finaleDone(data, journey) then
		return "JourneyFinale.AlreadyDone"
	end
	if not CollectionRules.finaleReady(data, journey) then
		return "JourneyFinale.NotReady"
	end
	local marker = CollectionRules.finaleMarker(journeyId)
	local outcome = ReceiptService:Claim(
		player,
		CollectionRules.finaleReceipt(journeyId),
		Finales.ReceiptKind,
		function(save: any)
			if save.Unlocks[marker] then
				error("finale already performed") -- durable second guard
			end
			assert(UnlockService:Grant(player, marker, nil), "finale marker refused")
		end
	)
	if outcome ~= "committed" then
		return "JourneyFinale.AlreadyDone"
	end
	Notify:FireClient(player, Text.get(finale.done), "good")
	-- the journey completes on this fact (its title + journal marker)
	RegionalCollectionService:Evaluate(player)
	RegionalCollectionService:Send(player)
	return nil
end

local function onTriggered(player: Player, journeyId: string)
	local why = JourneyFinaleService:Perform(player, journeyId)
	if why then
		local journey = Collections.JourneyById[journeyId]
		Notify:FireClient(
			player,
			Text.format(why, { name = journey and journey.name or DisplayNames.safe(journeyId) }),
			"info"
		)
	end
end

-- Builds a finale in its site room (once, when the site is built).
local function build(finale: Finales.Finale)
	if stands[finale.journey] then
		return
	end
	local room = JourneyFinaleService.room(finale)
	if not room then
		warn(`[JourneyFinaleService] {finale.journey}: room {finale.room} of {finale.site} not found`)
		return
	end
	local parent = folder
	if not parent then
		local f = Instance.new("Folder")
		f.Name = "JourneyFinales"
		f.Parent = workspace
		folder = f
		parent = f
	end
	local model = Instance.new("Model")
	model.Name = finale.asset
	model.Parent = parent
	local at: Vector3 = room.at
	local base = body(model, finale, at)
	local assets = ServerStorage:FindFirstChild("MapAssets")
	local asset = assets and assets:FindFirstChild(finale.asset)
	if asset and asset:IsA("Model") then
		-- the 0.5 art replaces the greybox body; the base keeps the prompt
		for _, child in model:GetChildren() do
			if child ~= base then
				child:Destroy()
			end
		end
		local art = asset:Clone()
		art:PivotTo(CFrame.new(at + Vector3.new(0, 1, 0)))
		art.Parent = model
	end
	base:SetAttribute("JourneyFinale", finale.journey)
	base:SetAttribute("Site", finale.site)
	local journey = Collections.JourneyById[finale.journey]
	Build.sign(base, journey.name, finale.color, { maxDistance = 60 })
	local prompt = Prompts.create(base, {
		actionText = Text.get(finale.action),
		objectText = journey.name,
		maxDistance = Finales.Reach,
		holdDuration = 1.5,
		keyCode = Enum.KeyCode.E,
	})
	Prompts.onTriggered(prompt, function(player)
		onTriggered(player, finale.journey)
	end)
	stands[finale.journey] = base
end

local function onAnchor(instance: Instance)
	local id = instance:GetAttribute("Anchor")
	if type(id) ~= "string" or not instance:IsDescendantOf(workspace) then
		return
	end
	local site = string.match(id, "^(.+)%.work$")
	local finale = site and Finales.BySite[site]
	if finale then
		build(finale)
	end
end

-- The finales standing in this map (tests, Studio checks): journey id -> base.
function JourneyFinaleService:Stands(): { [string]: BasePart }
	return table.clone(stands)
end

function JourneyFinaleService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
	ReceiptService = registry.ReceiptService
	UnlockService = registry.UnlockService
	RegionalCollectionService = registry.RegionalCollectionService
end

function JourneyFinaleService:Start()
	if not enabled() then
		return
	end
	CollectionService:GetInstanceAddedSignal(MapTags.Anchor):Connect(onAnchor)
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		onAnchor(part)
	end
end

return JourneyFinaleService
