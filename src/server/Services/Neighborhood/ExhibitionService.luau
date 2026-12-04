--!strict
-- 0.47 H02 property exhibition GDE.Exhibit.Property (Social047 flag; rules
-- Util/ExhibitionRules, data Config/Social047.Exhibition). Neighborhood only.
-- Owns no save data and moves no item: the gallery shows the owner's Trophy
-- Gallery displays (DecorService; each stays bound to its UID in the owner's
-- stash), visitors enter only through PropertyService:Visit (the owner's
-- visit mode), and visitors can never store, take or move anything.
--   RequestExhibition(action, userId?, reason?)
--     "Open"            list your gallery (house, Friends / Public visits and
--                       at least one display); per session, default unlisted
--     "Close"           unlist it
--     "List"            -> ExhibitionList({ rows, here = { [userId] = true } })
--     "Visit", userId   walk to a listed gallery in this server
--     "Hide", userId    hide a gallery from your list (this session)
--     "Report", userId, reason   fixed reason code: hides it for you and
--                       counts one report (ReportHide reporters hide it for all)
-- No free text anywhere and no position, server or UID is ever published.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Social = require(Shared.Config.Social047)
local Community = require(Shared.Config.Community)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local Clock = require(Util.Clock)
local Friends = require(Util.Friends)
local ExhibitionRules = require(Util.ExhibitionRules)
local ShowcaseStore = require(Util.ShowcaseStore)

local ExhibitionService = {}

local DataService: any
local DecorService: any
local InventoryService: any
local PropertyService: any
local CommsService: any

local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.5)

ExhibitionService.Listings = ShowcaseStore.open("Exhibitions047", Community.ShowcaseRefresh * 2)
ExhibitionService.Reports = ShowcaseStore.open("ExhibitReports047", Social.Exhibition.ReportSeconds)

local listed: { [Player]: boolean } = {}
local hidden: { [Player]: { [number]: boolean } } = {}

local function enabled(): boolean
	return FeatureFlags.isEnabled("Social047")
end

-- Template ids of the gallery displays the owner shows right now.
local function displaysOf(player: Player): { string }
	local view = DecorService:Describe(player)
	local ids: { string } = {}
	if not view then
		return ids
	end
	local byUid: { [string]: string } = {}
	for _, item in InventoryService:GetStash(player) do
		byUid[item.uid] = item.id
	end
	for _, show in view.gallery.shows do
		local id = byUid[show.uid]
		if id then
			table.insert(ids, id)
		end
	end
	return ids
end

