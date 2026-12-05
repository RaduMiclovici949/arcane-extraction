--!strict
-- 0.47 C02: the one owner of runestone sockets (Config/Runestones, rules in
-- Shared/Util/SocketRules). GearProgression flag; Tavern workbench or a
-- home Wand Workshop; never during a run. Both the runestone and the gear
-- must be in your stash (so equipped stats and gear score change only when
-- you equip it again, through the normal recompute).
--   RequestSocket(gearUid, runeUid): pay the runestone's fee; the runestone
--     item is used up and its id is saved on the gear (`rs`). One
--     InventoryService transaction: all or nothing.
--   RequestUnsocket(gearUid): free; the runestone is destroyed (no refund,
--     no duplicated reagent). Also one transaction.
-- Stores nothing itself: items belong to InventoryService, gold to
-- DataService. Replies with Notify; InventorySnapshot follows the change.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Crafting = require(Shared.Config.Crafting)
local Runestones = require(Shared.Config.Runestones)
local SocketRules = require(Shared.Util.SocketRules)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local RunestoneService = {}
-- Place-specific services this one uses when they exist (nil elsewhere). Loader enforces it.
RunestoneService.OptionalDependencies = { "BuildingService" }

local DataService: any
local InventoryService: any
local BuildingService: any -- Neighborhood only
local ProfessionService: any -- 0.47 F professions (Common)
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.5)

local function validUid(value: unknown): boolean
	return typeof(value) == "string" and #(value :: string) > 0 and #(value :: string) <= 64
end

-- Why this player can't use a socket bench here (nil = allowed).
function RunestoneService:Blocked(player: Player): string?
	if not FeatureFlags.isEnabled("GearProgression") then
		return "Runestone.NotAvailable"
	end
	local data = DataService:GetData(player)
	if not data or data.Run then
		return "Runestone.NotDuringRun"
	end
	local kind = PlaceInfo.kind()
	if kind == "Tavern" then
		return nil
	end
	if kind == "Neighborhood" and BuildingService then
		return if BuildingService:GetLevel(player, Crafting.Stations.Workshop) > 0
			then nil
			else "Runestone.NeedsWorkshop"
	end
	return "Runestone.NotAvailable"
end

local function stashItem(player: Player, uid: string): any?
	for _, item in InventoryService:GetStash(player) do
		if item.uid == uid then
			return item
		end
	end
	return nil
end

-- 0.48 WP03 hook: a committed socketing (DiscoveryService "used").
local socketedCallbacks: { (Player, string) -> () } = {}
function RunestoneService:OnSocketed(callback: (Player, string) -> ())
	table.insert(socketedCallbacks, callback)
end

-- Sets `runeUid` into `gearUid`. Returns nil on success, else a Strings key.
function RunestoneService:Socket(player: Player, gearUid: string, runeUid: string): string?
	local blocked = self:Blocked(player)
	if blocked then
		return blocked
	end
	local gear, rune = stashItem(player, gearUid), stashItem(player, runeUid)
	if not gear or not rune then
		return "Runestone.NotInStash"
	end
	local why = SocketRules.canSocket(gear, rune)
	if why then
		return why
	end
	local profile = Runestones.ById[rune.id]
	local ok = InventoryService:Transact(player, {
		reason = `Socket:{gearUid}`,
		spendGold = if profile.fee > 0 then profile.fee else nil,
		takeUid = runeUid,
		setFields = { uid = gearUid, fields = { rs = profile.id } },
	})
	-- 0.47 F professions: a verified rune attach credits Runecrafting
	if ok and ProfessionService then
		ProfessionService:Credit(player, "Rune", profile.id, `socket:{gearUid}:{runeUid}`)
	end
	if ok then
		for _, callback in socketedCallbacks do
			task.spawn(callback, player, profile.id)
		end
	end
	return if ok then nil else "Runestone.CantPay"
end

-- Removes (destroys) the runestone in `gearUid`. nil on success, else a key.
function RunestoneService:Unsocket(player: Player, gearUid: string): string?
	local blocked = self:Blocked(player)
	if blocked then
		return blocked
	end
	local gear = stashItem(player, gearUid)
	if not gear then
		return "Runestone.NotInStash"
	end
	local why = SocketRules.canUnsocket(gear)
	if why then
		return why
	end
	local ok = InventoryService:Transact(player, {
		reason = `Unsocket:{gearUid}`,
		setFields = { uid = gearUid, clear = { "rs" } },
	})
	return if ok then nil else "Runestone.NotInStash"
end

local function onSocket(player: Player, gearUid: unknown, runeUid: unknown)
	-- types -> ranges -> rate limit -> state -> rules (CLAUDE.md rule 5)
	if not validUid(gearUid) or not validUid(runeUid) or gearUid == runeUid or not canRequest(player) then
		return
	end
	local runeItem = stashItem(player, runeUid :: string)
	local runeId = runeItem and runeItem.id
	local why = RunestoneService:Socket(player, gearUid :: string, runeUid :: string)
	if why then
		Notify:FireClient(player, Text.get(why), "bad")
		return
	end
	local gear = stashItem(player, gearUid :: string)
	local gearTemplate = gear and Items[gear.id]
	local runeTemplate = runeId and Items[runeId]
	Notify:FireClient(
		player,
		Text.format("Runestone.Socketed", {
			rune = if runeTemplate then runeTemplate.displayName else "?",
			item = if gearTemplate then gearTemplate.displayName else "?",
		}),
		"good"
	)
end

local function onUnsocket(player: Player, gearUid: unknown)
	if not validUid(gearUid) or not canRequest(player) then
		return
	end
	local why = RunestoneService:Unsocket(player, gearUid :: string)
	if why then
		Notify:FireClient(player, Text.get(why), "bad")
		return
	end
	Notify:FireClient(player, Text.get("Runestone.Removed"), "info")
end

function RunestoneService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	BuildingService = registry.BuildingService
	ProfessionService = registry.ProfessionService
end

function RunestoneService:Start()
	local kind = PlaceInfo.kind()
	if kind == "Tavern" or kind == "Neighborhood" then
		Net.get("RequestSocket").OnServerEvent:Connect(onSocket)
		Net.get("RequestUnsocket").OnServerEvent:Connect(onUnsocket)
	end
end

return RunestoneService
