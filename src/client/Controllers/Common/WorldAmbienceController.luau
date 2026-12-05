--!strict
-- 0.48 WP05 world ambience, client presentation (World048). Local and
-- cosmetic: no request is sent, nothing is granted, opened or revealed.
-- One foreground beat at a time, BeatGap apart, never in combat, nothing at
-- Minimal effects, still under Reduced motion (Shared/Util/WorldRules;
-- PX05-38 / 40 peaceful pacing):
--   * vignettes (PX03-041 / 042 / 082, PX05-32 / 37): the 46 props tagged
--     WorldVignette show their name the first time the player comes close
--     (readable landmark) and play their little scene on a local visit;
--   * regional and neighborhood phenomena (PX03-083 / 089, PX05-35 / 36);
--   * weather transitions (PX03-086 / 048) with a caption;
--   * rare night spectacles (PX03-087): deterministic per world day, never
--     announced, never rewarded;
--   * rooftop viewpoints (PX03-046) and underground identities (PX03-047);
--   * wildlife ambience around existing creatures (PX03-049);
--   * natural mystery cues near already visible exploration step markers
--     (PX03-043; a hidden step is never hinted);
--   * the discovery card (PX03-050 / 090 / 044): after the server's
--     Discovery fact (AchievementService already saved the Atlas entry), a
--     small closable card with the discovery's name, suitable for a
--     screenshot. It never blocks input and closes by itself.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Net)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Text = require(Shared.Util.Text)
local World048 = require(Shared.Config.World048)
local Moments = require(Shared.Config.WorldMoments048)
local WorldRules = require(Shared.Util.WorldRules)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local FeedbackFx = require(Util.FeedbackFx)
local Captions = require(Util.Captions)
local WorldProps = require(Util.WorldProps)

local WorldAmbienceController = {}

local SettingsController: any
local Caps = World048.Caps
local STEP_TAG = "ExploreStep" -- Util/ExploreWorld.StepTag (server util; read only)
local WILDLIFE_FOLDER = "Wildlife047" -- WildlifeService folder (read only)
local TITLE_COLOR = Color3.fromRGB(255, 235, 190)

local prefs: { [string]: any } = {}
local beats = WorldRules.newBeats()
local place: string? = nil
local layoutName: string? = nil
local layout: any = nil
local titled: { [string]: boolean } = {}
local seen: { [string]: boolean } = {}
local cueAt: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any
local tint: ColorCorrectionEffect? = nil
local underground: string? = nil
local nextPhenomenon = 0
local wildlifeAt: number? = nil
local rareDay: number? = nil
local lastHurt: number? = nil
local lastCast: number? = nil
local card: Frame? = nil
local cardSerial = 0

local function myRoot(): BasePart?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function textScale(): number
	local s = prefs.TextScale
	return if type(s) == "number" and s == s then math.clamp(s, 0.8, 1.4) else 1
end

local function around(at: Vector3): Vector3
	local angle = math.random() * math.pi * 2
	local reach = 8 + math.random() * 8
	return at + Vector3.new(math.cos(angle) * reach, 3 + math.random() * 3, math.sin(angle) * reach)
end

local function playVignette(part: BasePart, moment: any, fx: WorldRules.Fx)
	FeedbackFx.motif(moment.motif, part.Position + Vector3.new(0, part.Size.Y / 2 + 0.6, 0), moment.color, 0.8, 4, 1.6)
	local motion = WorldRules.motion(moment.motion, fx)
	local goal = WorldProps.goal(part, motion)
	if goal then
		WorldProps.ghostMove(part, goal, 2.4)
	else
		WorldProps.glow(part, moment.color, 2.4, if FeedbackFx.fx().safe then 0.6 else 1.2)
	end
end

local function vignettes(at: Vector3, now: number, combat: boolean, fx: WorldRules.Fx, night: boolean)
	for _, part in CollectionService:GetTagged(MapTags.WorldVignette) do
		local id = part:GetAttribute("MomentId")
		local moment = if typeof(id) == "string" then Moments.ById[id] else nil
		if not moment or not part:IsA("BasePart") then
			continue
		end
		local distance = (part.Position - at).Magnitude
		if distance <= Caps.LandmarkRadius and not titled[moment.id] and not combat then
			titled[moment.id] = true
			FeedbackFx.text(
				part.Position + Vector3.new(0, 4, 0),
				Text.format("Ui.WorldAmbienceController.Moment", { title = Text.get(moment.title) }),
				TITLE_COLOR,
				4,
				math.floor(16 * textScale())
			)
		end
		if
			distance <= Caps.MomentRadius
			and WorldRules.canBeat(beats, now, combat, fx)
			and WorldRules.momentReady(beats, moment.id, now, moment.night, night)
		then
			WorldRules.markMoment(beats, moment.id, now)
			playVignette(part, moment, fx)
			return
		end
	end
end

