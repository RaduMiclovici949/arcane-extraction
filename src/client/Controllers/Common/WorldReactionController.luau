--!strict
-- 0.48 WP05 reactive magical world, client presentation (World048).
-- Everything is local and cosmetic: no request is sent, no server part is
-- moved, resized or made (non-)collidable. A levitating or wobbling
-- decoration is a local non-colliding copy; the real part only hides
-- locally (LocalTransparencyModifier) while the copy moves.
--   * Spells (PX03-031..036, 038): a decoration tagged WorldReactive whose
--     React kind matches the spell's element (Config/World048.Reactions)
--     reacts near the server's SpellEnded end point or SpellFx burst: ignite,
--     freeze, spark, levitate, illuminate, clean. Per-decoration cooldown and
--     a cap on decorations reacting at once (WorldRules.canReact).
--   * Utility magic (PX03-032..039, 044, 045): the server's WorldMoment
--     Fixture fact (a valid FixtureService use) draws its look; the
--     replicated fixture state draws the reveal (Levitate Solved, Restore
--     whole again, Ground discharged).
--   * Doors greet on approach (PX03-037); Tavern objects animate now and then
--     (PX03-081); shop and craft displays shimmer (PX03-084); Chime
--     architecture rings when a world event starts or the eclipse opens
--     (PX03-085); lanterns glow through the night (PX03-048).
-- Effect intensity / Reduced motion / photosensitivity follow FeedbackFx
-- (Feedback lane): Minimal = no decoration, Reduced motion = nothing moves.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Net)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local Text = require(Shared.Util.Text)
local World048 = require(Shared.Config.World048)
local WorldRules = require(Shared.Util.WorldRules)
local FeedbackRules = require(Shared.Util.FeedbackRules)
local Util = script.Parent.Parent.Parent.Util
local FeedbackFx = require(Util.FeedbackFx)
local Captions = require(Util.Captions)
local WorldProps = require(Util.WorldProps)

local WorldReactionController = {}

local SettingsController: any
local Caps = World048.Caps
local DISPLAYS = { Shop = true, Appraiser = true, Workbench = true, HomeShop = true, MarketDesk = true }

local reacting = WorldRules.newReacting()
local ids: { [Instance]: string } = setmetatable({}, { __mode = "k" }) :: any
local nextId = 0
local casts: { [string]: { spell: string, at: number } } = {}
local doorAt: { [string]: number } = {}
local displayAt: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any
local nightLights: { [Instance]: PointLight } = setmetatable({}, { __mode = "k" }) :: any
local lastHurt: number? = nil
local lastCast: number? = nil

local function idOf(part: Instance): string
	local id = ids[part]
	if not id then
		nextId += 1
		id = tostring(nextId)
		ids[part] = id
	end
	return id
end

local function myRoot(): BasePart?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function decorList(): { WorldRules.Decor }
	local out: { WorldRules.Decor } = {}
	for _, part in CollectionService:GetTagged(MapTags.WorldReactive) do
		local kind = part:GetAttribute("React")
		if part:IsA("BasePart") and typeof(kind) == "string" and part:IsDescendantOf(workspace) then
			table.insert(out, { key = idOf(part), react = kind, at = part.Position })
		end
	end
	return out
end

local function partById(key: string): BasePart?
	for part, id in ids do
		if id == key and part:IsA("BasePart") then
			return part
		end
	end
	return nil
end

local function react(part: BasePart, kind: string)
	local def = World048.Reactions[kind]
	local now = os.clock()
	local key = idOf(part)
	if not def or not WorldRules.canReact(reacting, key, now) then
		return
	end
	local fx = FeedbackFx.fx()
	reacting.at[key] = now
	reacting.active += 1
	FeedbackFx.motif(def.motif, part.Position + Vector3.new(0, part.Size.Y / 2 + 0.6, 0), def.color, 0.8, 4, 1.2)
	local light: PointLight? = nil
	if def.light and fx.scale > 0 then
		local l = Instance.new("PointLight")
		l.Name = "WorldReactLight"
		l.Color, l.Range, l.Brightness = def.color, 12, if fx.safe then 1 else 2
		l.Parent = part
		light = l
	end
	local original = part.Color
	if def.tint then
		part.Color = def.tint -- local only (client-side property change on a server part)
	end
	if fx.motion and (def.lift or kind == "Animate" or kind == "Door") then
		local lift = def.lift or 0.4
		local twist = if kind == "Animate" then CFrame.Angles(0, 0, math.rad(8)) else CFrame.identity
		WorldProps.ghostMove(part, part.CFrame * CFrame.new(0, lift, 0) * twist, math.min(def.seconds, 3))
	end
	task.delay(def.seconds, function()
		reacting.active = math.max(0, reacting.active - 1)
		if light then
			light:Destroy()
		end
		if def.tint and part.Color == def.tint then
			part.Color = original
		end
	end)
