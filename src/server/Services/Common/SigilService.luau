--!strict
-- Owner of the save's `Sigils` (Update 0.3 WP3, A11 Restoration Sigils):
--   { Credits, Armed, RunId, Items }
-- Inert while the RestorationSigils flag is off. Rules: Util/SigilRules.
--
--   RequestArmSigil(arm): outside a run, with a credit -> Armed.
--   Run start (armed, has a credit, not police): snapshot brought items.
--   Settlement step "Sigils" (exactly once, atomic, 0.25 H01): if this run
--   was covered, consume one credit; on death restore eligible lost items
--   (same uids) to the stash. Credits come from rewards / mock purchases
--   (WP7 / WP9); nothing grants them yet outside tests.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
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
local canRequest = RateLimit.new(1)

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

local function valueOf(item: any): number
	local price = ItemRules.sellPrice(item)
	if price then
		return price
	end
	local template = Items[item.id]
	return if template and template.goldValue then template.goldValue else 0
end

local function replicate(player: Player, sigils: any)
	player:SetAttribute("SigilCredits", sigils.Credits)
	player:SetAttribute("SigilArmed", sigils.Armed)
end

local function owns(data: any, uid: string): boolean
	for _, item in data.Stash do
		if item.uid == uid then
			return true
		end
	end
	for _, item in data.Packed or {} do
		if item.uid == uid then
			return true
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
		Notify:FireClient(player, "You have no Restoration Sigils.", "bad")
		return
	end
	data.Sigils.Armed = arm
	replicate(player, data.Sigils)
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
function SigilService:AddCredits(player: Player, amount: number): boolean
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
	local restored = 0
	if summary.outcome == "Died" then
		for _, item in SigilRules.restorable(sigils.Items, summary.items or {}, Expedition.SigilCoverage, valueOf) do
			if not owns(data, item.uid) then
				InventoryService:AddToStash(player, deepCopy(item), true)
				restored += 1
			end
		end
	end
	sigils.RunId = ""
	sigils.Items = {}
	replicate(player, sigils)
	if restored > 0 then
		Notify:FireClient(player, `Your Restoration Sigil restored {restored} item(s).`, "good")
	end
end

function SigilService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
	InventoryService = registry.InventoryService
end

function SigilService:Start()
	Net.get("RequestArmSigil").OnServerEvent:Connect(onArm)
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