local function setTint(kind: string?, fx: WorldRules.Fx)
	local def = if kind then World048.Underground[kind] else nil
	if def and fx.scale > 0 then
		local effect = tint
		if not effect then
			local e = Instance.new("ColorCorrectionEffect")
			e.Name = "WorldUnderground048"
			e.Parent = Lighting
			tint = e
			effect = e
		end
		(effect :: ColorCorrectionEffect).TintColor = def.tint
	elseif tint then
		tint:Destroy()
		tint = nil
	end
end

local function places(at: Vector3, now: number, combat: boolean, fx: WorldRules.Fx)
	local view = WorldRules.viewpoint(layoutName, at)
	if view and not seen[`view:{view}`] and not combat then
		seen[`view:{view}`] = true
		local line = Text.get(`World.Viewpoint.{view}`)
		FeedbackFx.text(at + Vector3.new(0, 5, 0), line, TITLE_COLOR, 4, math.floor(16 * textScale()))
		Captions.cue(line)
	end
	local below = if layout then WorldRules.underground(layout, at) else nil
	if below ~= underground then
		underground = below
		setTint(below, fx)
		if below and not seen[`under:{below}`] then
			seen[`under:{below}`] = true
			Captions.cue(Text.get(`World.Underground.{below}`))
		end
	end
	if below and WorldRules.canBeat(beats, now, combat, fx) then
		local def = World048.Underground[below]
		WorldRules.beat(beats, now)
		FeedbackFx.motif(def.motif, around(at), def.color, 0.6, 3, 2)
	end
end

local function phenomenon(at: Vector3, now: number, combat: boolean, fx: WorldRules.Fx)
	if now < nextPhenomenon or not place then
		return
	end
	local def = World048.Phenomena[place]
	if def and WorldRules.canBeat(beats, now, combat, fx) then
		nextPhenomenon = now + math.random(Caps.PhenomenonMin, Caps.PhenomenonMax)
		WorldRules.beat(beats, now)
		FeedbackFx.motif(def.motif, around(at), def.color, 0.8, 5, 2.5)
		if not seen[`phen:{place}`] then
			seen[`phen:{place}`] = true
			Captions.cue(Text.get(`World.Phenomenon.{place}`))
		end
	end
end

local function rare(at: Vector3, now: number, combat: boolean, fx: WorldRules.Fx, night: boolean)
	if not night or not place then
		return
	end
	local day = WorldRules.dayIndex(workspace:GetServerTimeNow())
	if rareDay == day then
		return
	end
	local spectacle = WorldRules.rare(day, place)
	if not spectacle then
		rareDay = day
		return
	end
	if not WorldRules.canBeat(beats, now, combat, fx) then
		return
	end
	rareDay = day
	WorldRules.beat(beats, now)
	Captions.cue(Text.get(`World.Rare.{spectacle.id}`))
	local bursts = math.max(1, math.floor(Caps.RareSeconds / 5))
	for i = 0, bursts - 1 do
		task.delay(i * 5, function()
			FeedbackFx.motif(
				spectacle.motif,
				at + Vector3.new(math.random(-30, 30), 40, math.random(-30, 30)),
				spectacle.color,
				1.4,
				6,
				4
			)
		end)
	end
end

local function wildlife(at: Vector3, now: number, combat: boolean, fx: WorldRules.Fx)
	if wildlifeAt and now - wildlifeAt < Caps.WildlifeGap then
		return
	end
	local folder = workspace:FindFirstChild(WILDLIFE_FOLDER)
	if not folder then
		return
	end
	for _, model in folder:GetChildren() do
		local behavior = model:GetAttribute("Behavior")
		local def = if typeof(behavior) == "string" then World048.Wildlife[behavior] else nil
		local pivot = if model:IsA("Model") then model:GetPivot().Position else nil
		if
			def
			and pivot
			and (pivot - at).Magnitude <= Caps.WildlifeRadius
			and WorldRules.canBeat(beats, now, combat, fx)
		then
			wildlifeAt = now
			WorldRules.beat(beats, now)
			FeedbackFx.motif(def.motif, pivot + Vector3.new(0, 1, 0), def.color, 0.6, 3, 1.6)
			return
		end
	end
end

local function mystery(at: Vector3, now: number, combat: boolean, fx: WorldRules.Fx)
	for _, marker in CollectionService:GetTagged(STEP_TAG) do
		if
			marker:IsA("BasePart")
			and marker.Transparency < 1 -- visible clue only; a hidden step is never hinted
			and (marker.Position - at).Magnitude <= Caps.MysteryRadius
			and (cueAt[marker] == nil or now - (cueAt[marker] :: number) >= Caps.MomentCooldown)
			and WorldRules.canBeat(beats, now, combat, fx)
		then
			cueAt[marker] = now
			WorldRules.beat(beats, now)
			FeedbackFx.motif(
				"Leaves",
				marker.Position + Vector3.new(0, 1, 0),
				Color3.fromRGB(200, 190, 150),
				0.5,
				3,
				1.6
			)
			return
		end
	end
end

local function closeCard()
	cardSerial += 1
	if card then
		card:Destroy()
		card = nil
	end
end