end

local function elementOf(spellId: any): string?
	local look = FeedbackRules.spell(spellId)
	return if look then look.school else nil
end

local function wake(element: string?, point: Vector3, radius: number?)
	if not element then
		return
	end
	for _, d in WorldRules.targets(decorList(), element, point, radius) do
		local part = partById(d.key)
		if part then
			react(part, d.react)
		end
	end
end

local function onSpellCast(caster: any, spellId: any, _origin: any, _dir: any, seq: any)
	if typeof(caster) ~= "Instance" or typeof(spellId) ~= "string" then
		return
	end
	local now = os.clock()
	casts[`{(caster :: Player).UserId}:{seq}`] = { spell = spellId, at = now }
	if caster == Players.LocalPlayer then
		lastCast = now
	end
	for key, entry in casts do
		if now - entry.at > 15 then
			casts[key] = nil
		end
	end
end

local function onSpellEnded(caster: any, seq: any, endPoint: any)
	if typeof(caster) ~= "Instance" or typeof(endPoint) ~= "Vector3" then
		return
	end
	local entry = casts[`{(caster :: Player).UserId}:{seq}`]
	if entry then
		wake(elementOf(entry.spell), endPoint, nil)
	end
end

local function onSpellFx(spellId: any, kind: any, data: any)
	if kind == "Burst" and type(data) == "table" and typeof(data.position) == "Vector3" then
		local radius = if type(data.radius) == "number" then data.radius else 4
		wake(elementOf(spellId), data.position, radius)
	end
end

-- Utility magic: the server's fact after a valid use.
local function onWorldMoment(fact: any)
	if type(fact) ~= "table" or fact.kind ~= "Fixture" then
		return
	end
	local look = World048.FixtureLooks[fact.fixture]
	local part = fact.part
	if not look or typeof(part) ~= "Instance" or not part:IsA("BasePart") then
		return
	end
	FeedbackFx.motif(look.motif, part.Position + Vector3.new(0, part.Size.Y / 2 + 0.8, 0), look.color, 1, 5, 1.4)
	Captions.cue(Text.get(`World.Fixture.{fact.fixture}`))
end

-- Reveal moments from replicated fixture state (PX03-044 / 045).
local function reveal(part: BasePart, kind: string, captionKey: string)
	local look = World048.FixtureLooks[kind]
	if look and look.done then
		FeedbackFx.motif(look.done, part.Position + Vector3.new(0, 1, 0), look.color, 1.2, 6, 1.8)
		FeedbackFx.ring(part.Position, 6, look.color, 1.5, 0.5, 0)
		Captions.cue(Text.get(captionKey))
	end
end

local function watchFixture(part: Instance)
	if not part:IsA("BasePart") then
		return
	end
	local kind = part:GetAttribute("Fixture")
	if kind == "Restore" then
		part:GetAttributeChangedSignal("Broken"):Connect(function()
			if part:GetAttribute("Broken") == false then
				reveal(part, "Restore", "World.Reveal.Repaired")
			end
		end)
	elseif kind == "Ground" then
		part:GetAttributeChangedSignal("Charged"):Connect(function()
			if part:GetAttribute("Charged") == false and (part:GetAttribute("Grounded") or 0) == 0 then
				reveal(part, "Ground", "World.Reveal.Grounded")
			end
		end)
	elseif kind == "Levitate" then
		local model = part.Parent
		if model and model:IsA("Model") then
			model:GetAttributeChangedSignal("Solved"):Connect(function()
				if model:GetAttribute("Solved") == true then
					reveal(part, "Levitate", "World.Reveal.Solved")
				end
			end)
		end
	end
end

local function near(part: BasePart, at: Vector3, radius: number): boolean
	return (part.Position - at).Magnitude <= radius
end

