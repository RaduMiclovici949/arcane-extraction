--!strict
-- 60-second disconnect vulnerability (0.3 completion). Inert while the
-- DisconnectBody flag is off (then the 0.25 rule applies: a Red run left
-- behind counts as a death when the profile loads elsewhere).
--   A Red player who leaves mid-run leaves a body (placeholder look) where
--   they stood, killable for Expedition.DisconnectSeconds.
--   * Body killed -> a durable death marker (one store key per user, atomic)
--     names that run; on the next load anywhere the run settles as Died.
--   * Reconnect to this server within the window -> the body is removed and
--     the character returns to where the body was; the run continues.
--   * Window ends untouched -> the body is removed (the run stays in the
--     save; loading elsewhere resolves it by the 0.25 rule).
-- Store: DataStore "DisconnectDeaths_v1" live, in-memory in Studio / tests.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Expedition = require(Shared.Config.Expedition)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Util = script.Parent.Parent.Parent.Util
local MovementGuard = require(Util.MovementGuard)
local Body = require(script.Parent.Parent.Parent.Enemies.Body)

local DisconnectService = {}

local StateService: any
local RaidService: any
local DataService: any

export type MarkerStore = { set: (userId: number, runId: string) -> (), take: (userId: number) -> string? }

function DisconnectService.memoryStore(): MarkerStore
	local markers: { [number]: string } = {}
	return {
		set = function(userId, runId)
			markers[userId] = runId
		end,
		take = function(userId)
			local runId = markers[userId]
			markers[userId] = nil
			return runId
		end,
	}
end

local function liveStore(): MarkerStore
	local store = DataStoreService:GetDataStore("DisconnectDeaths_v1")
	return {
		set = function(userId, runId)
			pcall(function()
				store:UpdateAsync(tostring(userId), function()
					return runId
				end)
			end)
		end,
		take = function(userId)
			local runId
			pcall(function()
				store:UpdateAsync(tostring(userId), function(current)
					runId = current
					return nil
				end)
			end)
			return runId
		end,
	}
end

local markers: MarkerStore
type Left = { body: Model, position: Vector3, runId: string, token: number }
local left: { [number]: Left } = {}
local counter = 0

local function enabled(): boolean
	return FeatureFlags.isEnabled("DisconnectBody")
end

local function onLeaving(player: Player)
	if not enabled() or not StateService:IsRed(player) then
		return
	end
	local run = RaidService:GetRun(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not run or not root then
		return
	end
	local model, humanoid = Body.build({
		name = `{player.DisplayName} (disconnected)`,
		color = Color3.fromRGB(120, 60, 60),
		health = 100,
		walkSpeed = 0,
		showHealth = true,
	}, root.Position)
	model:SetAttribute("DisconnectedUserId", player.UserId)
	model.Parent = workspace
	counter += 1
	local entry: Left = { body = model, position = root.Position, runId = run.Id, token = counter }
	left[player.UserId] = entry
	local userId = player.UserId
	humanoid.Died:Connect(function()
		if left[userId] == entry then
			left[userId] = nil
			markers.set(userId, entry.runId) -- durable: settles as a death on next load
		end
	end)
	task.delay(Expedition.DisconnectSeconds, function()
		if left[userId] == entry then
			left[userId] = nil
			if model.Parent then
				model:Destroy()
			end
		end
	end)
end

-- Load-time check (RaidService asks): did this run's body die?
function DisconnectService:DiedWhileAway(player: Player, runId: string): boolean
	if not enabled() then
		return false
	end
	local marked = markers.take(player.UserId)
	return marked ~= nil and marked == runId
end

local function onRejoin(player: Player)
	local entry = left[player.UserId]
	if not entry or not enabled() then
		return
	end
	left[player.UserId] = nil
	if entry.body.Parent then
		entry.body:Destroy()
	end
	local function place(character: Model)
		local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
		if root then
			MovementGuard.teleported(player, entry.position)
			root.CFrame = CFrame.new(entry.position)
		end
	end
	if player.Character then
		place(player.Character)
	end
	player.CharacterAdded:Once(place)
end

function DisconnectService:Init(registry)
	StateService = registry.StateService
	RaidService = registry.RaidService
	DataService = registry.DataService
	markers = if RunService:IsStudio() then DisconnectService.memoryStore() else liveStore()
end

function DisconnectService:Start()
	RaidService:SetAwayDeathCheck(function(player: Player, runId: string): boolean
		return DisconnectService:DiedWhileAway(player, runId)
	end)
	Players.PlayerRemoving:Connect(onLeaving)
	DataService:OnLoaded(function(player: Player)
		onRejoin(player)
	end)
end

return DisconnectService
