--!strict
-- 0.47 H (OB-G-63): the walk-up station a player stands at. Stations are
-- parts tagged MapTags.Station with a `Station` attribute (Shared/Util/MapTags,
-- TavernBuilderService / NeighborhoodBuilderService). The distance check is
-- the server's (Util/MovementGuard.withinRange), never the client's word.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapTags = require(ReplicatedStorage.Shared.Util.MapTags)
local MovementGuard = require(script.Parent.MovementGuard)

local StationReach = {}

-- The nearest station part of `stationType` within `reach` studs of the
-- player, or nil.
function StationReach.nearest(player: Player, stationType: string, reach: number): BasePart?
	local best: BasePart? = nil
	for _, part in CollectionService:GetTagged(MapTags.Station) do
		if
			part:IsA("BasePart")
			and part:GetAttribute("Station") == stationType
			and MovementGuard.withinRange(player, part.Position, reach)
		then
			best = part
			break
		end
	end
	return best
end

return StationReach
