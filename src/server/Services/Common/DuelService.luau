--!strict
-- Dueling Grounds (0.3 completion, WP7): friendly 1v1 outside expeditions.
-- Inert while the Duels flag is off. Practice only: no rewards, no XP, no
-- item or gold changes, nothing saved (zero practice rewards).
--   RequestDuel(userId): challenge a player within 30 studs (Tavern or
--     Neighborhood, neither in a run). The other side accepts by
--     challenging back. While a duel runs, the two may damage each other
--     (CombatService duel check) and nobody else is affected.
--   A hit that would drop a duelist to 0 ends the duel at 1 HP instead
--   (death preventer); both are healed. Ends also after 120 s, on leaving
--   80 studs of each other, or on leaving the game.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local DuelService = {}

DuelService.ChallengeRange = 30
DuelService.LeaveRange = 80
DuelService.MaxSeconds = 120

local CombatService: any
local RaidService: any
local SocialService: any
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(1)

local challenges: { [Player]: Player } = {} -- challenger -> target
local opponent: { [Player]: Player } = {}

local function enabled(): boolean
	return FeatureFlags.isEnabled("Duels")
end

local function rootOf(player: Player): BasePart?
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function heal(player: Player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = humanoid.MaxHealth
	end
end

local function endDuel(a: Player, reason: string, winner: Player?)
	local b = opponent[a]
	if not b then
		return
	end
	opponent[a], opponent[b] = nil, nil
	heal(a)
	heal(b)
	local text = if winner then `{winner.DisplayName} wins the duel.` else `Duel over: {reason}.`
	Notify:FireClient(a, text, "info")
	Notify:FireClient(b, text, "info")
end

-- Pure check used by CombatService: may `source` damage `victim`?
function DuelService:AreDueling(source: Player, victim: Player): boolean
	return opponent[source] == victim
end

local function begin(player: Player, target: Player)
	opponent[player], opponent[target] = target, player
	Notify:FireClient(player, `Duel with {target.DisplayName}: begin!`, "good")
	Notify:FireClient(target, `Duel with {player.DisplayName}: begin!`, "good")
	task.delay(DuelService.MaxSeconds, function()
		if opponent[player] == target then
			endDuel(player, "time is up")
		end
	end)
end

-- 0.46 FD46-06: the duel instructor's sparring list starts a duel between two
-- wizards it has already placed on the grounds. Same rules as a mutual
-- challenge (Tavern or Neighborhood, neither in a run, nobody already dueling).
function DuelService:Begin(a: Player, b: Player): boolean
	if not enabled() or a == b or opponent[a] or opponent[b] then
		return false
	end
	local kind = PlaceInfo.kind()
	if (kind ~= "Tavern" and kind ~= "Neighborhood") or RaidService:IsInRun(a) or RaidService:IsInRun(b) then
		return false
	end
	challenges[a], challenges[b] = nil, nil
	begin(a, b)
	return true
end

function DuelService:IsEnabled(): boolean
	return enabled()
end

local function onDuel(player: Player, userId: unknown)
	if typeof(userId) ~= "number" or userId ~= userId or not canRequest(player) or not enabled() then
		return
	end
	local kind = PlaceInfo.kind()
	if kind ~= "Tavern" and kind ~= "Neighborhood" then
		return
	end
	local target = Players:GetPlayerByUserId(userId :: number)
	if not target or target == player or opponent[player] or opponent[target] then
		return
	end
	if RaidService:IsInRun(player) or RaidService:IsInRun(target) then
		return
	end
	local a, b = rootOf(player), rootOf(target)
	if not a or not b or (a.Position - b.Position).Magnitude > DuelService.ChallengeRange then
		Notify:FireClient(player, "Stand closer to challenge.", "bad")
		return
	end
	-- 0.46 FD42.55.d / QOL.59: duel privacy and blocks (an answer to a
	-- challenge you received is always allowed)
	if challenges[target] ~= player and SocialService and not SocialService:Allows(player, target, "Duels") then
		Notify:FireClient(player, `{target.DisplayName} isn't taking duel challenges from you.`, "bad")
		return
	end
	if challenges[target] == player then
		challenges[target] = nil
		if SocialService then
			SocialService:RecordMet(player, target, "Duel")
		end
		begin(player, target)
	else
		challenges[player] = target
		Notify:FireClient(target, `{player.DisplayName} challenges you to a duel. Challenge back to accept.`, "info")
		Notify:FireClient(player, "Challenge sent.", "info")
	end
end

function DuelService:Init(registry)
	CombatService = registry.CombatService
	RaidService = registry.RaidService
	SocialService = registry.SocialService
end

function DuelService:Start()
	Net.get("RequestDuel").OnServerEvent:Connect(onDuel)
	CombatService:SetDuelCheck(function(source: Player, victim: Player): boolean
		return enabled() and DuelService:AreDueling(source, victim)
	end)
	CombatService:AddDeathPreventer(function(humanoid: Humanoid): number?
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		local rival = player and opponent[player]
		if player and rival then
			task.defer(endDuel, player, "defeated", rival)
			return 1
		end
		return nil
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			for player, rival in table.clone(opponent) do
				local a, b = rootOf(player), rootOf(rival)
				if not a or not b or (a.Position - b.Position).Magnitude > DuelService.LeaveRange then
					endDuel(player, "a duelist left the grounds")
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		challenges[player] = nil
		endDuel(player, "a duelist left")
	end)
end

return DuelService
