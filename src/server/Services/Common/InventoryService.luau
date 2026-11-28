--!strict
-- Owns every item a player has: Stash, Equipped, and Run.Carried (the bag
-- while inside a map). DESIGN §6, ARCHITECTURE §2 and §6.
--
-- Anti-dupe rules enforced here:
--   * Items are only created by CreateItem (server-generated GUID uid).
--   * An item lives in exactly ONE place (Stash, Equipped or Run.Carried).
--     Every operation MOVES, never copies.
--   * Clients only send intent (uid + slot). The server checks the uid really
--     is in this player's stash before doing anything.
--   * Equipment is locked while a run is active, so gear can't be swapped
--     between "at risk" and "safe" mid-run.
--
-- Bound items (item.bound = true) are free starting items. They can be used,
-- carried and lost like anything else, but never sold (see SellCarried).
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
local GearScore = require(Shared.Util.GearScore)

type ItemInstance = { uid: string, id: string, tier: number, bound: boolean? }
type EquipKind = "Spell" | "Armor" | "Bag"

local InventoryService = {}

local DataService
local equippedChangedCallbacks: { (Player) -> () } = {}
local lastRequest: { [Player]: number } = {}

local REQUEST_COOLDOWN = 0.15 -- seconds between equip/unequip requests per player

local RequestEquip = Net.get("RequestEquip")
local RequestUnequip = Net.get("RequestUnequip")
local RequestPack = Net.get("RequestPack")
local RequestUnpack = Net.get("RequestUnpack")
local InventorySnapshot = Net.get("InventorySnapshot")
local Notify = Net.get("Notify")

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

local function bagSlotsFor(data: any): number
	local bag = data.Equipped.Bag
	local template = bag and Items[bag.id]
	return if template and template.bagSlots then template.bagSlots else PlayerConfig.Starter.BagSlots
end

