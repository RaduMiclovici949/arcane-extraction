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

local TravelService = {}

local MAX_ATTEMPTS = 3

type Pending = {
	placeId: number,
	data: { [string]: any }?,
	attempts: number,
	onFailed: (() -> ())?,
}

local pending: { [Player]: Pending } = {}

local function attempt(player: Player, entry: Pending)
	entry.attempts += 1
	local options = Instance.new("TeleportOptions")
	if entry.data then
		options:SetTeleportData(entry.data)
	end
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(entry.placeId, { player }, options)
	end)
	if not ok then
		warn(`[TravelService] TeleportAsync failed for {player.Name} (attempt {entry.attempts}): {err}`)
		if entry.attempts < MAX_ATTEMPTS then
			task.delay(2, attempt, player, entry)
		else
			pending[player] = nil
			if entry.onFailed then
				entry.onFailed()
			end
		end
	end
end

local function teleport(player: Player, placeId: number?, data: { [string]: any }?, onFailed: (() -> ())?): boolean
	if not placeId or RunService:IsStudio() then
		return false
	end
	if pending[player] then
		return true -- already on the way
	end
	local entry: Pending = { placeId = placeId, data = data, attempts = 0, onFailed = onFailed }
	pending[player] = entry
	task.spawn(attempt, player, entry)
	return true
end

function TravelService:IsTraveling(player: Player): boolean
	return pending[player] ~= nil
end

-- Joins an open server of this map (Roblox fills public servers up to the
-- place's Max Players, so drop-in / drop-out just works).
function TravelService:ToMap(player: Player, mapId: string, onFailed: (() -> ())?): boolean
	return teleport(player, PlaceInfo.placeIdFor("Map", mapId), nil, onFailed)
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

function TravelService:Start()
	TeleportService.TeleportInitFailed:Connect(function(player, result, message)
		local entry = pending[player]
		if not entry then
			return
		end
		warn(`[TravelService] Teleport init failed for {player.Name}: {result.Name} {message}`)
		if entry.attempts < MAX_ATTEMPTS then
			task.delay(2, attempt, player, entry)
		else
			pending[player] = nil
			if entry.onFailed then
				entry.onFailed()
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		pending[player] = nil
	end)
end

return TravelService