local function step(now: number)
	local root = myRoot()
	if not root then
		return
	end
	local at = root.Position
	local fx = FeedbackFx.fx()
	local combat = WorldRules.inCombat(lastHurt, lastCast, now)
	local night = WorldRules.isNightHour(Lighting.ClockTime)
	for _, part in CollectionService:GetTagged(MapTags.WorldReactive) do
		if not part:IsA("BasePart") or not part:IsDescendantOf(workspace) then
			continue
		end
		local kind = part:GetAttribute("React")
		if kind == "Door" and near(part, at, Caps.DoorRadius) then
			local key = idOf(part)
			if doorAt[key] == nil or now - doorAt[key] >= Caps.DoorCooldown then
				doorAt[key] = now
				react(part, "Door")
				local line = if (tonumber(key) or 0) % 2 == 0 then "World.Door.Greet1" else "World.Door.Greet2"
				FeedbackFx.text(part.Position, Text.get(line), Color3.fromRGB(255, 225, 170), 2.5, 16)
			end
		elseif kind == "Ignite" then
			-- PX03-048: lanterns glow through the night (local light, nearby only)
			local want = night and fx.scale > 0 and near(part, at, 120)
			local light = nightLights[part]
			if want and not light then
				local l = Instance.new("PointLight")
				l.Name = "WorldNightLight"
				l.Color, l.Range, l.Brightness = Color3.fromRGB(255, 200, 130), 10, 1
				l.Parent = part
				nightLights[part] = l
			elseif not want and light then
				light:Destroy()
				nightLights[part] = nil
			end
		end
	end
	if combat then
		return
	end
	-- PX03-084 enchanted displays (station positions only; the station is untouched)
	for _, station in CollectionService:GetTagged(MapTags.Station) do
		if
			station:IsA("BasePart")
			and DISPLAYS[station:GetAttribute("Station") :: any]
			and near(station, at, Caps.DisplayRadius)
		then
			local last = displayAt[station]
			if last == nil or now - last >= Caps.DisplayCooldown then
				displayAt[station] = now
				FeedbackFx.motif(
					"Sparkle",
					station.Position + Vector3.new(0, station.Size.Y / 2 + 1, 0),
					Color3.fromRGB(255, 225, 140),
					0.7,
					3,
					1.4
				)
			end
		end
	end
end

local nextAnimate = 0
local function animate(now: number)
	if now < nextAnimate then
		return
	end
	nextAnimate = now + math.random(Caps.AnimateMin, Caps.AnimateMax)
	local root = myRoot()
	if not root or WorldRules.inCombat(lastHurt, lastCast, now) then
		return
	end
	local choices: { BasePart } = {}
	for _, part in CollectionService:GetTagged(MapTags.WorldReactive) do
		if part:IsA("BasePart") and part:GetAttribute("React") == "Animate" and near(part, root.Position, 40) then
			table.insert(choices, part)
		end
	end
	if #choices > 0 then
		react(choices[math.random(1, #choices)], "Animate")
	end
end

local function onArchitecture()
	local root = myRoot()
	if not root then
		return
	end
	for _, part in CollectionService:GetTagged(MapTags.WorldReactive) do
		if part:IsA("BasePart") and part:GetAttribute("React") == "Chime" and near(part, root.Position, 300) then
			react(part, "Chime")
		end
	end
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

function WorldReactionController:Init(registry)
	SettingsController = registry.SettingsController
end

function WorldReactionController:Start()
	if not FeatureFlags.isEnabled("World048") then
		return -- flag off: no reactions
	end
	SettingsController:Watch(function(all: { [string]: any })
		FeedbackFx.setPrefs(all)
	end)
	Net.get("SpellCast").OnClientEvent:Connect(onSpellCast)
	Net.get("SpellEnded").OnClientEvent:Connect(onSpellEnded)
	Net.get("SpellFx").OnClientEvent:Connect(onSpellFx)
	Net.get("WorldMoment").OnClientEvent:Connect(onWorldMoment)
	for _, part in CollectionService:GetTagged(MapTags.MagicFixture) do
		watchFixture(part)
	end
	CollectionService:GetInstanceAddedSignal(MapTags.MagicFixture):Connect(watchFixture)
	workspace:GetAttributeChangedSignal("ActiveEvent"):Connect(function()
		if workspace:GetAttribute("ActiveEvent") ~= nil then
			onArchitecture()
		end
	end)
	workspace:GetAttributeChangedSignal("EclipseOpen"):Connect(function()
		if workspace:GetAttribute("EclipseOpen") == true then
			onArchitecture()
		end
	end)
	local player = Players.LocalPlayer
	player.CharacterAdded:Connect(watchHealth)
	if player.Character then
		task.spawn(watchHealth, player.Character)
	end
	task.spawn(function()
		while true do
			task.wait(0.5)
			local now = os.clock()
			step(now)
			animate(now)
		end
	end)
end

return WorldReactionController
