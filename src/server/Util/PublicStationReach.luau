--!strict
-- 0.47 F housing: the server's distance check for a public station
-- (Config/PublicStations047). The anchors are the station parts the
-- neighborhood builder places (Util/HomeSites: tag Station, attribute
-- PublicStation = the station id). Returns the distance from the player's
-- character to the nearest anchor, or nil (no character / no anchor).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapTags = require(ReplicatedStorage.Shared.Util.MapTags)

local PublicStationReach = {}

function PublicStationReach.distance(player: Player, stationId: string): number?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local best: number? = nil
	for _, part in CollectionService:GetTagged(MapTags.Station) do
		if part:IsA("BasePart") and part:GetAttribute("PublicStation") == stationId then
			local d = (part.Position - root.Position).Magnitude
			if not best or d < best then
				best = d
			end
		end
	end
	return best
end

return PublicStationReach
