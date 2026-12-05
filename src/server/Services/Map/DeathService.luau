--!strict
-- Owns what happens when a player dies in a map (DESIGN §1, §3).
--
--   Red   : the run ends as a death. Bag, carried coins and ALL equipped
--           gear are lost, bound starter gear included (reclaimable free in
--           the Tavern). Brooms, once they exist, are never lost.
--   Ghost : nothing was at risk (e.g. fell off the map). Normal respawn,
--           the run and ghost timer continue.
--
-- Leaving the game while Red is also a death; RaidService applies it right
-- before the final save so it can't be dodged by quitting.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Spells = require(ReplicatedStorage.Shared.Config.Spells)
local DeathCause = require(script.Parent.Parent.Parent.Util.DeathCause)

local DeathService = {}

local RaidService
local PoliceService
local CombatService: any
-- 0.46 WP16 (GC.C.6): the last hit each player took, for the death recap
local lastHit: { [Player]: DeathCause.Hit } = {}

local function onCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	humanoid.Died:Connect(function()
		if RaidService:IsRed(player) then
			-- Bounty first: it's based on what the victim still carries
			PoliceService:OnRedPlayerKilled(player, humanoid)
			-- MapSessionService handles the trip home; the reason is the recap cause
			-- 0.47 H (OB-G-46): the cause class decides whether this loss counts
			-- for the veteran recovery contract (never an intentional death)
			local hit = lastHit[player]
			RaidService:Die(
				player,
				DeathCause.describe(hit, os.clock()),
				DeathCause.lossClass(hit, os.clock(), player.UserId)
			)
		end
	end)
end

function DeathService:Init(registry)
	RaidService = registry.RaidService
	PoliceService = registry.PoliceService
	CombatService = registry.CombatService
end

function DeathService:Start()
	CombatService:OnDamaged(function(humanoid: Humanoid, info: any)
		local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
		if not victim then
			return
		end
		local source = info.source
		local spell = if type(info.spellId) == "string" then (Spells :: any)[info.spellId] else nil
		lastHit[victim] = {
			sourceName = if typeof(source) == "Instance" and source:IsA("Player") then source.DisplayName else nil,
			sourceUserId = if typeof(source) == "Instance" and source:IsA("Player") then source.UserId else nil,
			spellName = if spell then spell.displayName else nil,
			cause = info.cause,
			at = os.clock(),
		}
		-- Hollowmere production (Studio only): name the source of any hit that
		-- downs or kills a player, so an unexplained knockdown is never untraced
		if RunService:IsStudio() and humanoid.Health <= 1 then
			print(
				`[DeathService] {victim.Name} down/dead: cause={info.cause} source={source} spell={info.spellId} hp={humanoid.Health}`
			)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastHit[player] = nil
	end)
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return DeathService
