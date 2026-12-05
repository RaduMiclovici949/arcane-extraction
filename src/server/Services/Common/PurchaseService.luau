--!strict
-- Owner of the save's `Entitlements` (Update 0.3 WP9). MOCK ONLY: there is
-- no Marketplace receipt callback and no purchase prompt anywhere in the
-- game (A24; tests/Monetization03 enforces it). Studio-only: ServerStorage.
-- DebugMockPurchase:Fire(player, sku, receiptId, policy?) runs the same path a
-- real receipt will: ReceiptService "purchase:<receipt>" (exactly once) +
-- Util/Entitlements (caps, policy, pending, history).
-- Inert while the Monetization flag is off.
-- 0.47 G-dual (still mock, OB-G-66): DualEarlyAccess removes the Ascension V
-- gate of the dual secondary (IdentityService:CanBuyEarlyAccess); live sales
-- wait for A24.
-- 0.46 WP16 (still mock): gold packs (weekly cap), kits, boosts (online
-- time only), instant research, guaranteed forge, paid cosmetics, the
-- founder bundle listing; purchase history + a 30-day spending limit the
-- player sets (RequestPurchaseHistory / RequestSetSpendLimit, M12.13).

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)
local Products = require(ReplicatedStorage.Shared.Config.Products)
local Entitlements = require(script.Parent.Parent.Parent.Util.Entitlements)
local MonetizationRules = require(script.Parent.Parent.Parent.Util.MonetizationRules)
local Players = game:GetService("Players")
local Net = require(ReplicatedStorage.Shared.Net)
local Text = require(ReplicatedStorage.Shared.Util.Text)
local DisplayNames = require(ReplicatedStorage.Shared.Util.DisplayNames)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)
local canMockBuy = RateLimit.new(1)

local PurchaseService = {}
PurchaseService.OptionalDependencies = { "ResearchService" }

local DataService: any
local ReceiptService: any
local SigilService: any
local IdentityService: any
local InventoryService: any
local UnlockService: any
local EnhancementService: any
local ResearchService: any
local TutorialService: any
local canHistory = RateLimit.new(0.5)

-- Policy facts. Real values come from PolicyService when purchases go live;
-- mock defaults allow everything except what a test passes in.
local DEFAULT_POLICY: Entitlements.Policy = { purchasesAllowed = true, paidRandomItemsAllowed = true }

-- Why this product can't be bought right now (nil = it can).
function PurchaseService:Precheck(player: Player, sku: string, args: any?): string?
	local data = DataService:GetData(player)
	local product = Products.BySku[sku]
	if not data or not data.Entitlements or not product then
		return Text.get("Language.Purchase.Unknown")
	end
	if product.available == false then
		return Text.get("Language.Purchase.NotYet")
	end
	-- MON.10 (0.46 WP16): no store during the staged tutorial
	if
		not Entitlements.canPrompt(
			{ inTutorial = TutorialService ~= nil and TutorialService:InTutorial(player) },
			DEFAULT_POLICY
		)
	then
		return Text.get("Tutorial.NoShop")
	end
	local limit = data.Entitlements.Balances.SpendLimit or 0
	local spent = MonetizationRules.spentLast30(data.Entitlements.History, os.time())
	if not MonetizationRules.spendAllowed(limit, spent, product.displayPrice) then
		return Text.format("Language.Purchase.SpendLimit", { limit = limit })
	end
	if product.kind == "Gold" and not MonetizationRules.goldPackAllowed(data.Entitlements.History, os.time(), sku) then
		return Text.format("Language.Purchase.GoldLimit", { amount = Products.PaidGoldPerWeek })
	end
	if product.kind == "Boost" and (data.Entitlements.Balances[product.grants] or 0) > 0 then
		return Text.get("Language.Purchase.BoostRunning")
	end
	if product.grants == "IdentitySwitch" then
		local why = IdentityService and IdentityService:CanSwitch(player, args)
		if why or not IdentityService then
			return why or Text.get("Language.Purchase.IdentitiesOff")
		end
	end
	if product.grants == "PathUnlock" or product.grants == "PathRandom" then
		local pathId = if product.grants == "PathUnlock" and type(args) == "table" then args.path else nil
		if product.grants == "PathUnlock" and type(pathId) ~= "string" then
			return Text.get("Language.Purchase.ChoosePath")
		end
		local why = IdentityService and IdentityService:CanUnlockPaid(player, pathId)
		if why or not IdentityService then
			return why or Text.get("Language.Purchase.IdentitiesOff")
		end
	end
	-- A08 guaranteed lineage (MOCK): one chosen lineage of the product's rarity
	if product.grants == "LineageGuaranteed" then
		local lineageId = if type(args) == "table" then args.lineageId else nil
		if type(lineageId) ~= "string" then
			return Text.get("Purchase.ChooseALineage")
		end
		local why = IdentityService and IdentityService:CanGrantLineage(player, lineageId, product.rarity)
		if why or not IdentityService then
			return why or Text.get("Language.Purchase.IdentitiesOff")
		end
	end
	-- 0.47 G-dual (founder A3, MOCK): early access to the dual secondary
	if product.grants == "DualEarlyAccess" then
		local why = IdentityService and IdentityService:CanBuyEarlyAccess(player)
		if why or not IdentityService then
			return why or Text.get("Language.Purchase.IdentitiesOff")
		end
	end
	if product.grants == "ResearchInstant" and not (ResearchService and ResearchService:CanFinishNow(player)) then
		return Text.get("Language.Purchase.StartResearch")
	end
	if product.grants == "ForgeRank" then
		local uid = type(args) == "table" and args.uid
		if type(uid) ~= "string" then
			return Text.get("Language.Purchase.ChooseItem")
		end
		local ok, reason = EnhancementService:CanForge(player, uid)
		if not ok then
			return reason
		end
	end
	return nil
