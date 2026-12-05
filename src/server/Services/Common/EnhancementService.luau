--!strict
-- Equipment enhancement at the Tavern workbench (0.3 completion). Inert
-- while the Enhancement flag is off. Rules: Util/Enhancement (+1..+5, success
-- 100/85/65/45/30 %, pity on attempt 1/3/4/5/6, failure keeps the level).
-- Cost per attempt (candidate, pending the economy pass): 100 x next level
-- gold + next level Essence. Inputs are taken first; if the gold can't be
-- paid the Essence is returned, so nothing is lost half way. The level and
-- failure counter live on the item instance (InventoryService owner op), so
-- they travel with the item.
--   RequestEnhance(uid) -> Notify + InventorySnapshot

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Enhancement = require(Shared.Util.Enhancement)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local EnhancementService = {}

local DataService: any
local InventoryService: any
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.5)

EnhancementService.Random = Random.new()

function EnhancementService.cost(nextLevel: number): (number, number)
	return Enhancement.cost(nextLevel)
end

local function onEnhance(player: Player, uid: unknown)
	if typeof(uid) ~= "string" or #uid > 64 or not canRequest(player) or not FeatureFlags.isEnabled("Enhancement") then
		return
	end
	if PlaceInfo.kind() ~= "Tavern" then
		return
	end
	local data = DataService:GetData(player)
	if not data or data.Run then
		return
	end
	local item
	for _, candidate in data.Stash do
		if candidate.uid == uid then
			item = candidate
		end
	end
	local template = item and Items[item.id]
	if not item or not template or not Enhancement.Kinds[template.kind] then
		Notify:FireClient(player, Text.get("Enhancement.OnlyWandsArmorAnd"), "bad")
		return
	end
	if item.bound then
		Notify:FireClient(player, Text.get("Enhancement.FreeKitItemsCant"), "bad")
		return
	end
	local level = item.e or 0
	if level >= Enhancement.MaxLevel then
		Notify:FireClient(player, Text.get("Enhancement.AlreadyAt5"), "info")
		return
	end
	local gold, essence = EnhancementService.cost(level + 1)
	if not InventoryService:TakeMaterials(player, { Essence = essence }) then
		Notify:FireClient(
			player,
			Text.format("Enhancement.NeedsEssenceAndGold", { essence = essence, gold = gold }),
			"bad"
		)
		return
	end
	if not DataService:TrySpendGold(player, gold) then
		InventoryService:AddMaterials(player, { Essence = essence }) -- give the inputs back
		Notify:FireClient(
			player,
			Text.format("Enhancement.NeedsEssenceAndGold", { essence = essence, gold = gold }),
			"bad"
		)
		return
	end
	local state, ok =
		Enhancement.attempt({ level = level, fails = item.ef or 0 }, EnhancementService.Random:NextNumber())
	InventoryService:SetEnhancement(player, uid, state.level, state.fails)
	if ok then
		Notify:FireClient(
			player,
			Text.format("Enhancement.IsNow", { displayName = template.displayName, level = state.level }),
			"good"
		)
	else
		Notify:FireClient(
			player,
			Text.format("Enhancement.TheEnhancementFailedThe", { value = state.fails + 1 }),
			"bad"
		)
	end
end

-- 0.46 M12.7 (mock purchase): one guaranteed +1 for a stash item. The normal
-- gold + Essence cost still applies; there is no random outcome. Doesn't
-- yield: PurchaseService calls it inside the purchase claim.
function EnhancementService:CanForge(player: Player, uid: string): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or data.Run then
		return false, "finish your expedition first"
	end
	for _, item in data.Stash do
		if item.uid == uid then
			local template = Items[item.id]
			if not template or not Enhancement.Kinds[template.kind] or item.bound then
				return false, "only your own wands, armor and trinkets"
			end
			local level = item.e or 0
			if level >= Enhancement.MaxLevel then
				return false, "already at +5"
			end
			local gold, essence = EnhancementService.cost(level + 1)
			if data.Gold < gold or (data.Materials.Essence or 0) < essence then
				return false, `needs {essence} Essence and {gold} gold (the normal cost)`
			end
			return true, nil
		end
	end
	return false, "not in your stash"
end

function EnhancementService:GuaranteedStep(player: Player, uid: string): boolean
	if not EnhancementService:CanForge(player, uid) then
		return false
	end
	local data = DataService:GetData(player)
	for _, item in data.Stash do
		if item.uid == uid then
			local level = item.e or 0
			local gold, essence = EnhancementService.cost(level + 1)
			if not InventoryService:TakeMaterials(player, { Essence = essence }) then
				return false
			end
			if not DataService:TrySpendGold(player, gold) then
				InventoryService:AddMaterials(player, { Essence = essence })
				return false
			end
			InventoryService:SetEnhancement(player, uid, level + 1, 0)
			return true
		end
	end
	return false
end

function EnhancementService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
end

function EnhancementService:Start()
	Net.get("RequestEnhance").OnServerEvent:Connect(onEnhance)
	-- tells the menu the feature exists here (Tavern, flag on)
	if FeatureFlags.isEnabled("Enhancement") and PlaceInfo.kind() == "Tavern" then
		DataService:OnLoaded(function(player: Player)
			player:SetAttribute("EnhanceEnabled", true)
		end)
	end
end

return EnhancementService
