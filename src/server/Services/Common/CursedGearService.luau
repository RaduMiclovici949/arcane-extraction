--!strict
-- 0.47 C02: cursed EQUIPMENT (Config/CursedEquipment; rules in
-- Shared/Util/CurseRules). The gear counterpart of the Map's CurseService.
--   * Disclosure before equip (always on, every place): the first equip
--     request of an uncleansed cursed item in a session is refused with the
--     penalty text; equipping it again accepts it. Item info and the equip
--     preview show the same text (no silent curses).
--   * The penalty itself is a stat modifier added by GearService while the
--     item is equipped; unequipping always works (removal is lawful).
--   * RequestPurify(uid) (GearProgression flag; Tavern = public specialist,
--     or a home Cauldron Hut; never during a run): pay the entry's gold fee
--     + materials and the SAME item gets `cleansed` (one InventoryService
--     transaction). No new rolls, no extra power.
-- Stores only the session's disclosure memory (never saved).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Crafting = require(Shared.Config.Crafting)
local CurseRules = require(Shared.Util.CurseRules)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local CursedGearService = {}
-- Place-specific services this one uses when they exist (nil elsewhere). Loader enforces it.
CursedGearService.OptionalDependencies = { "BuildingService" }

local DataService: any
local InventoryService: any
local BuildingService: any -- Neighborhood only
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.5)

local disclosed: { [Player]: { [string]: boolean } } = {}

-- Equip guard: nil = may equip; else the disclosure message (first time).
function CursedGearService:Guard(player: Player, item: any): string?
	local text = CurseRules.equipmentText(item, Items)
	if not text or type(item.uid) ~= "string" then
		return nil
	end
	local seen = disclosed[player]
	if not seen then
		seen = {}
		disclosed[player] = seen
	end
	if seen[item.uid] then
		return nil
	end
	seen[item.uid] = true
	local template = Items[item.id]
	return Text.format("CursedGear.Disclose", { name = template and template.displayName or "?", text = text })
end

-- 0.48 WP03 hook: a committed purification (DiscoveryService "used").
local purifiedCallbacks: { (Player, string) -> () } = {}
function CursedGearService:OnPurified(callback: (Player, string) -> ())
	table.insert(purifiedCallbacks, callback)
end

-- Purifies the cursed gear `uid` in the stash. nil on success, else a Strings key.
function CursedGearService:Purify(player: Player, uid: string): string?
	if not FeatureFlags.isEnabled("GearProgression") then
		return "CursedGear.NotAvailable"
	end
	local data = DataService:GetData(player)
	if not data or data.Run then
		return "CursedGear.NotDuringRun"
	end
	local kind = PlaceInfo.kind()
	if kind == "Neighborhood" then
		if not BuildingService or BuildingService:GetLevel(player, Crafting.Stations.Cauldron) <= 0 then
			return "CursedGear.NeedsCauldron"
		end
	elseif kind ~= "Tavern" then
		return "CursedGear.NotAvailable"
	end
	local item: any = nil
	for _, candidate in InventoryService:GetStash(player) do
		if candidate.uid == uid then
			item = candidate
		end
	end
	if not item then
		return "CursedGear.NotInStash"
	end
	local entry = CurseRules.equipmentEntry(item, Items)
	if not entry then
		return "CursedGear.NotCursed"
	end
	local ok = InventoryService:Transact(player, {
		reason = `Purify:{uid}`,
		spendGold = entry.purify.gold,
		takeMaterials = table.clone(entry.purify.materials),
		setFields = { uid = uid, fields = { cleansed = true } },
	})
	if ok then
		for _, callback in purifiedCallbacks do
			task.spawn(callback, player, item.id)
		end
	end
	return if ok then nil else "CursedGear.CantPay"
end

local function onPurify(player: Player, uid: unknown)
	-- types -> ranges -> rate limit -> state -> rules (CLAUDE.md rule 5)
	if typeof(uid) ~= "string" or #(uid :: string) == 0 or #(uid :: string) > 64 or not canRequest(player) then
		return
	end
	local why = CursedGearService:Purify(player, uid :: string)
	Notify:FireClient(player, Text.get(if why then why else "CursedGear.Purified"), if why then "bad" else "good")
end

function CursedGearService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	BuildingService = registry.BuildingService
end

function CursedGearService:Start()
	InventoryService:AddEquipGuard(function(player: Player, item: any): string?
		return CursedGearService:Guard(player, item)
	end)
	local kind = PlaceInfo.kind()
	if kind == "Tavern" or kind == "Neighborhood" then
		Net.get("RequestPurify").OnServerEvent:Connect(onPurify)
	end
	Players.PlayerRemoving:Connect(function(player)
		disclosed[player] = nil
	end)
end

return CursedGearService
