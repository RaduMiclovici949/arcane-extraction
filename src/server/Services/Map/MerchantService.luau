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
-- 0.48 WP06 (Loot048, PX04-52): that one-prompt sale keeps favorites and
-- irreplaceable items (certificates, the intro keepsake) in the bag and says
-- how many it kept (Shared/Util/ItemCard.bulkProtected). Flag off = 0.46.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ItemRules = require(Shared.Util.ItemRules)
local Text = require(Shared.Util.Text)
local Items = require(Shared.Config.Items)
local BulkQuote = require(Shared.Util.BulkQuote)
local ItemCard = require(Shared.Util.ItemCard)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local SaleRules = require(script.Parent.Parent.Parent.Util.SaleRules)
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
local TutorialService: any
local FavoriteService: any
local registered: { [Instance]: boolean } = {}

local Notify = Net.get("Notify")

local finishSale: (Player, { any }) -> boolean

local function canSell(player: Player): boolean
	if PlaceInfo.kind() ~= "Map" then
		return false -- expedition maps only (F02)
	end
	if TutorialService and StateService:IsGhost(player) and TutorialService:CrimeLocked(player) then
		return false -- 0.46 WP16: a sale turns a Ghost Red; the tutorial decision comes first
	end
	return RaidService:IsInRun(player) == true and StateService:IsPolice(player) ~= true
end

local function onSell(player: Player): boolean
	if not canSell(player) then
		return false -- expedition maps only; police don't trade
	end
	local skip: ((any) -> boolean)? = nil
	local kept = 0
	if FeatureFlags.isEnabled("Loot048") then
		local favorites = if FavoriteService then FavoriteService:Get(player) else {}
		skip = function(item: any): boolean
			if ItemRules.sellPrice(item) and ItemCard.bulkProtected(item, { favorites = favorites }) then
				kept += 1
				return true
			end
			return false
		end
	end
	local sold: { any } = InventoryService:TakeSellableFromBag(player, skip)
	if kept > 0 then
		Notify:FireClient(player, Text.format("Merchant.KeptProtected", { count = kept }), "info")
	end
	return finishSale(player, sold)
end

-- Pays for items already taken out of the bag (one step, so nothing is sold twice).
finishSale = function(player: Player, sold: { any }): boolean
	if #sold == 0 then
		Notify:FireClient(player, Text.get("Merchant.NothingToSellMerchants"), "info")
		return false
	end

	-- Collection sets (Config/Sets) and Merchant's Coin (SaleRules)
	local total, setNames = SaleRules.total(sold, GearService:Get(player, "sellPrice"))
	if #setNames > 0 then
		Notify:FireClient(player, Text.format("Merchant.SetBonus", { concat = table.concat(setNames, ", ") }), "good")
	end
	if total > 0 then
		RaidService:AddCarriedGold(player, total)
	end
	StateService:MakeRed(player, "sold to a merchant")
	Notify:FireClient(player, Text.format("Merchant.SoldItemSFor", { soldCount = #sold, total = total }), "good")
	return total > 0
end

-- 0.46 FD42.27.a / QOL.8: choose what to sell. A second prompt at each
-- merchant ("Choose items") opens a sale session; quotes and the sale need
-- that session (2 min) and the player still standing at that merchant.
local sessions: { [Player]: { part: BasePart, at: number } } = {}
local SESSION_SECONDS = 120

local function openSession(player: Player, part: BasePart)
	if not canSell(player) then
		return
	end
	sessions[player] = { part = part, at = os.clock() }
	Net.get("BulkOpen"):FireClient(player, "Sell")
end

local function inSession(player: Player): boolean
	local session = sessions[player]
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return session ~= nil
		and os.clock() - session.at <= SESSION_SECONDS
		and session.part.Parent ~= nil
		and root ~= nil
		and (root.Position - session.part.Position).Magnitude <= Maps.InteractRange + 6
end

function MerchantService:QuoteSale(
	player: Player,
	uids: { string },
	questItems: { [string]: boolean }?
): BulkQuote.Quote?
	if not canSell(player) or not inSession(player) then
		return nil
	end
	local carried = InventoryService:GetCarried(player)
	local first = BulkQuote.build("Sell", carried, uids, {
		value = function(item: any)
			return ItemRules.sellPrice(item)
		end,
		reason = "merchants don't buy it",
		questItems = questItems,
	})
	local chosen = {}
	for _, line in first.lines do
		for _, item in carried do
			if item.uid == line.uid then
				table.insert(chosen, item)
			end
		end
	end
	local total, setNames = SaleRules.total(chosen, GearService:Get(player, "sellPrice"))
	local quote = BulkQuote.build("Sell", carried, uids, {
		value = function(item: any)
			return ItemRules.sellPrice(item)
		end,
		reason = "merchants don't buy it",
		questItems = questItems,
	}, { gold = total, sets = table.concat(setNames, ", "), turnsRed = not RaidService:IsRed(player) })
	return quote
end

-- Sells exactly the quoted items; refused (nil) when the quote changed.
function MerchantService:SellSelected(
	player: Player,
	uids: { string },
	version: string,
	questItems: { [string]: boolean }?
): BulkQuote.Quote?
	local quote = MerchantService:QuoteSale(player, uids, questItems)
	if not quote or quote.version ~= version or quote.blocked then
		return quote
	end
	local wanted: { string } = {}
	for _, line in quote.lines do
		table.insert(wanted, line.uid)
	end
	local sold = InventoryService:TakeFromBagUids(player, wanted)
	if #sold ~= #wanted then
		-- can't happen without a yield in between; give back what was taken
		for _, item in sold do
			InventoryService:AddToBag(player, item)
		end
		return nil
	end
	finishSale(player, sold)
	sessions[player] = nil
	return nil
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
	if TutorialService and StateService:IsGhost(player) and TutorialService:CrimeLocked(player) then
		return false -- 0.46 WP16: the Veiled Exchange turns a Ghost Red; tutorial decision first
	end
	if
		InventoryService:GetFreeBagSlots(player) < ItemRules.slotsOf({ id = id })
		or not DataService:TrySpendGold(player, price)
	then
		Notify:FireClient(player, Text.get("Merchant.CheckYourGoldAnd"), "bad")
		return false
	end
	local item = InventoryService:CreateIntoBag(player, id)
	if not item then
		DataService:AddGold(player, price)
		return false
	end
	StateService:MakeRed(player, "traded at the Veiled Exchange")
	Notify:FireClient(
		player,
		Text.format("Merchant.BoughtForGold", { value = Items[id].displayName, price = price }),
		"good"
	)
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
	local choose = Prompts.create(part, {
		actionText = "Choose items",
		objectText = "Merchant",
		holdDuration = 0.3,
		maxDistance = Maps.InteractRange,
		keyCode = Enum.KeyCode.G,
	})
	choose.UIOffset = Vector2.new(0, 60)
	Prompts.onTriggered(choose, function(player)
		openSession(player, part :: BasePart)
	end)
end

function MerchantService:Init(registry)
	QuestService = registry.QuestService
	DataService = registry.DataService
	StateService = registry.StateService
	GearService = registry.GearService
	RaidService = registry.RaidService
	InventoryService = registry.InventoryService
	TutorialService = registry.TutorialService
	FavoriteService = registry.FavoriteService
end

function MerchantService:Start()
	CollectionService:GetInstanceAddedSignal(MapTags.Merchant):Connect(register)
	for _, instance in CollectionService:GetTagged(MapTags.Merchant) do
		register(instance)
	end
end

return MerchantService
