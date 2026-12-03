--!strict
-- Owner of the save's `Estate` (0.46 WP11). Neighborhood only.
--   M8.14 / CAT.nb.4  opt-in estate showcase + visitor recommendations, with
--     no player-typed text anywhere (fixed facts and fixed actions only):
--     RequestShowcase(on)            list / unlist your estate (Util/ShowcaseStore,
--                                    read by the property directory everywhere)
--     RequestRecommend(ownerUserId)  once a day per estate, near its lot, owner here
--   QOL.62 / CAT.nb.2  permission previews and visiting controls:
--     RequestVisitPreview(ownerUserId) -> VisitPreview({ ownerUserId, name, preview,
--       modes? (owner: what each mode would allow), visitors? (owner: who's on the lot) })
--     RequestVisitorControl("Eject") the owner sends visitors on the lot back to the square
--     (the visit mode itself is PropertyService's RequestVisitPrivacy)
--   CAT.nb.1 / WS.18  Community Hall noticeboard + community activity:
--     RequestCommunity("Board" | "HandIn") -> CommunitySnapshot({ neighborhood, notices,
--       activity, progress, goal, handInsLeft, showcase })
--   Post(kind, args)  other services add a fixed-template notice (Config/Community).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage.Shared
local Community = require(Shared.Config.Community)
local Text = require(Shared.Util.Text)
local Houses = require(Shared.Config.Houses)
local EstateRules = require(Shared.Util.EstateRules)
local Relocation = require(Shared.Util.Relocation)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local Clock = require(Util.Clock)
local MovementGuard = require(Util.MovementGuard)
local ShowcaseStore = require(Util.ShowcaseStore)
local Friends = require(Util.Friends)

local EstateService = {}

local DataService: any
local HouseService: any
local InventoryService: any

local Notify = Net.get("Notify")
local VisitPreview = Net.get("VisitPreview")
local CommunitySnapshot = Net.get("CommunitySnapshot")
local canRequest = RateLimit.new(0.5)
local canRecommend = RateLimit.new(2)

local RECOMMEND_RANGE = 90 -- studs from the owner's lot center

local notices: { string } = {} -- newest first, server session
local progress = 0 -- community activity hand-ins in this server today
local progressDay = -1

local function siteId(): string
	return PlaceInfo.neighborhoodId() or "H.HOME"
end

local function activity(): Community.Activity?
	return Community.Activities[siteId()]
end

function EstateService:Post(kind: string, args: { string | number })
	local text = EstateRules.notice(kind, args)
	if not text then
		return
	end
	table.insert(notices, 1, text)
	while #notices > Community.NoticeLimit do
		table.remove(notices)
	end
end

local function estateOf(player: Player): any
	local data = DataService:GetData(player)
	return data and data.Estate
end

function EstateService:Describe(player: Player): { showcase: boolean, recommends: number, handInsLeft: number }?
	local estate = estateOf(player)
	if not estate then
		return nil
	end
	local act = activity()
	return {
		showcase = estate.Showcase,
		recommends = estate.Recommends,
		handInsLeft = if act then EstateRules.handInsLeft(estate.Community, act, EstateRules.day(Clock.now())) else 0,
	}
end

-- The directory row of a showcased estate (fixed facts only).
local function rowOf(player: Player): EstateRules.DirectoryRow?
	local data = DataService:GetData(player)
	if not data or not data.Estate or not data.Estate.Showcase or data.House.Tier <= 0 then
		return nil
	end
	local businesses = 0
	for _ in data.Businesses and data.Businesses.Owned or {} do
		businesses += 1
	end
	local house = Houses.Tiers[data.House.Tier]
	return {
		userId = player.UserId,
		name = player.DisplayName,
		neighborhood = Relocation.current(data).id,
		house = if house then house.displayName else "House",
		interior = EstateRules.themeOf(data.House.Theme, "Interior").displayName,
		exterior = EstateRules.themeOf(data.House.Theme, "Exterior").displayName,
		recommends = data.Estate.Recommends,
		pieces = #(data.House.Decor or {}),
		businesses = businesses,
		visits = if data.Property then data.Property.Visits else "Private",
		server = game.JobId,
	}
end

local function publish(player: Player)
	local row = rowOf(player)
	if row then
		task.spawn(ShowcaseStore.put, row)
	else
		task.spawn(ShowcaseStore.remove, player.UserId)
	end
end
EstateService.Publish = publish

local function onShowcase(player: Player, on: unknown)
	if typeof(on) ~= "boolean" or not canRequest(player) then
		return
	end
	local data = DataService:GetData(player)
	if not data or not data.Estate then
		return
	end
	if on and data.House.Tier <= 0 then
		Notify:FireClient(player, Text.get("Estate.BuyAHouseBefore"), "bad")
		return
	end
	data.Estate.Showcase = on :: boolean
	publish(player)
	if on then
		local house = Houses.Tiers[data.House.Tier]
		EstateService:Post("Showcase", { player.DisplayName, if house then house.displayName else "home" })
	end
	Notify:FireClient(
		player,
		if on then Text.get("Estate.YourEstateIsIn") else Text.get("Estate.YourEstateLeftThe"),
		"info"
	)
	HouseService:PushSnapshot(player)
end

local function nearLot(visitor: Player, owner: Player): boolean
	local plot = HouseService:GetPlot(owner)
	return plot ~= nil and MovementGuard.withinRange(visitor, plot.Position, RECOMMEND_RANGE)
end

local function onRecommend(player: Player, ownerId: unknown)
	if typeof(ownerId) ~= "number" or ownerId ~= ownerId or not canRecommend(player) then
		return
	end
	local owner = Players:GetPlayerByUserId(ownerId :: number)
	local mine = estateOf(player)
	local theirs = owner and estateOf(owner)
	if not owner or not mine or not theirs then
		Notify:FireClient(player, Text.get("Estate.ThatEstatesOwnerIsnt"), "bad")
		return
	end
	local day = EstateRules.day(Clock.now())
	EstateRules.pruneRecommended(mine.Recommended, day)
	local why = EstateRules.canRecommend(mine.Recommended, owner.UserId, day, theirs.Showcase, owner == player)
	if not why and not nearLot(player, owner) then
		why = "Visit the estate first (walk to its lot)."
	end
	if why then
		Notify:FireClient(player, why, "bad")
		return
	end
	mine.Recommended[tostring(owner.UserId)] = day
	theirs.Recommends += 1
	EstateService:Post("Recommended", { owner.DisplayName, theirs.Recommends })
	Notify:FireClient(player, Text.format("Estate.YouRecommendedSEstate", { DisplayName = owner.DisplayName }), "good")
	Notify:FireClient(owner, Text.get("Estate.AVisitorRecommendedYour"), "good")
	publish(owner)
	HouseService:PushSnapshot(owner)
end

-- Players (not the owner) standing on the owner's lot.
local function visitorsOf(owner: Player): { Player }
	local plot = HouseService:GetPlot(owner)
	local list: { Player } = {}
	if not plot then
		return list
	end
	for _, other in Players:GetPlayers() do
		local root = other.Character and other.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if other ~= owner and root then
			local localPos = plot.CFrame:PointToObjectSpace(root.Position)
			if math.abs(localPos.X) <= plot.Size.X / 2 and math.abs(localPos.Z) <= plot.Size.Z / 2 then
				table.insert(list, other)
			end
		end
	end
	return list
end

local function relationOf(visitor: Player, owner: Player): EstateRules.Relation
	if visitor == owner then
		return "Owner"
	end
	return if Friends.are(visitor, owner.UserId) then "Friend" else "Other"
end
EstateService.RelationOf = relationOf

local function onVisitPreview(player: Player, ownerId: unknown)
	if typeof(ownerId) ~= "number" or ownerId ~= ownerId or not canRequest(player) then
		return
	end
	local owner = Players:GetPlayerByUserId(ownerId :: number)
	local data = owner and DataService:GetData(owner)
	local mode: EstateRules.VisitMode = if data
			and data.Property
			and EstateRules.validMode(data.Property.Visits)
		then data.Property.Visits
		else "Private"
	local preview = EstateRules.visitPreview(
		mode,
		if owner then relationOf(player, owner) else "Other",
		owner ~= nil and data ~= nil
	)
	if not FeatureFlags.isEnabled("Property") and preview.can.look then
		preview.canEnter = false
		preview.reason = "House visits are not open in this build."
		table.insert(preview.lines, preview.reason :: string)
	end
	local reply: { [string]: any } = {
		ownerUserId = ownerId,
		name = if owner then owner.DisplayName else "Unknown",
		preview = preview,
	}
	if owner == player then
		-- Granting preview: what each mode would let a friend / anyone else do
		local modes = {}
		for _, m in EstateRules.VisitModes do
			modes[m] = {
				friend = EstateRules.visitPreview(m :: EstateRules.VisitMode, "Friend", true).canEnter,
				other = EstateRules.visitPreview(m :: EstateRules.VisitMode, "Other", true).canEnter,
			}
		end
		reply.modes = modes
		local names = {}
		for _, visitor in visitorsOf(player) do
			table.insert(names, visitor.DisplayName)
		end
		reply.visitors = names
	end
	VisitPreview:FireClient(player, reply)
end

local function squarePosition(): Vector3
	local spawn = workspace:FindFirstChild("NeighborhoodSpawn", true)
	if spawn and spawn:IsA("BasePart") then
		return spawn.Position + Vector3.new(0, 4, 0)
	end
	for _, part in CollectionService:GetTagged(MapTags.Station) do
		if part:IsA("BasePart") then
			return part.Position + Vector3.new(0, 4, 6)
		end
	end
	return Vector3.new(0, 6, 0)
end

local function onVisitorControl(player: Player, action: unknown)
	if action ~= "Eject" or not canRequest(player) or not estateOf(player) then
		return
	end
	local sent = 0
	for _, visitor in visitorsOf(player) do
		local root = visitor.Character and visitor.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local destination = squarePosition()
			MovementGuard.teleported(visitor, destination)
			root.CFrame = CFrame.new(destination)
			Notify:FireClient(
				visitor,
				Text.format("Estate.ClosedTheirEstateTo", { DisplayName = player.DisplayName }),
				"info"
			)
			sent += 1
		end
	end
	Notify:FireClient(player, Text.format("Estate.VisitorSSentBack", { sent = sent }), "info")
end

local function sendCommunity(player: Player)
	local estate = estateOf(player)
	local act = activity()
	local day = EstateRules.day(Clock.now())
	if progressDay ~= day then
		progressDay, progress = day, 0
	end
	local showcase = {}
	for _, other in Players:GetPlayers() do
		local row = rowOf(other)
		if row then
			table.insert(showcase, row)
		end
	end
	CommunitySnapshot:FireClient(player, {
		neighborhood = siteId(),
		notices = table.clone(notices),
		activity = act,
		progress = progress,
		goal = if act then act.goal else 0,
		handInsLeft = if act and estate then EstateRules.handInsLeft(estate.Community, act, day) else 0,
		showcase = EstateRules.filterDirectory(showcase, ""),
	})
end

local function onCommunity(player: Player, action: unknown)
	if (action ~= "Board" and action ~= "HandIn") or not canRequest(player) then
		return
	end
	local data = DataService:GetData(player)
	if not data or not data.Estate or data.Run then
		return
	end
	local act = activity()
	if action == "HandIn" and act then
		local day = EstateRules.day(Clock.now())
		local have = InventoryService:GetMaterials(player)[act.material] or 0
		local why = EstateRules.handInBlocked(data.Estate.Community, act, day, have)
		if why then
			Notify:FireClient(player, why, "bad")
		elseif
			InventoryService:Transact(player, {
				reason = `Community:{act.id}`,
				takeMaterials = { [act.material] = act.per },
			})
		then
			local count = EstateRules.recordHandIn(data.Estate.Community, day)
			DataService:AddGold(player, act.gold)
			if progressDay ~= day then
				progressDay, progress = day, 0
			end
			progress += 1
			EstateService:Post("Activity", { player.DisplayName, act.displayName, count })
			if progress == act.goal then
				EstateService:Post("Goal", { act.displayName })
			end
			Notify:FireClient(player, Text.format("Estate.ThankYouGold", { gold = act.gold }), "good")
			HouseService:PushSnapshot(player)
		end
	end
	sendCommunity(player)
end

function EstateService:Init(registry)
	DataService = registry.DataService
	HouseService = registry.HouseService
	InventoryService = registry.InventoryService
end

function EstateService:Start()
	Net.get("RequestShowcase").OnServerEvent:Connect(onShowcase)
	Net.get("RequestRecommend").OnServerEvent:Connect(onRecommend)
	Net.get("RequestVisitPreview").OnServerEvent:Connect(onVisitPreview)
	Net.get("RequestVisitorControl").OnServerEvent:Connect(onVisitorControl)
	Net.get("RequestCommunity").OnServerEvent:Connect(onCommunity)
	DataService:OnLoaded(function(player: Player, data: any)
		if data.Estate then
			publish(player)
			EstateService:Post("Home", { player.DisplayName })
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		task.spawn(ShowcaseStore.remove, player.UserId)
	end)
	-- Keep showcased estates listed (store entries expire without a refresh)
	task.spawn(function()
		while true do
			task.wait(Community.ShowcaseRefresh)
			for _, player in Players:GetPlayers() do
				if rowOf(player) then
					publish(player)
				end
			end
		end
	end)
end

return EstateService
