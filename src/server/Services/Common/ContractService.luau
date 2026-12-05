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
local Text = require(Shared.Util.Text)
local ContractText = require(Shared.Util.ContractText)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local FieldBoard = require(Util.AuthoredContractBoard)
local QuestService: any
local CombatService: any
local ContractBoard = require(Util.ContractBoard)
local RateLimit = require(Util.RateLimit)

local ContractService = {}

local DataService: any
local RaidService: any
local ReceiptService: any
local ProgressionService: any
local UnlockService: any
local Notify = Net.get("Notify")
local Snapshot = Net.get("ContractSnapshot")
local canRequest = RateLimit.new(0.5)

local function enabled(): boolean
	return FeatureFlags.isEnabled("Contracts")
end

-- 0.48 (Language lane): the snapshot carries readable titles only. Saved
-- offers and active entries from before 0.48 may hold a template id as their
-- title; the copy sent to the client replaces it (the save is untouched).
local function shown(entries: { any }?): { any }
	local out = {}
	local list: { any } = entries or {}
	for index, entry in list do
		if typeof(entry) == "table" then
			local copy = table.clone(entry)
			if copy.title ~= nil or copy.id ~= nil then
				copy.title = ContractText.title(copy)
			end
			if copy.Template ~= nil then
				copy.Title = ContractText.title(copy)
			end
			out[index] = copy
		else
			out[index] = entry
		end
	end
	return out
end

local function send(player: Player, state: any)
	local now = os.time()
	if FeatureFlags.isEnabled("AuthoredWorld") then
		local data = DataService:GetData(player)
		FieldBoard.prune(data, now)
		local boards = {}
		for _, category in FieldBoard.categories do
			boards[category] = shown(FieldBoard.board(player, data, category, now, QuestService).offers)
		end
		Snapshot:FireClient(player, { fieldBoards = boards, active = shown(state.Active), max = Contracts.MaxActive })
		return
	end
	Snapshot:FireClient(player, {
		boards = {
			Daily = ContractBoard.board(state, player.UserId, "Daily", now).Offers,
			Weekly = ContractBoard.board(state, player.UserId, "Weekly", now).Offers,
		},
		active = shown(state.Active),
		max = Contracts.MaxActive,
	})
end

-- Pays a completed contract once. Runs inside the settlement step (no yield).
local completedCallbacks: { (Player, string, string) -> () } = {}

local function payout(player: Player, instance: any)
	local template = Contracts.ById[instance.Template]
	local result = ReceiptService:Claim(player, ContractBoard.receiptKey(instance), "Contract", function(save: any)
		if template.unlock then
			assert(
				UnlockService:Grant(player, template.unlock, nil) or save.Unlocks[template.unlock],
				"Career unlock refused"
			)
			save.Contracts.CareerDone = save.Contracts.CareerDone or {}
			save.Contracts.CareerDone[template.id] = true
			return
		end
		local ok = DataService:AddGold(player, template.reward.gold)
		if not ok then
			error("gold credit refused")
		end
		if ProgressionService and ProgressionService.AddXP then
			ProgressionService:AddXP(player, template.reward.xp, "Contract")
		end
	end)
	assert(result ~= "rejected", "Contract reward settlement was rejected")
	if result == "committed" then
		Notify:FireClient(player, Text.format("Contract.Complete", { value = ContractText.title(template) }), "good")
		for _, callback in completedCallbacks do
			task.spawn(callback, player, template.category, template.id)
		end
	end
end

-- 0.46: OnCompleted(fn(player, category, templateId)) after a contract reward
-- committed (season XP, MON.8; 0.47 G04 veteran shards read the template id).
function ContractService:OnCompleted(callback: (Player, string, string) -> ())
	table.insert(completedCallbacks, callback)
end

-- 0.47 G04: extra qualified run facts ("<kind>:<condition>" = count) for
-- conditioned (veteran) templates. A source is called inside the settlement
-- step with (player, data, summary) and must not yield; a failing source is
-- skipped (logged) so the ordinary facts still progress.
local factSources: { (Player, any, any) -> { [string]: number } } = {}
function ContractService:AddFactSource(source: (Player, any, any) -> { [string]: number })
	table.insert(factSources, source)