-- The owner's row now, or nil (and why) when it may not be listed.
function ExhibitionService:RowOf(player: Player): (ExhibitionRules.Row?, string?)
	local data = DataService:GetData(player)
	if not data or not data.House then
		return nil, "Exhibition047.NeedHouse"
	end
	local visits = if data.Property then data.Property.Visits else "Private"
	local displays = displaysOf(player)
	local why = ExhibitionRules.openProblem(data.House.Tier, visits, #displays)
	if why then
		return nil, why
	end
	return ExhibitionRules.row(
		player.UserId,
		player.DisplayName,
		PlaceInfo.neighborhoodId() or "H.HOME",
		visits,
		displays
	),
		nil
end

local function publish(player: Player)
	local row = if listed[player] then ExhibitionService:RowOf(player) else nil
	if row then
		ExhibitionService.Listings.put(row)
	else
		ExhibitionService.Listings.remove(player.UserId)
	end
end

local function reportsByOwner(now: number): { [number]: number }
	local counts: { [number]: number } = {}
	for _, value in ExhibitionService.Reports.list() do
		if type(value) == "table" and type(value.userId) == "number" then
			counts[value.userId] = ExhibitionRules.reportCount(value.reports, now)
		end
	end
	return counts
end

-- The rows `viewer` may see (tests call it directly).
function ExhibitionService:VisibleRows(viewer: Player): { ExhibitionRules.Row }
	local rows: { ExhibitionRules.Row } = {}
	local now = Clock.now()
	local reports = reportsByOwner(now)
	for _, value in ExhibitionService.Listings.list() do
		local row = ExhibitionRules.read(value)
		local owner = row and Players:GetPlayerByUserId(row.userId)
		if row and owner then
			row = if listed[owner] then ExhibitionService:RowOf(owner) else nil -- live facts when here
		end
		if row and row.userId ~= viewer.UserId then
			local relation: "Friend" | "Other" = if row.visits == "Friends" and Friends.are(viewer, row.userId)
				then "Friend"
				else "Other"
			if
				ExhibitionRules.visible(row, {
					userId = viewer.UserId,
					relation = relation,
					blocked = CommsService ~= nil and CommsService:Blocks(viewer.UserId, row.userId),
					hidden = hidden[viewer] or {},
					reports = reports[row.userId] or 0,
				})
			then
				table.insert(rows, row)
			end
		end
	end
	table.sort(rows, function(a, b)
		return a.userId < b.userId
	end)
	return rows
end

local function sendList(player: Player)
	local rows = ExhibitionService:VisibleRows(player)
	local here: { [string]: boolean } = {}
	for _, row in rows do
		if Players:GetPlayerByUserId(row.userId) then
			here[tostring(row.userId)] = true
		end
	end
	Net.get("ExhibitionList"):FireClient(player, { rows = rows, here = here, listed = listed[player] == true })
end

local function isVisible(viewer: Player, userId: number): boolean
	for _, row in ExhibitionService:VisibleRows(viewer) do
		if row.userId == userId then
			return true
		end
	end
	return false
end

function ExhibitionService:Handle(player: Player, action: string, userId: number?, reason: string?)
	if action == "Open" then
		local row, why = ExhibitionService:RowOf(player)
		if not row then
			Notify:FireClient(player, Text.get(why or "Exhibition047.NeedHouse"), "bad")
			return
		end
		listed[player] = true
		publish(player)
		Notify:FireClient(player, Text.get("Exhibition047.Opened"), "good")
	elseif action == "Close" then
		listed[player] = nil
		publish(player)
		Notify:FireClient(player, Text.get("Exhibition047.Closed"), "info")
	elseif action == "Visit" and userId then
		local owner = Players:GetPlayerByUserId(userId)
		if not owner or not isVisible(player, userId) then
			Notify:FireClient(player, Text.get("Exhibition047.NotHere"), "bad")
			return
		end
		PropertyService:Visit(player, owner)
	elseif action == "Hide" and userId then
		hidden[player] = hidden[player] or {}
		hidden[player][userId] = true
	elseif action == "Report" and userId then
		if not ExhibitionRules.validReason(reason) or userId == player.UserId then
			return
		end
		hidden[player] = hidden[player] or {}
		hidden[player][userId] = true
		local now = Clock.now()
		ExhibitionService.Reports.update(userId, function(old: any): any
			local reports = if type(old) == "table" and type(old.reports) == "table" then old.reports else {}
			ExhibitionRules.report(reports, player.UserId, now)
			return { userId = userId, reports = reports }
		end)
		Notify:FireClient(player, Text.get("Exhibition047.Reported"), "info")
	end
	sendList(player)
end

local ACTIONS = { Open = true, Close = true, List = true, Visit = true, Hide = true, Report = true }

local function onRequest(player: Player, action: unknown, userId: unknown, reason: unknown)
	if typeof(action) ~= "string" or not ACTIONS[action :: string] then
		return
	end
	if userId ~= nil and (typeof(userId) ~= "number" or userId ~= userId or math.abs(userId :: number) > 2 ^ 53) then
		return
	end
	if reason ~= nil and (typeof(reason) ~= "string" or #(reason :: string) > 16) then
		return
	end
	if not canRequest(player) or not enabled() then
		return
	end
	local data = DataService:GetData(player)
	if not data or data.Run then
		return
	end
	ExhibitionService:Handle(player, action :: string, userId :: number?, reason :: string?)
end

function ExhibitionService:Init(registry)
	DataService = registry.DataService
	DecorService = registry.DecorService
	InventoryService = registry.InventoryService
	PropertyService = registry.PropertyService
	CommsService = registry.CommsService
end

function ExhibitionService:Start()
	Net.get("RequestExhibition").OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(function(player)
		hidden[player] = nil
		if listed[player] then
			listed[player] = nil
			task.spawn(ExhibitionService.Listings.remove, player.UserId)
		end
	end)
	-- keep listed galleries fresh (displays taken down, visit mode changed)
	task.spawn(function()
		while true do
			task.wait(Community.ShowcaseRefresh / 2)
			for player in table.clone(listed) do
				publish(player)
			end
		end
	end)
end

return ExhibitionService
