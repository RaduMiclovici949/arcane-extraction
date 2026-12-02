--!strict
-- Owns selling to in-map merchants (DESIGN §7).
--
--   * Prices come from ItemRules.sellPrice: valuables at their goldValue,
--     unbound spell tomes at a share of theirs, never bound (free starting)
--     items, so there is no way to turn free gear into gold.
--   * Gold is paid as CARRIED coins (Run.CarriedGold): banked only on
--     extraction, lost on death.
--   * A completed sale turns a Ghost Red (0.45 F02); an empty bag, police or
--     a failed sale change nothing. Merchants only trade in expedition maps:
--     ordinary loot can't be liquidated in the Tavern or a neighborhood.
--
-- Map setup: a BasePart tagged "Merchant" (or a Model tagged "Merchant" with
-- a PrimaryPart). One prompt sells every sellable item in the bag.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ItemRules = require(Shared.Util.ItemRules)
local Items = require(Shared.Config.Items)
local Sets = require(Shared.Config.Sets)
local Rarity = require(Shared.Config.Rarity)
local Maps = require(Shared.Config.Maps)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Prompts = require(script.Parent.Parent.Parent.Util.Prompts)

local MerchantService = {}

local StateService
local GearService: any
local RaidService
local InventoryService
local QuestService: any
local DataService: any
local registered: { [Instance]: boolean } = {}

local Notify = Net.get("Notify")

local function onSell(player: Player): boolean
	if PlaceInfo.kind() ~= "Map" or not RaidService:IsInRun(player) or StateService:IsPolice(player) then
		return false -- expedition maps only; police don't trade
	end
	local sold: { any } = InventoryService:TakeSellableFromBag(player)
	if #sold == 0 then
		Notify:FireClient(
			player,
			"Nothing to sell. Merchants buy valuables and spell tomes (free starting items can't be sold).",
			"info"
		)
		return false
	end

	local total = 0
	for _, item in sold do
		total += ItemRules.sellPrice(item) or 0
	end
	-- Collection sets (Config/Sets): every piece in this sale = bonus on them
	local soldIds: { [string]: boolean } = {}
	for _, item in sold do
		soldIds[item.id] = true
	end
	local setNames: { string } = {}
	for _, set in Sets do
		local complete = true
		for _, id in set.items do
			complete = complete and soldIds[id] == true
		end
		if complete then
			for _, id in set.items do
				for _, item in sold do
					if item.id == id then
						total += math.floor((ItemRules.sellPrice(item) or 0) * Rarity.SetBonus)
						break
					end
				end
			end
			table.insert(setNames, set.displayName)
		end
	end
	if #setNames > 0 then
		Notify:FireClient(player, `Set bonus: {table.concat(setNames, ", ")}!`, "good")
	end
	-- Items were removed from the bag in the same step as computing the price,
	-- so they can't be sold twice.
	total = math.floor(total * GearService:Get(player, "sellPrice")) -- Merchant's Coin
	if total > 0 then
		RaidService:AddCarriedGold(player, total)
	end
	StateService:MakeRed(player, "sold to a merchant")
	Notify:FireClient(player, `Sold {#sold} item(s) for {total} coins. Extract to bank them!`, "good")
	return total > 0
end

-- Called only by the live event broker after its personal clue and distance checks.
function MerchantService:SellAtWindow(player: Player, guid: string, region: string): boolean
	if not onSell(player) then
		return false
	end
	if region == "S" then
		local id = "HAND.009"
		local active = QuestService:AuthoredInstanceId(player, id)
		if active then
			QuestService:RecordAuthored(player, id, {
				characterId = player.UserId,
				questInstanceId = active,
				targetId = "S.D07.goal.HAND.009.1",
				source = "market.sale_settle",
				receiptId = guid,
				at = os.time(),
				fields = { saleReceiptId = guid, stockWindowId = guid, merchantId = "S.N07" },
				verifiedConstraints = { market = true, conditions = true },
			})
		end
	end
	return true
end

function MerchantService:BuyVeiledStock(player: Player, id: string, price: number): boolean
	if StateService:IsPolice(player) or not RaidService:IsInRun(player) then
		return false
	end
	if
		InventoryService:GetFreeBagSlots(player) < ItemRules.slotsOf({ id = id })
		or not DataService:TrySpendGold(player, price)
	then
		Notify:FireClient(player, "Check your gold and bag space.", "bad")
		return false
	end
	local item = InventoryService:CreateIntoBag(player, id)
	if not item then
		DataService:AddGold(player, price)
		return false
	end
	StateService:MakeRed(player, "traded at the Veiled Exchange")
	Notify:FireClient(player, `Bought {Items[id].displayName} for {price} gold.`, "good")
	return true
end

function MerchantService:BindScheduled(model: Model)
	local root = model.PrimaryPart
	if not root then
		return
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local prompt = Prompts.create(root, {
		actionText = "Sell valuables",
		objectText = if humanoid then humanoid.DisplayName else "Merchant",
		holdDuration = 0.5,
		maxDistance = Maps.InteractRange,
		keyCode = Enum.KeyCode.F,
	})
	local function update()
		prompt.Enabled = model:GetAttribute("Activity") == "work"
	end
	model:GetAttributeChangedSignal("Activity"):Connect(update)
	update()
	Prompts.onTriggered(prompt, function(player)
		if model:GetAttribute("Activity") == "work" then
			onSell(player)
		end
	end)
end

local function register(instance: Instance)
	if registered[instance] then
		return
	end
	local part: BasePart? = nil
	if instance:IsA("BasePart") then
		part = instance
	elseif instance:IsA("Model") then
		part = instance.PrimaryPart
	end
	if not part then
		warn(`[MerchantService] {instance:GetFullName()} must be a BasePart or a Model with a PrimaryPart`)
		return
	end
	registered[instance] = true
	local prompt = Prompts.create(part, {
		actionText = "Sell valuables",
		objectText = "Merchant",
		holdDuration = 0.5,
		maxDistance = Maps.InteractRange,
	})
	Prompts.onTriggered(prompt, onSell)
end

function MerchantService:Init(registry)
	QuestService = registry.QuestService
	DataService = registry.DataService
	StateService = registry.StateService
	GearService = registry.GearService
	RaidService = registry.RaidService
	InventoryService = registry.InventoryService
end

function MerchantService:Start()
	CollectionService:GetInstanceAddedSignal(MapTags.Merchant):Connect(register)
	for _, instance in CollectionService:GetTagged(MapTags.Merchant) do
		register(instance)
	end
end

return MerchantService
