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

local HttpService = game:GetService("HttpService")

local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)
local Net = require(ReplicatedStorage.Shared.Net)
local Progression = require(ReplicatedStorage.Shared.Config.Progression)
local Ascension = require(script.Parent.Parent.Parent.Util.Ascension)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local AscensionService = {}

local DataService: any
local RaidService: any
local ProgressionService: any
local Notify = Net.get("Notify")
local PreviewRemote = Net.get("AscensionPreview")
local canRequest = RateLimit.new(1)
local tokens: { [Player]: { token: string, at: number } } = {}

-- RequestAscension("Preview") -> AscensionPreview({ preview, token })
-- RequestAscension("Confirm", token): only with the Ascension flag on, the
-- token of a preview from the last 60 s, and nothing blocking. Applies the
-- reset to the REAL save and saves it at once. Off by default: resetting
-- real profiles needs the founder's approval of the reset policy.
local function onRequest(player: Player, action: unknown, token: unknown)
	if (action ~= "Preview" and action ~= "Confirm") or not canRequest(player) then
		return
	end
	local data = DataService:GetData(player)
	if not data or not data.Ascension then
		return
	end
	if action == "Preview" then
		local preview: any = Ascension.preview(data)
		preview.blocked = Ascension.blocked(data, 0)
		local issued = HttpService:GenerateGUID(false)
		tokens[player] = { token = issued, at = os.clock() }
		PreviewRemote:FireClient(player, { preview = preview, token = issued })
		return
	end
	local issued = tokens[player]
	tokens[player] = nil
	if not FeatureFlags.isEnabled("Ascension") then
		Notify:FireClient(player, "Ascension isn't available yet.", "bad")
		return
	end
	if typeof(token) ~= "string" or not issued or issued.token ~= token or os.clock() - issued.at > 60 then
		Notify:FireClient(player, "Review the preview again before ascending.", "bad")
		return
	end
	local reason = Ascension.blocked(data, 0)
	if reason then
		Notify:FireClient(player, `Can't ascend: {reason}.`, "bad")
		return
	end
	Ascension.apply(data, os.time())
	Notify:FireClient(player, `You ascended to rank {data.Ascension.Rank}.`, "good")
	-- M6.2: 10 Aether Shards per Ascension (once per reset lineage)
	if ProgressionService then
		ProgressionService:GrantShards(
			player,
			`asc{data.Ascension.Lineage}`,
			Progression.ShardsPerAscension,
			`Ascension rank {data.Ascension.Rank}`
		)
	end
	DataService:SaveNow(player)
end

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
	ProgressionService = registry.ProgressionService
	DataService = registry.DataService
	RaidService = registry.RaidService
end

function AscensionService:Start()
	Net.get("RequestAscension").OnServerEvent:Connect(onRequest)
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
