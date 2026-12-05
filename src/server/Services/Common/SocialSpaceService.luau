--!strict
-- 0.48 WP10 social spaces (Social048; docs/audits/0.48/SOCIAL.md). Owns no
-- data. Two presentation features:
--   * PX03-093 / PX03-094 wizard emotes and harmless magic play:
--     RequestMagicPlay(playId, targetUserId?) with an id from
--     Config/Social048.Plays. Hubs only (Tavern / Neighborhood), never on an
--     expedition. A targeted play needs the target close by and their Emotes
--     privacy (SocialService:Allows: privacy + blocks). Each viewer whose
--     Emotes setting allows the actor sees it (the 0.46 EmoteShown rule).
--     Cosmetic only: no health, status, movement, item or permission change.
--     -> MagicPlay({ userId, play, target? })
--   * PX07-11 / PX07-12 Tavern meeting points: flat, non-colliding greybox
--     rugs with a name sign beside existing Tavern parts (Hearth, Map Board,
--     training dummy). Never a Station, never in a prompt's way (CanQuery /
--     CanCollide / CanTouch off). Final art 0.5.
-- No standalone minigame, score, reward or spectating is built here (GDE-M03,
-- PX07-13 revoked scope).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local MapTags = require(Shared.Util.MapTags)
local Config = require(Shared.Config.Social048)
local SocialRules = require(Shared.Util.SocialRules048)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local Build = require(Util.Build)

local SocialSpaceService = {}

local SocialService: any
local RaidService: any

local Notify = Net.get("Notify")
local Shown = Net.get("MagicPlay")
local canPlay = RateLimit.new(Config.PlayCooldown)

local function enabled(): boolean
	return FeatureFlags.isEnabled("Social048")
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function onPlay(player: Player, playId: unknown, targetUserId: unknown)
	if typeof(playId) ~= "string" or #(playId :: string) > 32 then
		return
	end
	if
		targetUserId ~= nil
		and (typeof(targetUserId) ~= "number" or targetUserId ~= targetUserId or (targetUserId :: number) % 1 ~= 0)
	then
		return
	end
	if not canPlay(player) or not enabled() then
		return
	end
	local target = if targetUserId then Players:GetPlayerByUserId(targetUserId :: number) else nil
	if targetUserId and (not target or target == player) then
		return
	end
	local distance: number? = nil
	if target then
		local a, b = rootOf(player), rootOf(target)
		distance = if a and b then (a.Position - b.Position).Magnitude else nil
	end
	local targetAllowed = target == nil or SocialService:Allows(player, target :: Player, "Emotes")
	local ok, reason = SocialRules.playAllowed(
		playId :: string,
		PlaceInfo.kind(),
		RaidService:IsInRun(player),
		target ~= nil,
		targetAllowed,
		distance
	)
	if not ok then
		if reason ~= "Unknown" then
			Notify:FireClient(
				player,
				Text.get(`Social.Play.{reason}`),
				"info",
				{ priority = "action", key = "social:play" }
			)
		end
		return
	end
	local fact = { userId = player.UserId, play = playId, target = if target then target.UserId else nil }
	for _, viewer in Players:GetPlayers() do
		if viewer == player or viewer == target or SocialService:Allows(player, viewer, "Emotes") then
			Shown:FireClient(viewer, fact)
		end
	end
end

-- Builds the Tavern meeting points beside the named builder parts (exposed for tests).
function SocialSpaceService.buildMeetingPoints(root: Instance?): { BasePart }
	local built: { BasePart } = {}
	if not root then
		return built
	end
	for _, point in Config.MeetingPoints do
		local anchor = root:FindFirstChild(point.anchor, true)
		if anchor and anchor:IsA("BasePart") and not root:FindFirstChild(`MeetingPoint_{point.id}`, true) then
			local floor = anchor.Position.Y - anchor.Size.Y / 2
			local at = Vector3.new(anchor.Position.X, floor + 0.05, anchor.Position.Z) + point.offset
			local rug = Build.part(
				root,
				`MeetingPoint_{point.id}`,
				Vector3.new(0.1, point.radius * 2, point.radius * 2),
				CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90)),
				Color3.fromRGB(120, 60, 90),
				Enum.Material.Fabric
			)
			rug.Shape = Enum.PartType.Cylinder
			rug.CanCollide = false
			rug.CanQuery = false
			rug.CanTouch = false
			rug.CastShadow = false
			rug:SetAttribute("MeetingPoint", point.id)
			local sign = Instance.new("BillboardGui")
			sign.Name = "MeetingSign"
			sign.Size = UDim2.fromOffset(180, 26)
			sign.StudsOffsetWorldSpace = Vector3.new(0, 7, 0)
			sign.MaxDistance = 60
			sign.AlwaysOnTop = false
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.TextScaled = true
			label.Font = Enum.Font.GothamBold
			label.TextColor3 = Color3.fromRGB(255, 225, 170)
			label.TextStrokeTransparency = 0.4
			label.Text = Text.get(`Social.Meet.{point.id}`)
			label.Parent = sign
			sign.Parent = rug
			table.insert(built, rug)
		end
	end
	return built
end

-- The Tavern root the builder made (the part named Hearth lives in it).
local function tavernRoot(): Instance?
	for _, part in CollectionService:GetTagged(MapTags.Station) do
		local model = part:FindFirstAncestorWhichIsA("Model")
		if model and model:FindFirstChild("Hearth", true) then
			return model
		end
	end
	local hearth = workspace:FindFirstChild("Hearth", true)
	return hearth and hearth.Parent
end

function SocialSpaceService:Init(registry)
	SocialService = registry.SocialService
	RaidService = registry.RaidService
end

function SocialSpaceService:Start()
	Net.get("RequestMagicPlay").OnServerEvent:Connect(onPlay)
	if enabled() and PlaceInfo.kind() == "Tavern" then
		-- once TavernBuilderService (or a hand-built Tavern) has the Hearth in place
		task.spawn(function()
			for _ = 1, 40 do
				local found, root = pcall(tavernRoot)
				if found and root then
					SocialSpaceService.buildMeetingPoints(root)
					return
				end
				task.wait(0.5)
			end
		end)
	end
end

return SocialSpaceService