end

-- Delivery inside the purchase claim (items, research, forge). Errors roll
-- the whole claim back, so nothing is granted twice or half.
local function deliver(player: Player, d: any, product: any, args: any?)
	local key = `Deliver:{product.sku}`
	if (d.Entitlements.Balances[key] or 0) <= 0 then
		return
	end
	d.Entitlements.Balances[key] = nil
	if product.kind == "Kit" then
		for _, templateId in product.items or {} do
			local item = InventoryService:CreateItem(templateId)
			if not item then
				error(`kit item {templateId} missing`)
			end
			item.paid = true -- M12.4: bought with Robux (no gifting); lost on death normally
			InventoryService:Deliver(player, item, "Purchase") -- FB.14
		end
	elseif product.grants == "ResearchInstant" then
		if not ResearchService or not ResearchService:FinishNow(player) then
			error("no research to finish")
		end
	elseif product.grants == "ForgeRank" then
		if not EnhancementService:GuaranteedStep(player, args.uid) then
			error("forge refused")
		end
	elseif product.grants == "IdentitySwitch" then
		if not IdentityService:Switch(player, args) then
			error("switch refused")
		end
	elseif product.grants == "PathUnlock" then
		if not IdentityService:GrantPath(player, args.path) then
			error("path refused")
		end
	elseif product.grants == "PathRandom" then
		if not IdentityService:GrantPath(player, nil) then
			error("path refused")
		end
	elseif product.grants == "LineageGuaranteed" then
		if not IdentityService:GrantLineage(player, args.lineageId, product.rarity) then
			error("lineage refused")
		end
	end
end

