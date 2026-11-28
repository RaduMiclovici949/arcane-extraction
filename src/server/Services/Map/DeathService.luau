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

local DeathService = {}

local RaidService
local PoliceService

local function onCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	humanoid.Died:Connect(function()
		if RaidService:IsRed(player) then
			-- Bounty first: it's based on what the victim still carries
			PoliceService:OnRedPlayerKilled(player, humanoid)
			RaidService:Die(player, "Killed") -- MapSessionService handles the trip home
		end
	end)
end

function DeathService:Init(registry)
	RaidService = registry.RaidService
	PoliceService = registry.PoliceService
end

function DeathService:Start()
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
