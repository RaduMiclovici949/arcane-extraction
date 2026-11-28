--!strict
-- Owns every item a player has: Stash and Equipped (DESIGN §6, ARCHITECTURE §2).
-- Later also Run.Carried (items brought into a map).
--
-- Anti-dupe rules enforced here:
--   * Items are only created by CreateItem (server-generated GUID uid).
--   * An item lives in exactly ONE place. Every operation MOVES, never copies.
--   * Clients only send intent (uid + slot). The server checks the uid really
--     is in this player's stash before doing anything.
--
-- Replication: full snapshot over the InventorySnapshot remote on load and
-- after every change. The active spell loadout is pushed to PlayerStateService,
-- which replicates it as the "Loadout" attribute.

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Items = require(Shared.Config.Items)
local PlayerConfig = require(Shared.Config.Player)

type ItemInstance = { uid: string, id: string, tier: number }
type EquipKind = "Spell" | "Armor" | "Bag"

local InventoryService = {}

local DataService
local equippedChangedCallbacks: { (Player) -> () } = {}
local lastRequest: { [Player]: number } = {}

local REQUEST_COOLDOWN = 0.15 -- seconds between equip/unequip requests per player

local RequestEquip = Net.get("RequestEquip")
local RequestUnequip = Net.get("RequestUnequip")
local InventorySnapshot = Net.get("InventorySnapshot")

---------------------------------------------------------------------------
-- Internal helpers
---------------------------------------------------------------------------

local function getData(player: Player): any?
	return DataService:GetData(player)
end

-- Makes sure Equipped.Spells has exactly SpellSlots entries (if the config grew).
local function normalize(data: any)
	local spells = data.Equipped.Spells
	for i = #spells + 1, PlayerConfig.SpellSlots do
		spells[i] = false
	end
end

local function findInStash(data: any, uid: string): (number?, ItemInstance?)
	for index, item in data.Stash do
		if item.uid == uid then
			return index, item
		end
	end
	return nil, nil
end

local function templateKindFor(kind: EquipKind): string
	return kind -- equip kinds match item kinds 1:1 today
end

local function snapshot(data: any)
	return {
		stash = data.Stash,
		stashSlots = data.StashSlots,
		equipped = data.Equipped,
	}
end

local function notifyChanged(player: Player, equippedChanged: boolean)
	local data = getData(player)
	if not data then
		return
	end
	InventorySnapshot:FireClient(player, snapshot(data))
	if equippedChanged then
		for _, callback in equippedChangedCallbacks do
			task.spawn(callback, player)
		end
	end
end

local function isValidKind(kind: unknown): boolean
	return kind == "Spell" or kind == "Armor" or kind == "Bag"
end

local function isValidIndex(kind: string, index: unknown): boolean
	if kind ~= "Spell" then
		return true -- index ignored for single slots
	end
	return typeof(index) == "number"
		and index == index
		and index % 1 == 0
		and index >= 1
		and index <= PlayerConfig.SpellSlots
end

local function passesRateLimit(player: Player): boolean
	local now = os.clock()
	if now - (lastRequest[player] or 0) < REQUEST_COOLDOWN then
		return false
	end
	lastRequest[player] = now
	return true
end

---------------------------------------------------------------------------
-- Public API (server only)
---------------------------------------------------------------------------

-- The ONLY way items come into existence.
function InventoryService:CreateItem(templateId: string): ItemInstance?
	local template = Items[templateId]
	if not template then
		warn(`[InventoryService] Unknown item template {templateId}`)
		return nil
	end
	return {
		uid = HttpService:GenerateGUID(false),
		id = template.id,
		tier = template.tier,
	}
end

function InventoryService:GetStash(player: Player): { ItemInstance }
	local data = getData(player)
	return if data then data.Stash else {}
end

function InventoryService:HasStashSpace(player: Player, count: number?): boolean
	local data = getData(player)
	return data ~= nil and #data.Stash + (count or 1) <= data.StashSlots
end

-- Moves a freshly created (or removed-from-elsewhere) item into the stash.
function InventoryService:AddToStash(player: Player, item: ItemInstance): boolean
	local data = getData(player)
	if not data or #data.Stash >= data.StashSlots then
		return false
	end
	table.insert(data.Stash, item)
	notifyChanged(player, false)
	return true
end

-- Removes and returns an item from the stash (caller is responsible for
-- putting it somewhere else in the same step).
function InventoryService:TakeFromStash(player: Player, uid: string): ItemInstance?
	local data = getData(player)
	if not data then
		return nil
	end
	local index, item = findInStash(data, uid)
	if not index then
		return nil
	end
	table.remove(data.Stash, index)
	notifyChanged(player, false)
	return item
end

