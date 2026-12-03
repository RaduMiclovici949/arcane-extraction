--!strict
-- Owner of the save's `Sigils` (Update 0.3 WP3, A11 Restoration Sigils):
--   { Credits, Armed, RunId, Items }
-- Inert while the RestorationSigils flag is off. Rules: Util/SigilRules.
--
--   RequestArmSigil(arm): outside a run, with a credit -> Armed.
--   RequestSigilState() -> SigilState({ credits, armed, cover, appraisal, price, ... })
--   RequestBuySigil(quotedPrice) (0.46 M6.S1): Tavern / Neighborhood, outside a
--   run: buys one credit for gold = ceil(30 % of the appraisal of what you
--   would bring now), covering exactly that appraisal, and arms it. The quote
--   is re-checked: a changed price refuses and sends the new quote.
--   Run start (armed, has a credit, not police): snapshot brought items.
--   Settlement step "Sigils" (exactly once, atomic, 0.25 H01): if this run
--   was covered, consume one credit; on death restore eligible lost items
--   (same uids) to the stash. Credits come from rewards / mock purchases
--   (WP7 / WP9) and gold (0.46). Each credit covers Config/Expedition.
-- SigilCoverage unless it was bought with an explicit coverage (Sigils.Bought).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local Shops = require(Shared.Config.Shops)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Expedition = require(Shared.Config.Expedition)
local ItemRules = require(Shared.Util.ItemRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local SigilRules = require(Util.SigilRules)
local RateLimit = require(Util.RateLimit)

local SigilService = {}

local DataService: any
local RaidService: any
local InventoryService: any
local Notify = Net.get("Notify")
local StateRemote = Net.get("SigilState")
local canRequest = RateLimit.new(1)
local canBuy = RateLimit.new(1)

local function enabled(): boolean
	return FeatureFlags.isEnabled("RestorationSigils")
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

local function valuation(item: any): number
	local price = ItemRules.sellPrice(item)
	if price then
		return price
	end
	local template = Items[item.id]
	return if template and template.goldValue then template.goldValue else 0
end

local function replacement(item: any): number
	local offer = Shops.TavernById[item.id]
	return if offer then offer.price else 0
end

-- 0.46 M6.S1: appraisal = max(replacement price, instance valuation)
local function valueOf(item: any): number
	return math.max(replacement(item), valuation(item))
end

-- What the player would bring into the next run (equipped + packed).
local function bringing(data: any): { any }
	local items = {}
	for _, item in data.Packed or {} do
		table.insert(items, item)
	end
	for key, slot in data.Equipped do
		if key == "Spells" then
			for _, item in slot do
				if item then
					table.insert(items, item)
				end
			end
		elseif slot then
			table.insert(items, slot)
		end
	end
	return items
end

local function quote(data: any): (number, number, number)
	local appraisal = SigilRules.appraise(bringing(data), replacement, valuation)
	local cover, price = SigilRules.goldQuote(appraisal)
	return appraisal, cover, price
end

local function replicate(player: Player, sigils: any)
	player:SetAttribute("SigilCredits", sigils.Credits)
	player:SetAttribute("SigilArmed", sigils.Armed)
end

local function sendState(player: Player)
	local data = DataService:GetData(player)
	local sigils = data and data.Sigils
	if not sigils then
		return
	end
	local appraisal, cover, price = quote(data)
	StateRemote:FireClient(player, {
		enabled = enabled(),
		credits = sigils.Credits,
		armed = sigils.Armed,
		nextCover = SigilRules.nextCover(sigils.Bought or {}, Expedition.SigilCoverage),
		appraisal = appraisal,
		cover = cover,
		price = price,
		goldPending = SigilRules.goldPending(sigils.Bought or {}),
		gold = data.Gold,
	})
end

local function onState(player: Player)
	if canRequest(player) then
		sendState(player)
	end
end

-- Validation order: types -> range -> rate limit -> loaded/flag/place -> rules
local function onBuy(player: Player, quoted: unknown)
	if typeof(quoted) ~= "number" or quoted ~= quoted or quoted < 0 or quoted > 1e7 then
		return
	end
	if not canBuy(player) or not enabled() then
		return
	end
	local kind = PlaceInfo.kind()
	local data = DataService:GetData(player)
	if (kind ~= "Tavern" and kind ~= "Neighborhood") or not data or not data.Sigils or data.Run then
		return
	end
	local sigils = data.Sigils
	sigils.Bought = sigils.Bought or {}
	if SigilRules.goldPending(sigils.Bought) > 0 then
		Notify:FireClient(player, Text.get("Sigil.UseYourGoldBought"), "bad")
		return
	end
	local _, cover, price = quote(data)
	if price <= 0 then
		Notify:FireClient(player, Text.get("Sigil.NothingYouWouldBring"), "bad")
		return
	end
	if price ~= quoted then
		Notify:FireClient(player, Text.get("Sigil.YourLoadoutChangedHere"), "info")
		sendState(player)
		return
	end
	if not DataService:TrySpendGold(player, price) then
		Notify:FireClient(player, Text.format("Sigil.ASigilForThis", { price = price }), "bad")
		return
	end
	sigils.Credits += 1
	table.insert(sigils.Bought, { Cover = cover, Gold = true })
	sigils.Armed = true
	replicate(player, sigils)
	sendState(player)
	Notify:FireClient(player, Text.format("Sigil.RestorationSigilBoughtAnd", { cover = cover }), "good")
end

local function owns(data: any, uid: string): boolean
	for _, item in data.Stash do
		if item.uid == uid then
			return true
		end
	end
	for _, list in { data.Packed or {}, data.Recovery and data.Recovery.Inbox or {} } do
		for _, item in list do
			if item.uid == uid then
				return true
			end
		end
	end
	for key, slot in data.Equipped do
		if key == "Spells" then
			for _, item in slot do
				if item and item.uid == uid then
					return true
				end
			end
		elseif slot and slot.uid == uid then
			return true
		end
	end
	return false
end

-- Validation order: types -> rate limit -> loaded/flag -> rules
local function onArm(player: Player, arm: unknown)
	if typeof(arm) ~= "boolean" or not canRequest(player) or not enabled() then
		return
	end
	local data = DataService:GetData(player)
	if not data or not data.Sigils or data.Run then
		return
	end
	if arm and data.Sigils.Credits <= 0 then
		Notify:FireClient(player, Text.get("Sigil.YouHaveNoRestoration"), "bad")
		return
	end
	data.Sigils.Armed = arm
	replicate(player, data.Sigils)
	sendState(player)
end

-- Run start: snapshot what the player brings (verified pre-entry ownership).
function SigilService:OnRunStarted(player: Player)
	if not enabled() then
		return
	end
	local data = DataService:GetData(player)
	local sigils = data and data.Sigils
	if not sigils or not sigils.Armed or sigils.Credits <= 0 or not data.Run or data.Run.Role == "Police" then
		return
	end
	local brought = {}
	for _, item in data.Run.Carried do
		table.insert(brought, deepCopy(item))
	end
	for key, slot in data.Equipped do
		if key == "Spells" then
			for _, item in slot do
				if item then
					table.insert(brought, deepCopy(item))
				end
			end
		elseif slot then
			table.insert(brought, deepCopy(slot))
		end
	end
	sigils.RunId = data.Run.Id
	sigils.Items = brought
end

-- Owner API: adds sigil credits (rewards, mock purchases). Doesn't yield,
-- so callers may use it inside a ReceiptService claim.
-- `cover` (optional): an explicit coverage for each credit (Robux bands).
function SigilService:AddCredits(player: Player, amount: number, cover: number?): boolean
	local data = DataService:GetData(player)
	if
		not data
		or not data.Sigils
		or type(amount) ~= "number"
		or amount ~= amount
		or amount <= 0
		or amount % 1 ~= 0
	then
		return false
	end
	data.Sigils.Credits += amount
	if cover then
		data.Sigils.Bought = data.Sigils.Bought or {}
		for _ = 1, amount do
			table.insert(data.Sigils.Bought, { Cover = cover, Gold = false })
		end
	end
	replicate(player, data.Sigils)
	return true
end

-- Required settlement step (registered in Start; exposed for tests).
function SigilService:Settle(player: Player, data: any, summary: any)
	local sigils = data.Sigils
	if not sigils or sigils.RunId == "" or sigils.RunId ~= summary.runId then
		return
	end
	sigils.Credits = math.max(0, sigils.Credits - 1)
	sigils.Armed = false
	sigils.Bought = sigils.Bought or {}
	local coverage = SigilRules.nextCover(sigils.Bought, Expedition.SigilCoverage)
	if #sigils.Bought > 0 then
		table.remove(sigils.Bought, 1)
	end
	while #sigils.Bought > sigils.Credits do
		table.remove(sigils.Bought, 1) -- never more covered credits than credits
	end
	local restored = 0
	if summary.outcome == "Died" then
		for _, item in SigilRules.restorable(sigils.Items, summary.items or {}, coverage, valueOf) do
			if not owns(data, item.uid) then
				InventoryService:Deliver(player, deepCopy(item), "Restoration Sigil") -- FB.14
				restored += 1
			end
		end
	end
	sigils.RunId = ""
	sigils.Items = {}
	replicate(player, sigils)
	if restored > 0 then
		Notify:FireClient(player, Text.format("Sigil.YourRestorationSigilRestored", { restored = restored }), "good")
	end
end

function SigilService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
	InventoryService = registry.InventoryService
end

function SigilService:Start()
	Net.get("RequestArmSigil").OnServerEvent:Connect(onArm)
	Net.get("RequestSigilState").OnServerEvent:Connect(onState)
	Net.get("RequestBuySigil").OnServerEvent:Connect(onBuy)
	RaidService:OnRunStarted(function(player)
		SigilService:OnRunStarted(player)
	end)
	RaidService:OnSettle("Sigils", function(player: Player, data: any, summary: any)
		SigilService:Settle(player, data, summary)
	end)
	DataService:OnLoaded(function(player: Player, data: any)
		if data.Sigils then
			replicate(player, data.Sigils)
		end
	end)
end

return SigilService
