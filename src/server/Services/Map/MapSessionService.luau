--!strict
-- Owns this map server's session: sending players home when their run ends,
-- and closing the server when it stays nearly empty (DESIGN §4).
--
-- Run ended (extracted or died) -> TravelService:ToTavern with the summary.
-- In Studio there is no Tavern to teleport to, so the summary is shown with
-- the RunEnded remote and a fresh run starts after a short delay. That makes
-- the whole loop testable with one Play press.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Maps = require(Shared.Config.Maps)
local Text = require(Shared.Util.Text)
local Refusal = require(Shared.Util.Refusal) -- 0.48 WP07 next action (Recovery048)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)

local MapSessionService = {}

local RaidService
local TravelService
local DataService: any
local closing = false

local RunEnded = Net.get("RunEnded")
local Notify = Net.get("Notify")

local function mapId(): string
	return PlaceInfo.mapId() or Maps.Order[1]
end

-- Travel only after the settled run is confirmed saved (0.25 corrective H01).
-- Until then the player stays here; their data stays with this server's
-- session, and leaving the game still writes it (session end).
local SAVE_TIMEOUT = 15
-- Bounded (0.25 corrective H01 round 2): this many tries, `delay` seconds
-- apart; then the player stays here (playing safely, data with this session).
MapSessionService.SaveRetry = { attempts = 5, delay = 6 }

-- The saved copy must POSITIVELY show this run settled (0.45 AE-SEC-001):
-- its id is in SettledRuns (written in the same frame its last settlement
-- step finished), it isn't the active Run and no record for it is pending.
-- The mere absence of the run (an earlier save finishing late, a snapshot
-- written before the run even started) is not evidence. No id = no travel.
function MapSessionService.settledIn(saved: any, runId: string?): boolean
	if type(runId) ~= "string" or type(saved) ~= "table" then
		return false
	end
	if type(saved.Run) == "table" and saved.Run.Id == runId then
		return false
	end
	for _, record in (if type(saved.Settlements) == "table" then saved.Settlements else {}) do
		if type(record) == "table" and record.Id == runId then
			return false
		end
	end
	return type(saved.SettledRuns) == "table" and table.find(saved.SettledRuns, runId) ~= nil
end
local settledIn = MapSessionService.settledIn

local function waitForSave(player: Player, runId: string?): boolean
	local policy = MapSessionService.SaveRetry
	for attempt = 1, policy.attempts do
		if player.Parent ~= Players then
			return false -- left: the session end writes the data
		end
		if RaidService:HasPendingSettlement(player) then
			RaidService:RetrySettlements(player) -- rewards first; never travel with them pending
		end
		if
			not RaidService:HasPendingSettlement(player)
			and DataService:SaveAndWait(player, SAVE_TIMEOUT, function(saved)
				return settledIn(saved, runId)
			end)
		then
			return true
		end
		if attempt == 1 then
			Notify:FireClient(player, Text.get("MapSession.SavingYourRunBefore"), "info")
		end
		task.wait(policy.delay)
	end
	Notify:FireClient(player, Refusal.text("MapSession.WeCouldntConfirmYour"), "bad")
	return false
end

local function sendHome(player: Player, summary: any)
	if not RunService:IsStudio() and not waitForSave(player, summary.runId) then
		return -- left the game while waiting: the session end saves it
	end
	if TravelService:ToTavern(player, summary) then
		return
	end
	-- Studio / unpublished: simulate going home and coming back
	RunEnded:FireClient(player, summary)
	task.delay(Maps.StudioRestartDelay, function()
		if player.Parent ~= Players or closing then
			return
		end
		player:LoadCharacterAsync()
		RaidService:StartRun(player, mapId(), nil, RaidService:GetStudioRole())
	end)
end

local function closeServer()
	closing = true
	for _, player in Players:GetPlayers() do
		Notify:FireClient(player, Text.get("MapSession.ThisMapIsClosing"), "info")
		if RaidService:IsInRun(player) then
			RaidService:Extract(player) -- OnRunEnded sends them home
		end
	end
end

function MapSessionService:IsClosing(): boolean
	return closing
end

function MapSessionService:Init(registry)
	RaidService = registry.RaidService
	TravelService = registry.TravelService
	DataService = registry.DataService
end

function MapSessionService:Start()
	RaidService:OnRunEnded(sendHome)

	-- New arrivals while closing are sent straight back, nothing lost.
	RaidService:OnRunStarted(function(player)
		if closing then
			-- Deferred so every OnRunStarted listener sees the start before the end
			task.defer(function()
				-- A reconnecting Red player still extracts with what they carry
				if not RaidService:ReturnSafely(player, "Map closing") then
					RaidService:Extract(player)
				end
			end)
		end
	end)

	task.spawn(function()
		local reachedThreshold = false
		local belowSince: number? = nil
		while not closing do
			task.wait(10)
			local count = #Players:GetPlayers()
			if count >= Maps.CloseBelowPlayers then
				reachedThreshold = true
				belowSince = nil
			elseif reachedThreshold then
				belowSince = belowSince or os.clock()
				if os.clock() - (belowSince :: number) >= Maps.CloseAfterSeconds then
					closeServer()
				end
			end
		end
	end)
end

return MapSessionService