function PurchaseService:MockPurchase(
	player: Player,
	sku: string,
	receipt: string,
	policy: Entitlements.Policy?,
	args: any?
): string
	if not FeatureFlags.isEnabled("Monetization") then
		return "Rejected"
	end
	local data = DataService:GetData(player)
	if not data or not data.Entitlements then
		return "Rejected"
	end
	if PurchaseService:Precheck(player, sku, args) then
		return "Rejected"
	end
	-- MON.4: paid random unlocks only where the policy allows paid random items
	local eligible = policy or DEFAULT_POLICY
	if Products.BySku[sku] and Products.BySku[sku].random and not eligible.paidRandomItemsAllowed then
		return "Rejected"
	end
	-- 0.46 A06: a vitality upgrade that adds nothing under the shared cap is denied
	local product = Products.BySku[sku]
	if product and (product.grants == "MaxHealth5" or product.grants == "MaxMana5") then
		local rank = data.Ascension and data.Ascension.Rank or 0
		local before, after = Entitlements.vitalityPreview(data.Entitlements, rank, sku)
		if after <= before then
			return "Rejected"
		end
	end
	local result = "Rejected"
	local outcome = ReceiptService:Claim(player, `purchase:{receipt}`, "Purchase", function(d: any)
		result = Entitlements.fulfil(d.Entitlements, receipt, sku, policy or DEFAULT_POLICY, os.time(), true)
		if result == "Granted" and product then
			deliver(player, d, product, args)
			local gold = d.Entitlements.Balances.Gold
			if gold and gold > 0 then
				if not DataService:AddGold(player, gold) then
					error("gold credit refused")
				end
				d.Entitlements.Balances.Gold = 0
			end
			if product.kind == "Cosmetic" or product.kind == "Decor" then -- Decor: 0.46 WP11 themes / furniture
				UnlockService:Grant(player, product.grants, nil)
			end
		end
		-- 0.46 M6.S1: a band credit carries its coverage to SigilService
		local band = d.Entitlements.Balances.SigilBand
		if band and band > 0 and product and product.cover and result == "Granted" then
			if not SigilService:AddCredits(player, band, product.cover) then
				error("sigil credit refused")
			end
			d.Entitlements.Balances.SigilBand = 0
		end
		local sigils = d.Entitlements.Balances.Sigils
		if sigils and sigils > 0 then
			-- sigil packs go to their owner (SigilService), not stored twice
			if not SigilService:AddCredits(player, sigils) then
				error("sigil credit refused")
			end
			d.Entitlements.Balances.Sigils = 0
		end
	end)
	if outcome == "duplicate" then
		return "Duplicate"
	end
	if outcome ~= "committed" then
		-- 0.45 AE-SEC-005: the claim was rolled back, so nothing was granted,
		-- whatever the inner fulfilment said before the rollback.
		return "Rejected"
	end
	player:SetAttribute("SpellSlotsPaid", Entitlements.count(data.Entitlements, "ExtraSpellSlot"))
	if result == "Granted" and IdentityService then
		-- every identity-facing balance (rolls, Aether Shards, lineages, the
		-- 0.47 G-dual picker) is shown fresh at once, never stale until the
		-- next unrelated identity change (0.48 final corrections)
		IdentityService:SendSnapshot(player)
	end
	return result
end

-- 0.46 M6.2: earned Aether Shards (achievements / prestige) into the same
-- balance paid shards use. Doesn't yield: call it inside a ReceiptService claim.
-- A09: spend Aether Shards (earned or bought) on a deterministic lineage.
-- Doesn't yield. False when the balance is short.
function PurchaseService:SpendShards(player: Player, amount: number): boolean
	local data = DataService:GetData(player)
	local balances = data and data.Entitlements and data.Entitlements.Balances
	if not balances or type(amount) ~= "number" or amount <= 0 or (balances.AetherShards or 0) < amount then
		return false
	end
	balances.AetherShards -= amount
	return true
end

function PurchaseService.AddEarnedShards(data: any, amount: number)
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount % 1 ~= 0 then
		error("bad shard amount")
	end
	local balances = data.Entitlements.Balances
	balances.AetherShards = (balances.AetherShards or 0) + amount
end

local function sendHistory(player: Player)
	local data = DataService:GetData(player)
	if not data or not data.Entitlements then
		return
	end
	local rows = {}
	for i = #data.Entitlements.History, math.max(1, #data.Entitlements.History - 49), -1 do
		local entry = data.Entitlements.History[i]
		local product = Products.BySku[entry.Sku]
		table.insert(rows, {
			sku = entry.Sku,
			at = entry.At,
			result = entry.Result,
			price = product and product.displayPrice or 0,
		})
	end
	local now = os.time()
	Net.get("PurchaseHistory"):FireClient(player, {
		rows = rows,
		spent30 = MonetizationRules.spentLast30(data.Entitlements.History, now),
		limit = data.Entitlements.Balances.SpendLimit or 0,
		paidGoldWeek = MonetizationRules.paidGoldLastWeek(data.Entitlements.History, now),
		boostXP = data.Entitlements.Balances.BoostXP or 0,
		boostMastery = data.Entitlements.Balances.BoostMastery or 0,
		club = MonetizationRules.clubActive(data.Entitlements, now),
	})
end

-- Owner API for non-purchase balances kept in Entitlements.Balances
-- (season XP counters). Doesn't yield.
function PurchaseService:GetBalance(player: Player, key: string): number
	local data = DataService:GetData(player)
	return data and data.Entitlements and data.Entitlements.Balances[key] or 0
end

