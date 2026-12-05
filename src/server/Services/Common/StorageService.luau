--!strict
-- Owner of the save's `Storage` (0.3 completion): Soulbound Pouch, Eternal
-- Vault, quick slots and loadout presets. Rules: Util/StorageRules.
-- Inert while the ExtraStorage flag is off. Items move only through owner
-- operations (InventoryService take/add + this service), one location each;
-- the load-time ItemLedger audit covers Storage.Pouch and Storage.Eternal.
--
-- Remotes (validation: types -> rate limit -> loaded/flag -> rules):
--   RequestPouch(uid, put)    in a run: bag <-> pouch; outside: pouch -> stash
--   RequestEternal(uid, put)  outside a run: stash <-> Eternal Vault
--   RequestQuickSlot(i, uid)  in a run: bind bag consumable uid to slot 1-4 ("" clears)
--   RequestPreset(i, "Save"|"Apply")  outside a run
--   RequestPreset(i, "Template", kitId)  0.47 B05: a Config/KitTemplates kit into slot i
--   -> StorageSnapshot({ pouch, pouchSlots, eternal, eternalSlots, quick, presets })
-- Arrest: settlement step "Storage" confiscates pouch items found that run.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Expedition = require(Shared.Config.Expedition)
local KitTemplates = require(Shared.Config.KitTemplates)
local Text = require(Shared.Util.Text)
local Products = require(Shared.Config.Products)
local MonetizationRules = require(script.Parent.Parent.Parent.Util.MonetizationRules)
local Items = require(Shared.Config.Items)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Identification = require(Shared.Util.Identification) -- 0.47 E OB-E-22 client copies
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local StorageRules = require(Util.StorageRules)
local RateLimit = require(Util.RateLimit)

local StorageService = {}
StorageService.OptionalDependencies = { "ShopService" }

local DataService: any
local InventoryService: any
local RaidService: any
local ShopService: any -- Tavern buy-missing (optional: not every place sells)
local Notify = Net.get("Notify")
local Snapshot = Net.get("StorageSnapshot")
local canRequest = RateLimit.new(0.25)

local function enabled(): boolean
	return FeatureFlags.isEnabled("ExtraStorage")
end

local function pouchSlots(data: any): number
	local paid = data.Entitlements and data.Entitlements.Owned and data.Entitlements.Owned.PouchSlot or 0
	return StorageRules.pouchCapacity(paid)
end

local function send(player: Player, data: any)
	local storage = data.Storage
	Snapshot:FireClient(player, {
		pouch = Identification.redactList(storage.Pouch),
		pouchSlots = pouchSlots(data),
		eternal = Identification.redactList(storage.Eternal),
		eternalSlots = Expedition.EternalVaultSlots,
		quick = storage.Quick,
		presets = storage.Presets,
		presetSlots = Expedition.Presets
			+ (if MonetizationRules.clubActive(data.Entitlements, os.time()) then Products.ClubPresets else 0),
	})
end

local function bad(player: Player, text: string)
	Notify:FireClient(player, text, "bad")
end

local function indexOf(list: { any }, uid: string): number?
	for index, item in list do
		if item.uid == uid then
			return index
		end
	end
	return nil
end

local function onPouch(player: Player, uid: unknown, put: unknown)
	if typeof(uid) ~= "string" or #uid > 64 or typeof(put) ~= "boolean" or not canRequest(player) or not enabled() then
		return
	end
	local data = DataService:GetData(player)
	if not data or not data.Storage then
		return
	end
	local pouch = data.Storage.Pouch
	if put then
		if not data.Run then
			return bad(player, Text.get("Storage.FillYourPouchDuring"))
		end
		local item = InventoryService:FindInBag(player, uid)
		if not item then
			return
		end
		local ok, reason = StorageRules.canPouch(item)
		if not ok then
			return bad(player, reason or Text.get("Storage.CantPouchThat"))
		end
		if #pouch >= pouchSlots(data) then
			return bad(player, Text.get("Storage.YourPouchIsFull"))
		end
		local taken = InventoryService:TakeFromBag(player, uid)
		if taken then
			table.insert(pouch, taken)
		end
	else
		local index = indexOf(pouch, uid)
		if not index then
			return
		end
		local item = pouch[index]
		local placed = if data.Run
			then InventoryService:AddToBag(player, item)
			else InventoryService:AddToStash(player, item)
		if not placed then
			return bad(player, Text.get("Storage.NoRoomForIt"))
		end
		table.remove(pouch, index)
	end
	send(player, data)