-- Moves a stash item into an equipment slot. Whatever was in the slot goes
-- back to the stash (swap), so the stash count never grows.
function InventoryService:Equip(player: Player, uid: string, kind: EquipKind, index: number?): boolean
	local data = getData(player)
	if not data then
		return false
	end
	normalize(data)

	local stashIndex, item = findInStash(data, uid)
	if not stashIndex or not item then
		return false
	end
	local template = Items[item.id]
	if not template or template.kind ~= templateKindFor(kind) then
		return false
	end

	table.remove(data.Stash, stashIndex)
	local previous: ItemInstance | false
	if kind == "Spell" then
		local slot = index or 1
		previous = data.Equipped.Spells[slot]
		data.Equipped.Spells[slot] = item
	elseif kind == "Armor" then
		previous = data.Equipped.Armor
		data.Equipped.Armor = item
	else
		previous = data.Equipped.Bag
		data.Equipped.Bag = item
	end
	if previous then
		table.insert(data.Stash, previous) -- slot freed by the removal above, always fits
	end

	notifyChanged(player, true)
	return true
end

-- Moves an equipped item back to the stash. Fails if the stash is full.
function InventoryService:Unequip(player: Player, kind: EquipKind, index: number?): boolean
	local data = getData(player)
	if not data then
		return false
	end
	normalize(data)
	if #data.Stash >= data.StashSlots then
		return false
	end

	local item: ItemInstance | false
	if kind == "Spell" then
		local slot = index or 1
		item = data.Equipped.Spells[slot]
		if item then
			data.Equipped.Spells[slot] = false
		end
	elseif kind == "Armor" then
		item = data.Equipped.Armor
		data.Equipped.Armor = false
	else
		item = data.Equipped.Bag
		data.Equipped.Bag = false
	end
	if not item then
		return false
	end

	table.insert(data.Stash, item)
	notifyChanged(player, true)
	return true
end

-- Spell ids for each slot, with the starter kit filling empty slots.
-- "" means the slot is empty even after the starter kit.
function InventoryService:GetEquippedSpellIds(player: Player): { string }
	local result = table.create(PlayerConfig.SpellSlots, "")
	for i, spellId in PlayerConfig.Starter.Spells do
		if i <= PlayerConfig.SpellSlots then
			result[i] = spellId
		end
	end

	local data = getData(player)
	if not data then
		return result
	end
	for i = 1, PlayerConfig.SpellSlots do
		local item = data.Equipped.Spells[i]
		if item then
			local template = Items[item.id]
			if template and template.spellId then
				result[i] = template.spellId
			end
		end
	end
	return result
end

function InventoryService:GetBagSlots(player: Player): number
	local data = getData(player)
	local bag = data and data.Equipped.Bag
	local template = bag and Items[bag.id]
	return if template and template.bagSlots then template.bagSlots else PlayerConfig.Starter.BagSlots
end

function InventoryService:GetArmorHealth(player: Player): number
	local data = getData(player)
	local armor = data and data.Equipped.Armor
	local template = armor and Items[armor.id]
	return if template and template.health then template.health else PlayerConfig.Starter.ArmorHealth
end

-- Called whenever equipped items change (and once when a player's data loads).
function InventoryService:OnEquippedChanged(callback: (Player) -> ())
	table.insert(equippedChangedCallbacks, callback)
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

local function giveNewPlayerItems(player: Player, data: any)
	if data.NewPlayerItemsGiven then
		return
	end
	data.NewPlayerItemsGiven = true
	for _, grant in PlayerConfig.NewPlayerItems do
		local item = InventoryService:CreateItem(grant.templateId)
		if item and #data.Stash < data.StashSlots then
			table.insert(data.Stash, item)
			if grant.equipKind then
				InventoryService:Equip(player, item.uid, grant.equipKind :: EquipKind, grant.equipIndex)
			end
		end
	end
end

local function onRequestEquip(player: Player, uid: unknown, kind: unknown, index: unknown)
	-- types -> ranges -> rate limit -> state -> game rules (CLAUDE.md rule 5)
	if typeof(uid) ~= "string" or #(uid :: string) > 64 then
		return
	end
	if not isValidKind(kind) or not isValidIndex(kind :: string, index) then
		return
	end
	if not passesRateLimit(player) then
		return
	end
	-- TODO (ARCHITECTURE §6): refuse while the player is in a map run.
	InventoryService:Equip(player, uid :: string, kind :: EquipKind, if kind == "Spell" then index :: number else nil)
end

local function onRequestUnequip(player: Player, kind: unknown, index: unknown)
	if not isValidKind(kind) or not isValidIndex(kind :: string, index) then
		return
	end
	if not passesRateLimit(player) then
		return
	end
	InventoryService:Unequip(player, kind :: EquipKind, if kind == "Spell" then index :: number else nil)
end

function InventoryService:Init(registry)
	DataService = registry.DataService
end

function InventoryService:Start()
	DataService:OnLoaded(function(player, data)
		normalize(data)
		giveNewPlayerItems(player, data)
		notifyChanged(player, true) -- first snapshot + initial loadout
	end)

	RequestEquip.OnServerEvent:Connect(onRequestEquip)
	RequestUnequip.OnServerEvent:Connect(onRequestUnequip)

	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return InventoryService
