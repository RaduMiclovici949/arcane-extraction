--!strict
-- Owner of the save's `Ascension` (Update 0.3 WP7, A18, F01). Server API
-- only: no remote can ascend a real profile until the founder approves the
-- irreversible reset (flag Ascension off; even then ranks are staged).
--   :Preview(player)   -> exact lose / keep / next rank (Util/Ascension)
--   :DryRun(player)    -> the result of ascending a COPY of the save
--   run start (flag on): stamps the run with the rank + reset lineage
--   settlement step "Ascension": F01 proof for the first eligible
--   successful extraction at the current rank (exactly once).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)
local Ascension = require(script.Parent.Parent.Parent.Util.Ascension)

local AscensionService = {}

local DataService: any
local RaidService: any

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value do
		copy[key] = deepCopy(child)
	end
	return copy
end

function AscensionService:Preview(player: Player): any?
	local data = DataService:GetData(player)
	if not data or not data.Ascension then
		return nil
	end
	local preview: any = Ascension.preview(data)
	preview.blocked = Ascension.blocked(data, 0)
	return preview
end

function AscensionService:DryRun(player: Player): any?
	local data = DataService:GetData(player)
	if not data or not data.Ascension then
		return nil
	end
	local copy = deepCopy(data)
	Ascension.apply(copy, os.time())
	return copy
end

function AscensionService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
end

function AscensionService:Start()
	RaidService:OnRunStarted(function(player: Player)
		local data = DataService:GetData(player)
		if FeatureFlags.isEnabled("Ascension") and data and data.Run and data.Ascension then
			data.Run.AscensionRank = data.Ascension.Rank
			data.Run.AscensionLineage = data.Ascension.Lineage
		end
	end)
	RaidService:OnSettle("Ascension", function(_player: Player, data: any, summary: any)
		if data.Ascension then
			Ascension.recordProof(
				data.Ascension,
				summary.ascensionRank,
				summary.ascensionLineage,
				summary.outcome,
				summary.runId or "",
				os.time()
			)
		end
	end)
end

return AscensionService
