--!strict
-- Owner of the save's `Contracts` (Update 0.3 WP7, F05). Inert while the
-- Contracts flag is off. Rules: Util/ContractBoard.
--   RequestContractAccept(templateId), RequestContractReroll(category)
--   -> ContractSnapshot({ boards, active, max })
-- Progress comes from the required settlement step "Contracts" (exactly
-- once per run, 0.25 H01): ExtractRuns / ExtractItems from extractions.
-- A completed contract pays once through ReceiptService
-- ("contract:<instance id>"); rerolls past the free one cost gold.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Contracts = require(Shared.Config.Contracts)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local ContractBoard = require(Util.ContractBoard)
local RateLimit = require(Util.RateLimit)

local ContractService = {}

local DataService: any
local RaidService: any
local ReceiptService: any
local ProgressionService: any
local Notify = Net.get("Notify")
local Snapshot = Net.get("ContractSnapshot")
local canRequest = RateLimit.new(0.5)

local function enabled(): boolean
	return FeatureFlags.isEnabled("Contracts")
end

local function send(player: Player, state: any)
	local now = os.time()
	Snapshot:FireClient(player, {
		boards = {
			Daily = ContractBoard.board(state, player.UserId, "Daily", now).Offers,
			Weekly = ContractBoard.board(state, player.UserId, "Weekly", now).Offers,
		},
		active = state.Active,
		max = Contracts.MaxActive,
	})
end

-- Pays a completed contract once. Runs inside the settlement step (no yield).
local function payout(player: Player, instance: any)
	local template = Contracts.ById[instance.Template]
	ReceiptService:Claim(player, ContractBoard.receiptKey(instance), "Contract", function()
		local ok = DataService:AddGold(player, template.reward.gold)
		if not ok then
			error("gold credit refused")
		end
		if ProgressionService and ProgressionService.AddXP then
			ProgressionService:AddXP(player, template.reward.xp, "Contract")
		end
	end)
	Notify:FireClient(player, `Contract complete: +{template.reward.gold} gold.`, "good")
end

local function onAccept(player: Player, contractId: unknown)
	if typeof(contractId) ~= "string" or #contractId > 64 or not canRequest(player) or not enabled() then
		return
	end
	local data = DataService:GetData(player)
	if not data or not data.Contracts then
		return
	end
	local instance, reason = ContractBoard.accept(data.Contracts, player.UserId, contractId, os.time())
	if not instance then
		Notify:FireClient(player, reason or "Can't accept that.", "bad")
	end
	send(player, data.Contracts)
end

local function onReroll(player: Player, category: unknown)
	if (category ~= "Daily" and category ~= "Weekly") or not canRequest(player) or not enabled() then
		return
	end
	local data = DataService:GetData(player)
	if not data or not data.Contracts then
		return
	end
	local board = ContractBoard.board(data.Contracts, player.UserId, category :: string, os.time())
	if board.Rerolls >= Contracts.FreeRerolls then
		local cost = Contracts.RerollGoldPerTier
		if not DataService:TrySpendGold(player, cost) then
			Notify:FireClient(player, `A reroll costs {cost} gold.`, "bad")
			return
		end
	end
	ContractBoard.reroll(data.Contracts, player.UserId, category :: string, os.time())
	send(player, data.Contracts)
end

-- Required settlement step (registered in Start; exposed for tests).
function ContractService:Settle(player: Player, data: any, summary: any)
	if not enabled() or not data.Contracts then
		return
	end
	local facts = {
		ExtractRuns = if summary.outcome == "Extracted" then 1 else 0,
		ExtractItems = if summary.outcome == "Extracted" then #(summary.items or {}) else 0,
	}
	local now = os.time()
	for _, instance in ContractBoard.progress(data.Contracts, facts, now) do
		payout(player, instance)
	end
	ContractBoard.prune(data.Contracts, now)
end

function ContractService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
	ReceiptService = registry.ReceiptService
	ProgressionService = registry.ProgressionService
end

function ContractService:Start()
	Net.get("RequestContractAccept").OnServerEvent:Connect(onAccept)
	Net.get("RequestContractReroll").OnServerEvent:Connect(onReroll)
	RaidService:OnSettle("Contracts", function(player: Player, data: any, summary: any)
		ContractService:Settle(player, data, summary)
	end)
	DataService:OnLoaded(function(player: Player, data: any)
		if enabled() and data.Contracts then
			ContractBoard.prune(data.Contracts, os.time())
			send(player, data.Contracts)
		end
	end)
end

return ContractService