end

local function onEternal(player: Player, uid: unknown, put: unknown)
	if typeof(uid) ~= "string" or #uid > 64 or typeof(put) ~= "boolean" or not canRequest(player) or not enabled() then
		return
	end
	local data = DataService:GetData(player)
	if not data or not data.Storage or data.Run then
		return
	end
	local eternal = data.Storage.Eternal
	if put then
		local stashItem
		for _, item in data.Stash do
			if item.uid == uid then
				stashItem = item
			end
		end
		if not stashItem then
			return
		end
		local ok, reason = StorageRules.canEternal(stashItem)
		if not ok then
			return bad(player, reason or Text.get("Storage.CantVaultThat"))
		end
		if #eternal >= Expedition.EternalVaultSlots then
			return bad(player, Text.get("Storage.TheEternalVaultIs"))
		end
		local taken = InventoryService:TakeFromStash(player, uid)
		if taken then
			table.insert(eternal, taken)
		end
	else
		local index = indexOf(eternal, uid)
		if not index then
			return
		end
		if not InventoryService:AddToStash(player, eternal[index]) then
			return bad(player, Text.get("Storage.YourStashIsFull"))
		end
		table.remove(eternal, index)
	end
	send(player, data)
end

local function onQuickSlot(player: Player, index: unknown, uid: unknown)
	if typeof(index) ~= "number" or index ~= index or index % 1 ~= 0 then
		return
	end
	if typeof(uid) ~= "string" or #uid > 64 or not canRequest(player) or not enabled() then
		return
	end
	if index < 1 or index > Expedition.QuickSlots then
		return
	end
	local data = DataService:GetData(player)
	if not data or not data.Storage then
		return
	end
	if uid ~= "" then
		local item = InventoryService:FindInBag(player, uid)
		if not item or not Items[item.id] or Items[item.id].kind ~= "Consumable" then
			return bad(player, Text.get("Storage.OnlyConsumablesInYour"))
		end
	end
	data.Storage.Quick[index] = uid
	send(player, data)
end