end

function ContractService:Refresh(player: Player)
	local data = DataService:GetData(player)
	if enabled() and data and data.Contracts then
		send(player, data.Contracts)
	end
end

local function onAccept(player: Player, contractId: unknown)
	if typeof(contractId) ~= "string" or #contractId > 64 or not canRequest(player) or not enabled() then
		return
	end
	local data = DataService:GetData(player)
	if not data or not data.Contracts then
		return
	end
	if FeatureFlags.isEnabled("AuthoredWorld") then
		if not FieldBoard.accept(player, data, contractId, os.time(), QuestService) then
			Notify:FireClient(player, Text.get("Contract.ThisOfferIsNo"), "bad")
		end
		send(player, data.Contracts)
		return
	end
	local instance, reason = ContractBoard.accept(data.Contracts, player.UserId, contractId, os.time())
	if not instance then
		Notify:FireClient(player, reason or Text.get("Contract.CantAcceptThat"), "bad")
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
	if FeatureFlags.isEnabled("AuthoredWorld") then
		local now = os.time()
		local board = FieldBoard.board(player, data, category, now, QuestService)
		local tier = 1
		for _, offer in board.offers do
			tier = math.max(tier, offer.tier or 1)
		end
		if
			board.version >= Contracts.FreeRerolls
			and not DataService:TrySpendGold(player, Contracts.RerollGoldPerTier * tier)
		then
			return
		end
		FieldBoard.board(player, data, category, now, QuestService, true)
		send(player, data.Contracts)
		return
	end
	local board = ContractBoard.board(data.Contracts, player.UserId, category :: string, os.time())
	if board.Rerolls >= Contracts.FreeRerolls then
		local cost = Contracts.RerollGoldPerTier
		if not DataService:TrySpendGold(player, cost) then
			Notify:FireClient(player, Text.format("Contract.ARerollCostsGold", { cost = cost }), "bad")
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
	local facts: { [string]: number } = {
		ExtractRuns = if summary.outcome == "Extracted" then 1 else 0,
		Kills = summary.contractKills or 0,
		ExtractItems = if summary.outcome == "Extracted" then #(summary.items or {}) else 0,
	}
	for _, source in factSources do
		local ok, extra = pcall(source, player, data, summary)
		if ok and type(extra) == "table" then
			for key, count in extra do
				if string.find(key, ":", 1, true) and type(count) == "number" and count > 0 then
					facts[key] = (facts[key] or 0) + count
				end
			end
		elseif not ok then
			warn(`[ContractService] fact source failed: {extra}`)
		end
	end
	local now = os.time()
	for _, instance in
		ContractBoard.progress(data.Contracts, facts, now, if summary.role ~= "Police" then summary.mapId else nil)
	do
		payout(player, instance)
	end
	ContractBoard.prune(data.Contracts, now)
end

function ContractService:Init(registry)
	DataService = registry.DataService
	QuestService = registry.QuestService
	CombatService = registry.CombatService
	RaidService = registry.RaidService
	ReceiptService = registry.ReceiptService
	ProgressionService = registry.ProgressionService
	UnlockService = registry.UnlockService
end

function ContractService:Start()
	if enabled() then
		CombatService:OnKilled(function(humanoid: Humanoid, killer: Player?)
			local run = killer and RaidService:GetRun(killer)
			if run and humanoid.Parent and humanoid.Parent:GetAttribute("EnemyType") then
				run.ContractKills = (run.ContractKills or 0) + 1
			end
		end)
	end
	Net.get("RequestContractAccept").OnServerEvent:Connect(onAccept)
	Net.get("RequestContractReroll").OnServerEvent:Connect(onReroll)
	RaidService:OnSettle("Contracts", function(player: Player, data: any, summary: any)
		ContractService:Settle(player, data, summary)
	end, function(player: Player)
		ContractService:Refresh(player)
	end)
	DataService:OnLoaded(function(player: Player, data: any)
		if enabled() and data.Contracts then
			ContractBoard.prune(data.Contracts, os.time())
			send(player, data.Contracts)
		end
	end)
end

return ContractService
