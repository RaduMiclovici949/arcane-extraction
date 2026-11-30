--!strict
-- The ONLY place that teleports players (ARCHITECTURE §2).
--
-- Session locks: we don't release the profile by hand. The destination
-- server asks ProfileStore for the session, which makes this server save and
-- release it (MessagingService), and our PlayerRemoving does the final save.
-- All data changes (Run created / ended) happen BEFORE calling these
-- functions, so whatever is saved is already consistent.
--
-- Returns false when the destination can't be reached from here: always in
-- Studio, or when the place isn't registered in Config/Places yet. Callers
-- then fall back (e.g. the Map restarts the run locally for testing).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlaceInfo = require(ReplicatedStorage.Shared.Util.PlaceInfo)
local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)
local Catalog = require(script.Parent.Parent.Parent.Util.AuthoredCatalog)
local Net = require(ReplicatedStorage.Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local TravelService = {}

local DataService: any
local RaidService
local Notify = Net.get("Notify")
local canRequestTravel = RateLimit.new(2)

local MAX_ATTEMPTS = 3

-- One teleport request. Several players in one request (a squad) arrive in
-- the same server.
type Pending = {
	players: { Player },
	placeId: number,
	data: { [string]: any }?,
	attempts: number,
	onFailed: (() -> ())?,
	retrying: boolean, -- a retry is already scheduled (only ever one)
	done: boolean, -- failed for good; nothing may run for this entry any more
}

local pending: { [Player]: Pending } = {}

-- Gives up on an entry. Runs at most once per entry.
local function fail(entry: Pending)
	if entry.done then
		return
	end
	entry.done = true
	for _, player in entry.players do
		if pending[player] == entry then
			pending[player] = nil
		end
	end
	if entry.onFailed then
		entry.onFailed()
	end
end

local attempt: (Pending) -> ()

-- Retries after a short wait, or gives up after MAX_ATTEMPTS. Several
-- failure reports for one entry (one per squad member) still mean one retry.
local function retryOrFail(entry: Pending)
	if entry.done or entry.retrying then
		return
	end
	if entry.attempts >= MAX_ATTEMPTS then
		fail(entry)
		return
	end
	entry.retrying = true
	task.delay(2, function()
		entry.retrying = false
		attempt(entry)
	end)
end

function attempt(entry: Pending)
	if entry.done then
		return
	end
	entry.attempts += 1
	local present: { Player } = {}
	for _, player in entry.players do
		if player.Parent == Players then
			table.insert(present, player)
		end
	end
	if #present == 0 then
		return
	end
	local options = Instance.new("TeleportOptions")
	if entry.data then
		options:SetTeleportData(entry.data)
	end
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(entry.placeId, present, options)
	end)
	if not ok then
		warn(`[TravelService] TeleportAsync failed (attempt {entry.attempts}): {err}`)
		retryOrFail(entry)
	end
end

local function teleportGroup(
	players: { Player },
	placeId: number?,
	data: { [string]: any }?,
	onFailed: (() -> ())?
): boolean
	if not placeId or RunService:IsStudio() then
		return false
	end
	for _, player in players do
		if pending[player] then
			return true -- already on the way
		end
	end
	local entry: Pending = {
		players = players,
		placeId = placeId,
		data = data,
		attempts = 0,
		onFailed = onFailed,
		retrying = false,
		done = false,
	}
	for _, player in players do
		pending[player] = entry
	end
	task.spawn(attempt, entry)
	return true
end

local function teleport(player: Player, placeId: number?, data: { [string]: any }?, onFailed: (() -> ())?): boolean
	return teleportGroup({ player }, placeId, data, onFailed)
end

function TravelService:IsTraveling(player: Player): boolean
	return pending[player] ~= nil
end

-- Joins an open server of this map (Roblox fills public servers up to the
-- place's Max Players, so drop-in / drop-out just works).
function TravelService:ToMap(player: Player, mapId: string, onFailed: (() -> ())?): boolean
	return teleport(player, PlaceInfo.placeIdFor("Map", mapId), nil, onFailed)
end

-- A squad into the same map server (one TeleportAsync call for all).
function TravelService:ToMapTogether(players: { Player }, mapId: string, onFailed: (() -> ())?): boolean
	return teleportGroup(players, PlaceInfo.placeIdFor("Map", mapId), nil, onFailed)
end

-- summary is shown by the Tavern client on arrival (display only: teleport
-- data comes back through the client and must never be trusted for rewards).
function TravelService:ToTavern(player: Player, summary: any?): boolean
	local data = if summary then { runSummary = summary } else nil
	return teleport(player, PlaceInfo.placeIdFor("Tavern"), data, function()
		-- The run already ended and was saved. Kicking is safe: rejoining
		-- lands in the Tavern with nothing lost.
		if player.Parent == Players then
			player:Kick("Couldn't reach the Tavern. Your run was saved; please rejoin.")
		end
	end)
end

function TravelService:ToNeighborhood(player: Player): boolean
	if FeatureFlags.isEnabled("AuthoredWorld") then
		local data = DataService:GetData(player)
		local home = data and data.Property and data.Property.Neighborhood
		local site = if typeof(home) == "string" then Catalog.NeighborhoodIdsByPropertyName[home] else nil
		if not site then
			return false
		end
		local destination = PlaceInfo.placeIdFor("Neighborhood", site)
		if site == "H.HOME" and not destination then
			destination = PlaceInfo.placeIdFor("Neighborhood")
		end
		return teleport(player, destination, nil, nil)
	end
	return teleport(player, PlaceInfo.placeIdFor("Neighborhood"), nil, nil)
end

-- RequestTravel(destination): walking through the portal between the Tavern
-- and the Neighborhood. Never during a run (maps are joined via QueueService).
local function onRequestTravel(player: Player, destination: unknown)
	if destination ~= "Tavern" and destination ~= "Neighborhood" then
		return
	end
	if not canRequestTravel(player) then
		return
	end
	local here = PlaceInfo.kind()
	if here == destination or here == "Map" or (RaidService and RaidService:IsInRun(player)) then
		return
	end
	local started = if destination == "Tavern"
		then TravelService:ToTavern(player, nil)
		else TravelService:ToNeighborhood(player)
	if not started then
		Notify:FireClient(
			player,
			`Teleporting needs the published game. To test the {destination} in Studio, set the Workspace attribute PlaceKind = "{destination}" and press Play.`,
			"info"
		)
	end
end

function TravelService:Init(registry)
	RaidService = registry.RaidService
	DataService = registry.DataService
end

function TravelService:Start()
	Net.get("RequestTravel").OnServerEvent:Connect(onRequestTravel)
	TeleportService.TeleportInitFailed:Connect(function(player, result, message)
		local entry = pending[player]
		if not entry then
			return
		end
		warn(`[TravelService] Teleport init failed for {player.Name}: {result.Name} {message}`)
		-- Retrying the entry re-sends only the players still in this server
		retryOrFail(entry)
	end)
	Players.PlayerRemoving:Connect(function(player)
		pending[player] = nil
	end)
end

return TravelService