function PurchaseService:SetBalance(player: Player, key: string, value: number)
	local data = DataService:GetData(player)
	if data and data.Entitlements and type(value) == "number" and value == value and value >= 0 then
		data.Entitlements.Balances[key] = value
	end
end

function PurchaseService:PassActive(player: Player, id: string): boolean
	local data = DataService:GetData(player)
	return data ~= nil and data.Entitlements ~= nil and Entitlements.active(data.Entitlements, id, os.time())
end

function PurchaseService:Init(registry)
	DataService = registry.DataService
	ReceiptService = registry.ReceiptService
	SigilService = registry.SigilService
	InventoryService = registry.InventoryService
	UnlockService = registry.UnlockService
	EnhancementService = registry.EnhancementService
	ResearchService = registry.ResearchService
	IdentityService = registry.IdentityService
	TutorialService = registry.TutorialService
end

function PurchaseService:Start()
	-- M12.13: history and a 30-day spending limit (mock, Monetization flag)
	Net.get("RequestPurchaseHistory").OnServerEvent:Connect(function(player: Player)
		if canHistory(player) and FeatureFlags.isEnabled("Monetization") then
			sendHistory(player)
		end
	end)
	Net.get("RequestSetSpendLimit").OnServerEvent:Connect(function(player: Player, limit: unknown)
		if typeof(limit) ~= "number" or limit ~= limit or limit < 0 or limit > 100000 or limit % 1 ~= 0 then
			return
		end
		local data = canHistory(player) and DataService:GetData(player)
		if data and data.Entitlements then
			data.Entitlements.Balances.SpendLimit = if limit > 0 then limit else nil
			sendHistory(player)
		end
	end)
	-- M12.5: boosts only count down while the player is online
	task.spawn(function()
		while true do
			task.wait(30)
			for _, player in Players:GetPlayers() do
				local data = DataService:GetData(player)
				if data and data.Entitlements then
					MonetizationRules.tickBoosts(data.Entitlements, 30)
				end
			end
		end
	end)
	-- Studio-only mock buy from the menu (never registered in live servers)
	if RunService:IsStudio() and FeatureFlags.isEnabled("Monetization") then
		local counter = 0
		Net.get("RequestMockPurchase").OnServerEvent:Connect(function(player: Player, sku: unknown, args: unknown)
			if typeof(sku) == "string" and #sku <= 40 and canMockBuy(player) then
				local clean: any = nil
				if typeof(args) == "table" then
					local raw = args :: any
					if typeof(raw.uid) == "string" and #raw.uid <= 64 then
						clean = { uid = raw.uid }
					elseif typeof(raw.path) == "string" and #raw.path <= 40 then
						clean = { path = raw.path }
					elseif typeof(raw.lineageId) == "string" and #raw.lineageId <= 40 then
						clean = { lineageId = raw.lineageId }
					elseif typeof(raw.lineage) == "number" and raw.lineage == raw.lineage and raw.lineage % 1 == 0 then
						clean = { lineage = raw.lineage }
					end
				end
				local why = PurchaseService:Precheck(player, sku, clean)
				if why then
					Net.get("Notify"):FireClient(
						player,
						Text.format(
							"Language.Purchase.CantBuy",
							{ product = DisplayNames.product(sku), why = DisplayNames.reason(why) }
						),
						"bad"
					)
					return
				end
				counter += 1
				local result = PurchaseService:MockPurchase(
					player,
					sku,
					`studio-{player.UserId}-{os.time()}-{counter}`,
					nil,
					clean
				)
				Net.get("Notify"):FireClient(
					player,
					Text.format("Language.Purchase.Done", {
						product = DisplayNames.product(sku),
						result = Text.get(`Language.Purchase.Result.{result}`),
					}),
					"info"
				)
				sendHistory(player)
			end
		end)
		for _, p in game:GetService("Players"):GetPlayers() do
			p:SetAttribute("MockShop", true)
		end
		game:GetService("Players").PlayerAdded:Connect(function(p)
			p:SetAttribute("MockShop", true)
		end)
	end
	if RunService:IsStudio() and FeatureFlags.isEnabled("Monetization") then
		local hook = Instance.new("BindableFunction")
		hook.Name = "DebugMockPurchase"
		hook.OnInvoke = function(player: Player, sku: string, receipt: string, policy: any, args: any)
			return PurchaseService:MockPurchase(player, sku, receipt, policy, args)
		end
		hook.Parent = ServerStorage
	end
end

return PurchaseService
