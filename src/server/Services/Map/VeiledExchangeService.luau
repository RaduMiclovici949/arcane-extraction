--!strict
-- The Veiled Exchange (0.46 WP16; M10.19-M10.21, WS.3, CAT.q.17, IC.28).
-- The Nameless Merchant stands beside a different building every
-- VeiledStock.WindowSeconds (~10 min). Nothing points to it: no marker, no
-- announcement; only a "Nameless Merchant" prompt when you're next to it.
-- Any finder in an expedition may buy (no level gate); the authored Black
-- Market trader is the restricted contact (HAND.001) for the same stock.
-- Each appearance rolls 5-8 limited offers (Util/VeiledStock); each sells
-- once per server. Buying spends banked gold, puts the item in your bag as
-- run loot and turns a Ghost Red (MerchantService:BuyVeiledStock).
--   prompt / contact -> VeiledStock(snapshot) to that player
--   RequestVeiledBuy(window: number, index: number)
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local Regions = require(Shared.Config.Regions)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local StableIds = require(Shared.Util.StableIds)
local Net = require(Shared.Net)
local Factions = require(Shared.Config.Factions)
local Util = script.Parent.Parent.Parent.Util
local Clock = require(Util.Clock)
local MovementGuard = require(Util.MovementGuard)
local Prompts = require(Util.Prompts)
local RateLimit = require(Util.RateLimit)
local VeiledStock = require(Util.VeiledStock)

local VeiledExchangeService = {}

local MerchantService: any
local RaidService: any
local ProgressExtrasService: any

local Notify = Net.get("Notify")
local Snapshot = Net.get("VeiledStock")
local canBuy = RateLimit.new(0.5)
local REACH = 14

local seed = Random.new():NextInteger(1, 2 ^ 30)
local current: { window: number, closesAt: number, offers: { VeiledStock.Offer } }? = nil
local merchant: Model? = nil
-- players who opened the stock from the restricted contact (window -> part)
local contacts: { [Player]: BasePart } = {}

local function tier(): number
	local region = Regions.ById[StableIds.region(PlaceInfo.mapId() or "Map1") or "H"]
	return if region then region.tier else 1
end

local function stock(): { window: number, closesAt: number, offers: { VeiledStock.Offer } }
	local window, closesAt = VeiledStock.window(Clock.now())
	if not current or current.window ~= window then
		current = { window = window, closesAt = closesAt, offers = VeiledStock.roll(seed, window, tier()) }
	end
	return current :: any
end

local function send(player: Player)
	local s = stock()
	local rows = {}
	for i, offer in s.offers do
		local template = (Items :: any)[offer.id]
		table.insert(rows, {
			index = i,
			name = if template then template.displayName else offer.id,
			price = offer.price,
			rare = offer.rare,
			left = offer.left,
		})
	end
	Snapshot:FireClient(player, { window = s.window, closesAt = s.closesAt, offers = rows })
end

-- Opens the current stock for `player` (from the Nameless Merchant or the
-- restricted contact `at`, which must stay in reach while buying).
function VeiledExchangeService:Open(player: Player, at: BasePart)
	if not RaidService:IsInRun(player) or RaidService:IsPolice(player) then
		return
	end
	contacts[player] = at
	send(player)
end

local function place(window: number)
	if merchant then
		merchant:Destroy()
		merchant = nil
	end
	local buildings = CollectionService:GetTagged(MapTags.Building)
	table.sort(buildings, function(a, b)
		return a:GetFullName() < b:GetFullName()
	end)
	if #buildings == 0 then
		return
	end
	local rng = Random.new(seed + window * 7)
	local building = buildings[rng:NextInteger(1, #buildings)]
	if not building:IsA("Model") then
		return
	end
	local pivot = building:GetPivot()
	local size = building:GetExtentsSize()
	local spot = (pivot * CFrame.new(size.X / 2 + 4, 0, 0)).Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { building }
	local hit = workspace:Raycast(spot + Vector3.new(0, 30, 0), Vector3.new(0, -80, 0), params)
	local ground = if hit then hit.Position else spot
	local model = Instance.new("Model")
	model.Name = "NamelessMerchant"
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Anchored = true
	body.Size = Vector3.new(2, 5, 1.5)
	body.Color = Color3.fromRGB(28, 24, 36)
	body.Material = Enum.Material.Fabric
	body.CFrame = CFrame.new(ground + Vector3.new(0, 2.5, 0))
	body.Parent = model
	local hood = Instance.new("Part")
	hood.Name = "Hood"
	hood.Anchored = true
	hood.Shape = Enum.PartType.Ball
	hood.Size = Vector3.new(1.8, 1.8, 1.8)
	hood.Color = Color3.fromRGB(18, 14, 26)
	hood.Material = Enum.Material.Fabric
	hood.CFrame = body.CFrame * CFrame.new(0, 3.3, 0)
	hood.Parent = model
	model.PrimaryPart = body
	model.Parent = workspace
	merchant = model
	local prompt = Prompts.create(body, {
		actionText = "Browse",
		objectText = "Nameless Merchant",
		maxDistance = 8,
		holdDuration = 0.5,
		keyCode = Enum.KeyCode.E,
	})
	Prompts.onTriggered(prompt, function(player)
		VeiledExchangeService:Open(player, body)
	end)
end

local function onBuy(player: Player, window: unknown, index: unknown)
	if typeof(window) ~= "number" or typeof(index) ~= "number" or window ~= window or index ~= index then
		return
	end
	if not canBuy(player) then
		return
	end
	local at = contacts[player]
	if not at or not at.Parent or not MovementGuard.withinRange(player, at.Position, REACH) then
		Notify:FireClient(player, Text.get("VeiledExchange.TheMerchantIsGone"), "info")
		return
	end
	local s = stock()
	if s.window ~= window then
		Notify:FireClient(player, Text.get("VeiledExchange.ThatStockHasMoved"), "info")
		send(player)
		return
	end
	local offer = s.offers[math.floor(index)]
	if not offer or offer.left <= 0 then
		Notify:FireClient(player, Text.get("VeiledExchange.AlreadySold"), "info")
		send(player)
		return
	end
	offer.left -= 1
	if not MerchantService:BuyVeiledStock(player, offer.id, offer.price) then
		offer.left += 1
	elseif ProgressExtrasService then
		ProgressExtrasService:AddReputation(player, "Veiled", Factions.Gain.VeiledPurchase) -- M9.10
	end
	send(player)
end

function VeiledExchangeService:Init(registry)
	MerchantService = registry.MerchantService
	RaidService = registry.RaidService
	ProgressExtrasService = registry.ProgressExtrasService
end

function VeiledExchangeService:Start()
	Net.get("RequestVeiledBuy").OnServerEvent:Connect(onBuy)
	Players.PlayerRemoving:Connect(function(player)
		contacts[player] = nil
	end)
	task.spawn(function()
		local shown = -1
		while true do
			local window = stock().window
			if window ~= shown then
				shown = window
				place(window)
			end
			task.wait(5)
		end
	end)
end

return VeiledExchangeService
