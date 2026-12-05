--!strict
-- 0.48 WP05 magical world, server side (World048; docs/audits/0.48/WORLD.md).
-- Owns nothing. It only:
--   * tags cosmetic decorations WorldReactive (attribute React) and places
--     small non-colliding greybox props: existing Tavern builder parts by name
--     (Config/World048.TavernTags; never a Station), an experiment rack beside
--     every PracticeDummy stand (PX03-040), the 46 vignette props beside their
--     real catalog anchors (Config/WorldMoments048, tag WorldVignette) and the
--     Hollowmere roadside decorations (Config/World048.Roadside, PX05-33);
--   * forwards two presentation facts (remote WorldMoment):
--       Fixture   after FixtureService:OnUsed (a valid utility-magic use),
--                 to players within Caps.FixtureRadius;
--       Discovery after AchievementService:OnDiscovered (a new Atlas entry,
--                 already saved and announced by its owner), to that player.
-- Every prop is Anchored with CanCollide / CanQuery / CanTouch false: it
-- never blocks a path, a spell, a prompt or a line of sight, and it is never
-- a container, fixture, destructible, door or station. Nothing here grants,
-- unlocks, opens or reveals anything.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local WorldRules = require(Shared.Util.WorldRules)
local World048 = require(Shared.Config.World048)
local Moments = require(Shared.Config.WorldMoments048)
local Secrets = require(Shared.Config.Secrets)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Build = require(Util.Build)
local Journal = require(Util.AuthoredJournal)

local WorldMomentService = {}

local WorldMoment = Net.get("WorldMoment")
local FixtureService: any
local AchievementService: any
local folder: Folder? = nil
local placed: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function root(): Folder
	if folder and folder.Parent then
		return folder
	end
	local f = Instance.new("Folder")
	f.Name = "WorldDecor048"
	f.Parent = workspace
	folder = f
	return f
end

-- A cosmetic greybox prop: anchored, never collides, never blocks a query.
local function prop(name: string, size: Vector3, at: Vector3, color: Color3, shape: string?): BasePart
	local part = Build.part(root(), name, size, CFrame.new(at), color)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	if shape == "Ball" then
		part.Shape = Enum.PartType.Ball
	elseif shape == "Cylinder" then
		part.Shape = Enum.PartType.Cylinder
	end
	return part
end

local function react(part: BasePart, kind: string)
	part:SetAttribute("React", kind)
	CollectionService:AddTag(part, MapTags.WorldReactive)
end

local function isConsequential(part: Instance): boolean
	return part:GetAttribute("Station") ~= nil
		or CollectionService:HasTag(part, MapTags.MagicFixture)
		or CollectionService:HasTag(part, MapTags.Container)
		or CollectionService:HasTag(part, MapTags.Destructible)
end

local function tagTavern()
	local tavern = workspace:FindFirstChild("Tavern")
	if not tavern then
		return
	end
	for _, part in tavern:GetDescendants() do
		local kind = World048.TavernTags[part.Name]
		if kind and part:IsA("BasePart") and not isConsequential(part) then
			react(part, kind)
		end
	end
end

local function rack(stand: Instance)
	if placed[stand] or not stand:IsA("BasePart") or not stand:IsDescendantOf(workspace) then
		return
	end
	placed[stand] = true
	local base = stand.Position - Vector3.new(0, stand.Size.Y / 2, 0)
	for _, def in World048.ExperimentRack do
		local at = base + def.offset + Vector3.new(0, def.size.Y / 2, 0)
		local part = prop(`Experiment.{def.name}`, def.size, at, def.color, def.shape)
		react(part, def.react)
	end
end

local function vignette(anchor: Instance)
	if placed[anchor] or not anchor:IsA("BasePart") or not anchor:IsDescendantOf(workspace) then
		return
	end
	local id = anchor:GetAttribute("Anchor")
	local moment = if typeof(id) == "string" then Moments.ByAnchor[id] else nil
	if not moment then
		return
	end
	placed[anchor] = true
	local at = anchor.Position + World048.Caps.PropOffset + Vector3.new(0, moment.size.Y / 2, 0)
	local part = prop(`Vignette.{moment.id}`, moment.size, at, moment.color, moment.shape)
	part:SetAttribute("MomentId", moment.id)
	CollectionService:AddTag(part, MapTags.WorldVignette)
	if moment.react then
		react(part, moment.react)
	end
end

local function roadside()
	if PlaceInfo.kind() ~= "Map" then
		return
	end
	local layout = WorldRules.layoutOf(PlaceInfo.mapId())
	local names = if layout then World048.LayoutTags[layout] else nil
	if names then
		for _, part in workspace:GetDescendants() do
			local kind = names[part.Name]
			if kind and part:IsA("BasePart") and not isConsequential(part) then
				react(part, kind)
			end
		end
	end
	for _, def in World048.Roadside do
		local kind = World048.RoadsideKinds[def.kind]
		if def.layout == layout and kind then
			local part = prop(
				`Roadside.{def.id}`,
				kind.size,
				def.at + Vector3.new(0, kind.size.Y / 2, 0),
				kind.color,
				kind.shape
			)
			part:SetAttribute("RoadsideId", def.id)
			react(part, kind.react)
		end
	end
end

local function rootOf(player: Player): BasePart?
	local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

local function onFixtureUsed(_player: Player, kind: string, part: BasePart)
	if not World048.FixtureLooks[kind] then
		return
	end
	for _, other in Players:GetPlayers() do
		local r = rootOf(other)
		if r and (r.Position - part.Position).Magnitude <= World048.Caps.FixtureRadius then
			WorldMoment:FireClient(other, { kind = "Fixture", fixture = kind, part = part })
		end
	end
end

local function onDiscovered(player: Player, id: string)
	local legacy = Secrets.ById[id]
	local title = if legacy then legacy.displayName else Journal.Sites[id] or Journal.Secrets[id]
	local r = rootOf(player)
	WorldMoment:FireClient(player, { kind = "Discovery", id = id, title = title, at = if r then r.Position else nil })
end

function WorldMomentService:Init(registry)
	FixtureService = registry.FixtureService
	AchievementService = registry.AchievementService
end

function WorldMomentService:Start()
	if not FeatureFlags.isEnabled("World048") then
		return -- flag off: nothing tagged, placed or sent
	end
	tagTavern()
	for _, stand in CollectionService:GetTagged(MapTags.PracticeDummy) do
		rack(stand)
	end
	CollectionService:GetInstanceAddedSignal(MapTags.PracticeDummy):Connect(rack)
	for _, anchor in CollectionService:GetTagged(MapTags.Anchor) do
		vignette(anchor)
	end
	CollectionService:GetInstanceAddedSignal(MapTags.Anchor):Connect(vignette)
	roadside()
	FixtureService:OnUsed(onFixtureUsed)
	AchievementService:OnDiscovered(onDiscovered)
end

return WorldMomentService