local function onPreset(player: Player, index: unknown, action: unknown, version: unknown)
	if typeof(index) ~= "number" or index ~= index or index % 1 ~= 0 then
		return
	end
	if
		(
			action ~= "Save"
			and action ~= "Apply"
			and action ~= "Quote"
			and action ~= "Buy"
			and action ~= "Name"
			and action ~= "ApplyLast"
			and action ~= "RefillQuote"
			and action ~= "Refill"
			and action ~= "Template"
		)
		or not canRequest(player)
		or not enabled()
	then
		return
	end
	-- A23: the Archmage Club adds 3 preset slots while active
	local club = MonetizationRules.clubActive((DataService:GetData(player) or {}).Entitlements, os.time())
	if index < 1 or index > Expedition.Presets + (if club then Products.ClubPresets else 0) then
		return
	end
	local data = DataService:GetData(player)
	if not data or not data.Storage or data.Run then
		return
	end
	if action == "ApplyLast" then
		-- QOL.17: the last-used preset (index is ignored)
		local best, bestAt = nil, -1
		for key, preset in data.Storage.Presets do
			local at = tonumber(preset.LastUsed) or -1
			if at > bestAt and tonumber(key) then
				best, bestAt = tonumber(key), at
			end
		end
		if not best or bestAt < 0 then
			return bad(player, Text.get("Storage.NoPresetUsedYet"))
		end
		index = best :: number
		action = "Apply"
	end
	if action == "RefillQuote" or action == "Refill" then
		-- FD42.31: top up the preset's consumable kit before deploying: pack
		-- owned copies, buy the rest at the quoted prices (confirmation =
		-- the quote's version), then pack them. Nothing changes on a quote.
		local preset = data.Storage.Presets[tostring(index)]
		if not preset or type(preset.Consumables) ~= "table" or next(preset.Consumables) == nil then
			return bad(player, Text.get("Storage.SaveThePresetWith"))
		end
		if not ShopService then
			return
		end
		local _, buy = StorageRules.planRefill(data.Stash, data.Packed or {}, preset.Consumables)
		local quote = ShopService:QuoteMissing(buy, player)
		if action == "RefillQuote" then
			Net.get("PresetQuote"):FireClient(player, { index = index, quote = quote, refill = true })
			return
		end
		if typeof(version) ~= "string" or #(version :: string) > 2000 or not quote or quote.version ~= version then
			bad(player, Text.get("Storage.PricesOrStockChanged"))
			Net.get("PresetQuote"):FireClient(player, { index = index, quote = quote, refill = true })
			return
		end
		if #quote.lines > 0 then
			local ok, problem = ShopService:BuyMissing(player, buy, version :: string)
			if not ok then
				bad(player, problem or Text.get("Storage.PurchaseFailed"))
				return
			end
		end
		local pack = StorageRules.planRefill(data.Stash, data.Packed or {}, preset.Consumables)
		local packed = 0
		for _, uid in pack do
			if InventoryService:Pack(player, uid) then
				packed += 1
			end
		end
		Notify:FireClient(
			player,
			Text.format(
				"Storage.RefilledPackedConsumableS",
				{ packed = packed, value = if #quote.lines > 0 then ` ({quote.total} gold)` else "" }
			),
			"good"
		)
	elseif action == "Template" then
		-- 0.47 B05: write an exploration kit template into this existing slot
		-- (a wish list: nothing granted, Apply / Buy missing / admission as usual)
		local template = if typeof(version) == "string" and #(version :: string) <= 32
			then KitTemplates.ById[version :: string]
			else nil
		if not template then
			return
		end
		data.Storage.Presets[tostring(index)] =
			StorageRules.presetFromTemplate(template, data.Storage.Presets[tostring(index)])
		Notify:FireClient(
			player,
			Text.format("Storage.TemplateWritten", { index = index, name = template.name }),
			"good"
		)
	elseif action == "Name" then
		-- QOL.17: a name from the fixed list (no free text)
		local preset = data.Storage.Presets[tostring(index)]
		if not preset then
			return bad(player, Text.get("Storage.SaveThePresetFirst"))
		end
		if typeof(version) ~= "string" or not table.find(Expedition.PresetNames, version :: string) then
			return
		end
		preset.Name = version
		Notify:FireClient(player, Text.format("Storage.PresetIsNow", { index = index, version = version }), "good")
	elseif action == "Quote" or action == "Buy" then
		-- 0.46 FD42.30.b: buy what the preset is missing, at the quoted prices
		local preset = data.Storage.Presets[tostring(index)]
		if not preset or not ShopService then
			return bad(player, Text.get("Storage.ThatPresetIsEmpty"))
		end
		local _, missing = StorageRules.planPreset(data.Stash, preset, data.Equipped)
		if action == "Quote" then
			Net.get("PresetQuote"):FireClient(player, {
				index = index,
				quote = ShopService:QuoteMissing(missing, player),
			})
			return
		end
		if typeof(version) ~= "string" or #(version :: string) > 2000 then
			return
		end
		local ok, problem = ShopService:BuyMissing(player, missing, version :: string)
		if not ok then
			bad(player, problem or Text.get("Storage.PurchaseFailed"))
			Net.get("PresetQuote")
				:FireClient(player, { index = index, quote = ShopService:QuoteMissing(missing, player) })
			return
		end
		Notify:FireClient(player, Text.get("Storage.BoughtTheMissingPieces"), "good")
		local plan = StorageRules.planPreset(data.Stash, preset, data.Equipped)
		for _, step in plan do
			InventoryService:Equip(player, step.uid, step.kind, step.index)
		end
	elseif action == "Save" then
		local equipped = data.Equipped
		local old = data.Storage.Presets[tostring(index)]
		local preset: any = {
			Spells = {},
			Armor = "",
			Bag = "",
			Wand = "",
			Trinket = "",
			Name = old and old.Name or nil,
			LastUsed = old and old.LastUsed or nil,
			Consumables = {}, -- FD42.31 refill kit: consumables packed now
		}
		for _, item in data.Packed or {} do
			local template = Items[item.id]
			if template and template.kind == "Consumable" and not item.bound then
				preset.Consumables[item.id] = (preset.Consumables[item.id] or 0) + 1
			end
		end
		for i, item in equipped.Spells do
			preset.Spells[i] = if item then item.id else ""
		end
		for _, kind in { "Armor", "Bag", "Wand", "Trinket" } do
			preset[kind] = if equipped[kind] then equipped[kind].id else ""
		end
		data.Storage.Presets[tostring(index)] = preset
		Notify:FireClient(player, Text.format("Storage.PresetSaved", { index = index }), "good")
	else
		local preset = data.Storage.Presets[tostring(index)]
		if not preset then
			return bad(player, Text.get("Storage.ThatPresetIsEmpty"))
		end
		local plan, missing = StorageRules.planPreset(data.Stash, preset, data.Equipped)
		for _, step in plan do
			InventoryService:Equip(player, step.uid, step.kind, step.index)
		end
		preset.LastUsed = os.time() -- QOL.17 remembered
		if #missing > 0 then
			Notify:FireClient(
				player,
				Text.format("Storage.PresetAppliedMissing", { concat = table.concat(missing, ", ") }),
				"info"
			)
		else
			Notify:FireClient(player, Text.format("Storage.PresetEquipped", { index = index }), "good")
		end
	end
	send(player, data)
end

-- 0.48 WP07: OnConfiscated(callback(player, runId, items)) after an arrest
-- took pouch items (read-only copies of the removed instances).
local confiscatedCallbacks: { (Player, string, { any }) -> () } = {}
function StorageService:OnConfiscated(callback: (Player, string, { any }) -> ())
	table.insert(confiscatedCallbacks, callback)
end

-- Settlement step (exposed for tests): pouch confiscation on arrest, and
-- quick-slot refs to items that no longer exist are cleared.
function StorageService:Settle(_player: Player, data: any, summary: any)
	local storage = data.Storage
	if not storage then
		return
	end
	if summary.outcome == "Arrested" then
		local brought: { [string]: boolean } = {}
		for _, uid in summary.brought or {} do
			brought[uid] = true
		end
		local before: { [string]: boolean } = {}
		for _, uid in storage.PouchBefore or {} do
			before[uid] = true
		end
		local taken: { any } = {}
		for _, uid in StorageRules.pouchConfiscated(storage.Pouch, brought, before) do
			local index = indexOf(storage.Pouch, uid)
			if index then
				table.insert(taken, table.remove(storage.Pouch, index))
			end
		end
		-- 0.48 WP07: the run recap lists confiscated pouch items (RecoveryService).
		if #taken > 0 then
			for _, callback in confiscatedCallbacks do
				task.spawn(callback, _player, tostring(summary.runId), taken)
			end
		end
	end
	for i = 1, Expedition.QuickSlots do
		storage.Quick[i] = ""
	end
	storage.PouchBefore = {}
end

-- 0.46 bulk transfer (BulkService): the Eternal Vault as a container.
-- Outside runs only, Eternal Vault rules apply (StorageRules.canEternal).
function StorageService:Container(player: Player): any?
	local data = DataService:GetData(player)
	if not data or not data.Storage or data.Run or not enabled() then
		return nil
	end
	return {
		id = "Eternal",
		label = "Eternal Vault",
		items = data.Storage.Eternal,
		capacity = Expedition.EternalVaultSlots,
		accepts = function(item: any): (boolean, string?)
			return StorageRules.canEternal(item)
		end,
		changed = function()
			send(player, data)
		end,
	}
end

function StorageService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
	ShopService = registry.ShopService
end

function StorageService:Start()
	Net.get("RequestPouch").OnServerEvent:Connect(onPouch)
	Net.get("RequestEternal").OnServerEvent:Connect(onEternal)
	Net.get("RequestQuickSlot").OnServerEvent:Connect(onQuickSlot)
	Net.get("RequestPreset").OnServerEvent:Connect(onPreset)
	RaidService:OnRunStarted(function(player: Player)
		local data = DataService:GetData(player)
		if data and data.Storage then
			data.Storage.PouchBefore = {}
			for _, item in data.Storage.Pouch do
				table.insert(data.Storage.PouchBefore, item.uid)
			end
		end
	end)
	RaidService:OnSettle("Storage", function(player: Player, data: any, summary: any)
		StorageService:Settle(player, data, summary)
	end)
	DataService:OnLoaded(function(player: Player, data: any)
		if enabled() and data.Storage then
			send(player, data)
		end
	end)
end

return StorageService
