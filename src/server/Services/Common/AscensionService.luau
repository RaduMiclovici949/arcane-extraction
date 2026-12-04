--!strict
-- Owner of the save's `Ascension` (Update 0.3 WP7, A18, F01). Server API
-- only: no remote can ascend a real profile until the founder approves the
-- irreversible reset (flag Ascension off; even then ranks are staged).
--   :Preview(player)   -> exact lose / keep / next rank (Util/Ascension)
--   :DryRun(player)    -> the result of ascending a COPY of the save
--   run start (flag on): stamps the run with the rank + reset lineage
--   settlement step "Ascension": F01 proof for the first eligible
--   successful extraction at the current rank (exactly once).
-- 0.47 G01 (interrupted-reset proof): the reset and the rank's rewards (10
-- Aether Shards, the rank title, an earned lineage ticket) are ONE
-- ReceiptService claim (receipt ascend:<reset lineage>): it either commits
-- whole or leaves the save exactly as it was. It never yields, so a crash
-- can't save half of it; the Essence Archive, learned spells, titles, secret
-- claims and every other preserved record are never touched.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HttpService = game:GetService("HttpService")

local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)
local Text = require(ReplicatedStorage.Shared.Util.Text)
local Net = require(ReplicatedStorage.Shared.Net)
local Progression = require(ReplicatedStorage.Shared.Config.Progression)
local Cosmetics = require(ReplicatedStorage.Shared.Config.Cosmetics)
local Ascension = require(script.Parent.Parent.Parent.Util.Ascension)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local AscensionService = {}

local DataService: any
local RaidService: any
local ProgressionService: any
local UnlockService: any
local IdentityService: any
local InventoryService: any
local ReceiptService: any
local Notify = Net.get("Notify")
local PreviewRemote = Net.get("AscensionPreview")
local canRequest = RateLimit.new(1)
local tokens: { [Player]: { token: string, at: number } } = {}

-- RequestAscension("Preview") -> AscensionPreview({ preview, token })
-- RequestAscension("Confirm", token): only with the Ascension flag on, the
-- token of a preview from the last 60 s, and nothing blocking. Applies the
-- reset to the REAL save and saves it at once. Off by default: resetting
-- real profiles needs the founder's approval of the reset policy.
-- Market listings, buy orders and unfinished trades block Ascension (FB.33):
-- their gold / items would otherwise land after the reset.
function AscensionService.openTrades(data: any): number
	local n = 0
	for _ in (data.Trades and data.Trades.Open) or {} do
		n += 1
	end
	for _ in (data.Trades and data.Trades.Orders) or {} do
		n += 1
	end
	return n
end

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
		preview.blocked = Ascension.blocked(data, AscensionService.openTrades(data))
		local issued = HttpService:GenerateGUID(false)
		tokens[player] = { token = issued, at = os.clock() }
		PreviewRemote:FireClient(player, { preview = preview, token = issued })
		return
	end
	local issued = tokens[player]
	tokens[player] = nil
	if not FeatureFlags.isEnabled("Ascension") then
		Notify:FireClient(player, Text.get("Ascension.AscensionIsntAvailableYet"), "bad")
		return
	end
	if typeof(token) ~= "string" or not issued or issued.token ~= token or os.clock() - issued.at > 60 then
		Notify:FireClient(player, Text.get("Ascension.ReviewThePreviewAgain"), "bad")
		return
	end
	local reason = Ascension.blocked(data, AscensionService.openTrades(data))
	if reason then
		Notify:FireClient(player, Text.format("Ascension.CantAscend", { reason = reason }), "bad")
		return
	end
	local now = os.time()
	local outcome, problem = ReceiptService:Claim(
		player,
		`ascend:{data.Ascension.Lineage + 1}`,
		"Ascension",
		function(d: any)
			Ascension.apply(d, now)
			AscensionService.PayRank(player, d.Ascension.Rank, d.Ascension.Lineage)
		end
	)
	if outcome ~= "committed" then
		warn(`[AscensionService] reset for {player.UserId} not applied: {problem or outcome}`)
		Notify:FireClient(player, Text.get("Ascension.AscendFailed"), "bad")
		return
	end
	Notify:FireClient(player, Text.format("Ascension.YouAscendedToRank", { Rank = data.Ascension.Rank }), "good")
	-- the reset changed gold, level, items and the plot: refresh what players see
	DataService:Refresh(player)
	if ProgressionService then
		ProgressionService:Refresh(player)
	end
	if InventoryService then
		InventoryService:Refresh(player)
	end
	DataService:SaveNow(player)
end

-- The rewards of reaching `rank` (reset lineage `lineage`); runs inside the
-- reset's claim, so they commit with it or not at all. Each also keeps its
-- own receipt / unlock, so nothing is granted twice.
function AscensionService.PayRank(player: Player, rank: number, lineage: number)
	-- M6.2: 10 Aether Shards per Ascension (once per reset lineage)
	if ProgressionService then
		ProgressionService:GrantShards(player, `asc{lineage}`, Progression.ShardsPerAscension, `Ascension rank {rank}`)
	end
	-- FB.32: a title per rank and an earned lineage ticket (A07); archive slots
	-- at ranks 2/4/6/8/10 come from the rank itself (Util/IdentityRules)
	if UnlockService and Cosmetics[`TitleAscendant{rank}`] then
		UnlockService:Grant(player, `Cosmetic_TitleAscendant{rank}`, nil)
	end
	if IdentityService then
		IdentityService:GrantTicket(player, `asc{lineage}`, `Ascension rank {rank}`)
	end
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
	preview.blocked = Ascension.blocked(data, AscensionService.openTrades(data))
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
	UnlockService = registry.UnlockService
	IdentityService = registry.IdentityService
	InventoryService = registry.InventoryService
	ReceiptService = registry.ReceiptService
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
