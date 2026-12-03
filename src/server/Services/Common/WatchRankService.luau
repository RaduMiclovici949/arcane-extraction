--!strict
-- 0.46 WP16 GC.B.23: Watch ranks. Maps lifetime Watch reputation
-- (data.Extras.Reputation.Watch, owned by ProgressExtrasService; replicated
-- as "Rep_Watch") to a rank (Config/Watch.Ranks: 0/100/400/1000/2500/5000).
-- Ranks are cosmetic only: a title on the on-duty nameplate and the
-- issued-kit cosmetic id. No combat bonus anywhere reads them.
-- Replicates "WatchRank" (title) and "WatchRankCosmetic". Owns no save data.

local Players = game:GetService("Players")
local WatchRules = require(script.Parent.Parent.Parent.Util.WatchRules)

local WatchRankService = {}

local DataService: any

local function refresh(player: Player)
	local data = DataService:GetData(player)
	local rep = data and data.Extras and data.Extras.Reputation and data.Extras.Reputation.Watch
	local fromAttribute = player:GetAttribute("Rep_Watch")
	local value = if type(rep) == "number" then rep elseif type(fromAttribute) == "number" then fromAttribute else 0
	local _, rank = WatchRules.rank(value)
	player:SetAttribute("WatchRank", rank.title)
	player:SetAttribute("WatchRankCosmetic", rank.cosmetic)
end

-- The rank title for a player right now (UI, quests).
function WatchRankService:Get(player: Player): string?
	local title = player:GetAttribute("WatchRank")
	return if type(title) == "string" then title else nil
end

function WatchRankService:Init(registry)
	DataService = registry.DataService
end

function WatchRankService:Start()
	DataService:OnLoaded(function(player: Player)
		refresh(player)
	end)
	local function onPlayer(player: Player)
		player:GetAttributeChangedSignal("Rep_Watch"):Connect(function()
			refresh(player)
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return WatchRankService
