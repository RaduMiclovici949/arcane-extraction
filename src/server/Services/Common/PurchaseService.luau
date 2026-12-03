--!strict
-- Owner of the save's `Entitlements` (Update 0.3 WP9). MOCK ONLY: there is
-- no Marketplace receipt callback and no purchase prompt anywhere in the
-- game (A24; tests/Monetization03 enforces it). Studio-only: ServerStorage.
-- DebugMockPurchase:Fire(player, sku, receiptId, policy?) runs the same path a
-- real receipt will: ReceiptService "purchase:<receipt>" (exactly once) +
-- Util/Entitlements (caps, policy, pending, history).
-- Inert while the Monetization flag is off.

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)
local Products = require(ReplicatedStorage.Shared.Config.Products)
local Entitlements = require(script.Parent.Parent.Parent.Util.Entitlements)
local Net = require(ReplicatedStorage.Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)
local canMockBuy = RateLimit.new(1)

local PurchaseService = {}

local DataService: any
local ReceiptService: any
local SigilService: any

-- Policy facts. Real values come from PolicyService when purchases go live;
-- mock defaults allow everything except what a test passes in.
local DEFAULT_POLICY: Entitlements.Policy = { purchasesAllowed = true, paidRandomItemsAllowed = true }

function PurchaseService:MockPurchase(
	player: Player,
	sku: string,
	receipt: string,
	policy: Entitlements.Policy?
): string
	if not FeatureFlags.isEnabled("Monetization") then
		return "Rejected"
	end
	local data = DataService:GetData(player)
	if not data or not data.Entitlements then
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
	return result
end

function PurchaseService:Init(registry)
	DataService = registry.DataService
	ReceiptService = registry.ReceiptService
	SigilService = registry.SigilService
end

function PurchaseService:Start()
	-- Studio-only mock buy from the menu (never registered in live servers)
	if RunService:IsStudio() and FeatureFlags.isEnabled("Monetization") then
		local counter = 0
		Net.get("RequestMockPurchase").OnServerEvent:Connect(function(player: Player, sku: unknown)
			if typeof(sku) == "string" and #sku <= 40 and canMockBuy(player) then
				counter += 1
				local result = PurchaseService:MockPurchase(player, sku, `studio-{player.UserId}-{os.time()}-{counter}`)
				Net.get("Notify"):FireClient(player, `Mock purchase {sku}: {result}`, "info")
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
		hook.OnInvoke = function(player: Player, sku: string, receipt: string, policy: any)
			return PurchaseService:MockPurchase(player, sku, receipt, policy)
		end
		hook.Parent = ServerStorage
	end
end

return PurchaseService