-- PX03-050 / 090: the discovery card (after the server's saved Atlas entry).
local function onWorldMoment(fact: any)
	if type(fact) ~= "table" or fact.kind ~= "Discovery" or typeof(fact.title) ~= "string" then
		return
	end
	closeCard()
	local serial = cardSerial
	local s = textScale()
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):FindFirstChild("WorldMoments")
	if not gui then
		return
	end
	local frame = Instance.new("Frame")
	frame.Name = "DiscoveryCard"
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.new(0.5, 0, 0, 70)
	frame.Size = UDim2.fromOffset(math.floor(340 * s), math.floor(92 * s))
	frame.BackgroundColor3 = Color3.fromRGB(30, 26, 40)
	frame.BackgroundTransparency = 0.15
	frame.BorderSizePixel = 0
	frame.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = frame
	local head = Ui.label(
		frame,
		Text.get("Ui.WorldAmbienceController.Discovered"),
		UDim2.new(1, -20, 0, math.floor(22 * s)),
		UDim2.fromOffset(10, 8),
		math.floor(14 * s),
		Color3.fromRGB(200, 185, 255)
	)
	head.TextXAlignment = Enum.TextXAlignment.Left
	local title = Ui.label(
		frame,
		Text.format("Ui.WorldAmbienceController.Moment", { title = fact.title }),
		UDim2.new(1, -20, 0, math.floor(34 * s)),
		UDim2.fromOffset(10, math.floor(30 * s)),
		math.floor(22 * s),
		TITLE_COLOR
	)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextWrapped = true
	local close = Ui.button(
		frame,
		Text.get("Ui.WorldAmbienceController.Close"),
		UDim2.fromOffset(math.floor(64 * s), math.floor(26 * s)),
		closeCard
	)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -8, 0, 8)
	card = frame
	if typeof(fact.at) == "Vector3" then
		FeedbackFx.motif("Crown", fact.at + Vector3.new(0, 4, 0), TITLE_COLOR, 1.2, 6, 2)
		FeedbackFx.ring(fact.at, 6, TITLE_COLOR, 1.5, 0.5, 0)
	end
	task.delay(Caps.CardSeconds, function()
		if serial == cardSerial then
			closeCard()
		end
	end)
end

local function onWeather()
	local weather = workspace:GetAttribute("Weather")
	local def = if typeof(weather) == "string" then World048.Weather[weather] else nil
	local root = myRoot()
	local fx = FeedbackFx.fx()
	if not def or not root or fx.scale <= 0 or WorldRules.inCombat(lastHurt, lastCast, os.clock()) then
		return
	end
	FeedbackFx.motif(def.motif, around(root.Position), def.color, 1, 6, 2.5)
	Captions.cue(Text.get(`World.Weather.{weather}`))
end

local function watchHealth(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		local last = humanoid.Health
		humanoid.HealthChanged:Connect(function(health: number)
			if health < last then
				lastHurt = os.clock()
			end
			last = health
		end)
	end
end

local function step()
	local root = myRoot()
	if not root then
		return
	end
	local now = os.clock()
	local at = root.Position
	local fx = FeedbackFx.fx()
	local combat = WorldRules.inCombat(lastHurt, lastCast, now)
	local night = WorldRules.isNightHour(Lighting.ClockTime)
	places(at, now, combat, fx)
	vignettes(at, now, combat, fx, night)
	phenomenon(at, now, combat, fx)
	rare(at, now, combat, fx, night)
	wildlife(at, now, combat, fx)
	mystery(at, now, combat, fx)
end

function WorldAmbienceController:Init(registry)
	SettingsController = registry.SettingsController
end

function WorldAmbienceController:Start()
	if not FeatureFlags.isEnabled("World048") then
		return -- flag off: no ambience, no card
	end
	SettingsController:Watch(function(all: { [string]: any })
		prefs = all
		FeedbackFx.setPrefs(all)
	end)
	place = WorldRules.placeKey(PlaceInfo.kind(), PlaceInfo.mapId(), PlaceInfo.neighborhoodId())
	if PlaceInfo.kind() == "Map" then
		layoutName = WorldRules.layoutOf(PlaceInfo.mapId())
		local module = layoutName and Shared.Config.Layouts:FindFirstChild(layoutName)
		if module and module:IsA("ModuleScript") then
			layout = require(module) :: any
		end
	end
	nextPhenomenon = os.clock() + Caps.PhenomenonMin
	local gui = Ui.screen("WorldMoments", 22)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	Net.get("WorldMoment").OnClientEvent:Connect(onWorldMoment)
	Net.get("SpellCast").OnClientEvent:Connect(function(caster: any)
		if caster == Players.LocalPlayer then
			lastCast = os.clock()
		end
	end)
	workspace:GetAttributeChangedSignal("Weather"):Connect(onWeather)
	local player = Players.LocalPlayer
	player.CharacterAdded:Connect(watchHealth)
	if player.Character then
		task.spawn(watchHealth, player.Character)
	end
	task.spawn(function()
		while true do
			task.wait(1)
			step()
		end
	end)
end

return WorldAmbienceController