local function snapshot(data: any)
	return {
		stash = data.Stash,
		stashSlots = data.StashSlots,
		equipped = data.Equipped,
		carried = if data.Run then data.Run.Carried else {},
		packed = data.Packed,
		bagSlots = bagSlotsFor(data),
		gearScore = GearScore.compute(data.Equipped),
		inRun = data.Run ~= nil,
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
-- Public API (server only): stash and equipment
---------------------------------------------------------------------------

-- The ONLY way items come into existence.
function InventoryService:CreateItem(templateId: string, bound: boolean?): ItemInstance?
	local template = Items[templateId]
	if not template then
		warn(`[InventoryService] Unknown item template {templateId}`)
		return nil
	end
	local item: ItemInstance = {
		uid = HttpService:GenerateGUID(false),
		id = template.id,
		tier = template.tier,
	}
	if bound then
		item.bound = true
	end
	return item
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
-- back to the stash (swap), so the stash count never grows. No run-lock
-- check: callers decide (the public Equip checks it).
local function equipFromStash(data: any, uid: string, kind: EquipKind, index: number?): boolean
	normalize(data)

	local stashIndex, item = findInStash(data, uid)
	if not stashIndex or not item then
		return false
	end
	local template = Items[item.id]
	if not template or template.kind ~= kind then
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
	return true
end

function InventoryService:Equip(player: Player, uid: string, kind: EquipKind, index: number?): boolean
	local data = getData(player)
	if not data or data.Run then
		return false -- gear is locked while a run is active
	end
	if not equipFromStash(data, uid, kind, index) then
		return false
	end
	notifyChanged(player, true)
	return true
end

-- Moves an equipped item back to the stash. Fails if the stash is full.
function InventoryService:Unequip(player: Player, kind: EquipKind, index: number?): boolean
	local data = getData(player)
	if not data or data.Run then
		return false -- gear is locked while a run is active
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
	return if data then bagSlotsFor(data) else PlayerConfig.Starter.BagSlots
end

function InventoryService:GetArmorHealth(player: Player): number
	local data = getData(player)
	local armor = data and data.Equipped.Armor
	local template = armor and Items[armor.id]
	return if template and template.health then template.health else PlayerConfig.Starter.ArmorHealth
end

-- Server-computed gear score (DESIGN §7). Never trust a client-sent value.
function InventoryService:GetGearScore(player: Player): number
	local data = getData(player)
	return if data then GearScore.compute(data.Equipped) else 0
end

-- Called whenever equipped items change (and once when a player's data loads).
function InventoryService:OnEquippedChanged(callback: (Player) -> ())
	table.insert(equippedChangedCallbacks, callback)
end

-- Re-sends the snapshot (e.g. after RaidService started or ended a run).
function InventoryService:Refresh(player: Player)
	notifyChanged(player, true)
end

---------------------------------------------------------------------------
-- Public API (server only): packing the bag before a run (data.Packed)
---------------------------------------------------------------------------

-- Stash -> packed bag. Only outside a run, only while the bag has room.
function InventoryService:Pack(player: Player, uid: string): boolean
	local data = getData(player)
	if not data or data.Run or #data.Packed >= bagSlotsFor(data) then
		return false
	end
	local index, item = findInStash(data, uid)
	if not index or not item then
		return false
	end
	table.remove(data.Stash, index)
	table.insert(data.Packed, item)
	notifyChanged(player, false)
	return true
end

-- Packed bag -> stash. Always allowed outside a run (may exceed StashSlots,
-- same as extraction, so items can never get stuck).
function InventoryService:Unpack(player: Player, uid: string): boolean
	local data = getData(player)
	if not data or data.Run then
		return false
	end
	for index, item in data.Packed do
		if item.uid == uid then
			table.remove(data.Packed, index)
			table.insert(data.Stash, item)
			notifyChanged(player, false)
			return true
		end
	end
	return false
end

-- Called by RaidService right after a Run is created: packed items become
-- the carried bag. Anything over the current bag size goes back to the stash
-- (e.g. a bigger bag was unequipped after packing).
function InventoryService:MovePackedIntoBag(player: Player)
	local data = getData(player)
	if not data or not data.Run then
		return
	end
	local capacity = bagSlotsFor(data)
	for _, item in data.Packed do
		if #data.Run.Carried < capacity then
			table.insert(data.Run.Carried, item)
		else
			table.insert(data.Stash, item)
		end
	end
	data.Packed = {}
	notifyChanged(player, false)
end

-- Undo of MovePackedIntoBag for a run that never started (teleport failed).
function InventoryService:MoveBagToPacked(player: Player)
	local data = getData(player)
	if not data or not data.Run then
		return
	end
	for _, item in data.Run.Carried do
		table.insert(data.Packed, item)
	end
	data.Run.Carried = {}
	notifyChanged(player, false)
end

---------------------------------------------------------------------------
-- Public API (server only): the bag during a run (Run.Carried)
---------------------------------------------------------------------------

function InventoryService:GetCarried(player: Player): { ItemInstance }
	local data = getData(player)
	return if data and data.Run then data.Run.Carried else {}
end

function InventoryService:GetFreeBagSlots(player: Player): number
	local data = getData(player)
	if not data or not data.Run then
		return 0
	end
	return math.max(0, bagSlotsFor(data) - #data.Run.Carried)
end

-- Creates an item from a template straight into the bag (loot pickup).
-- Returns the item, or nil if there is no run or no bag space.
function InventoryService:CreateIntoBag(player: Player, templateId: string): ItemInstance?
	local data = getData(player)
	if not data or not data.Run or #data.Run.Carried >= bagSlotsFor(data) then
		return nil
	end
	local item = self:CreateItem(templateId)
	if not item then
		return nil
	end
	table.insert(data.Run.Carried, item)
	notifyChanged(player, false)
	return item
end

-- Removes every carried item that can be sold to a merchant and returns them.
-- Only Valuables are sellable, and bound items never are (no free-gold loop).
function InventoryService:TakeSellableFromBag(player: Player): { ItemInstance }
	local data = getData(player)
	if not data or not data.Run then
		return {}
	end
	local sold: { ItemInstance } = {}
	local kept: { ItemInstance } = {}
	for _, item in data.Run.Carried do
		local template = Items[item.id]
		if template and template.kind == "Valuable" and not item.bound then
			table.insert(sold, item)
		else
			table.insert(kept, item)
		end
	end
	if #sold > 0 then
		data.Run.Carried = kept
		notifyChanged(player, false)
	end
	return sold
end

-- Extraction / safe return: moves every carried item into the stash.
-- The stash may go over StashSlots here on purpose: losing loot you
-- extracted with would feel terrible. Over the cap you just can't add more
-- until you make room.
function InventoryService:MoveBagToStash(player: Player): { ItemInstance }
	local data = getData(player)
	if not data or not data.Run then
		return {}
	end
	local moved = data.Run.Carried
	data.Run.Carried = {}
	for _, item in moved do
		table.insert(data.Stash, item)
	end
	notifyChanged(player, false)
	return moved
end

-- Death while Red: the bag and all equipped gear are lost (DESIGN §1).
-- The starter kit is never stored as items, so it survives automatically.
-- Returns everything that was lost (for the death summary).
function InventoryService:LoseRunItems(player: Player): { ItemInstance }
	local data = getData(player)
	if not data then
		return {}
	end
	normalize(data)
	local lost: { ItemInstance } = {}
	if data.Run then
		for _, item in data.Run.Carried do
			table.insert(lost, item)
		end
		data.Run.Carried = {}
	end
	for i = 1, #data.Equipped.Spells do
		local item = data.Equipped.Spells[i]
		if item then
			table.insert(lost, item)
			data.Equipped.Spells[i] = false
		end
	end
	if data.Equipped.Armor then
		table.insert(lost, data.Equipped.Armor)
		data.Equipped.Armor = false
	end
	if data.Equipped.Bag then
		table.insert(lost, data.Equipped.Bag)
		data.Equipped.Bag = false
	end
	notifyChanged(player, true)
	return lost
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
		local item = InventoryService:CreateItem(grant.templateId, true) -- bound: never sellable
		if item and #data.Stash < data.StashSlots then
			table.insert(data.Stash, item)
			if grant.equipKind then
				-- Direct equip: this runs once ever, before any run could matter
				equipFromStash(data, item.uid, grant.equipKind :: EquipKind, grant.equipIndex)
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
	local data = getData(player)
	if data and data.Run then
		Notify:FireClient(player, "Gear is locked during a run.", "bad")
		return
	end
	InventoryService:Equip(player, uid :: string, kind :: EquipKind, if kind == "Spell" then index :: number else nil)
end

local function onRequestUnequip(player: Player, kind: unknown, index: unknown)
	if not isValidKind(kind) or not isValidIndex(kind :: string, index) then
		return
	end
	if not passesRateLimit(player) then
		return
	end
	local data = getData(player)
	if data and data.Run then
		Notify:FireClient(player, "Gear is locked during a run.", "bad")
		return
	end
	InventoryService:Unequip(player, kind :: EquipKind, if kind == "Spell" then index :: number else nil)
end

local function onPackRequest(pack: boolean)
	return function(player: Player, uid: unknown)
		if typeof(uid) ~= "string" or #(uid :: string) > 64 then
			return
		end
		if not passesRateLimit(player) then
			return
		end
		local data = getData(player)
		if data and data.Run then
			Notify:FireClient(player, "You can't repack during a run.", "bad")
			return
		end
		if pack then
			if not InventoryService:Pack(player, uid :: string) then
				Notify:FireClient(player, "Your bag is full.", "bad")
			end
		else
			InventoryService:Unpack(player, uid :: string)
		end
	end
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
	RequestPack.OnServerEvent:Connect(onPackRequest(true))
	RequestUnpack.OnServerEvent:Connect(onPackRequest(false))

	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return InventoryService
