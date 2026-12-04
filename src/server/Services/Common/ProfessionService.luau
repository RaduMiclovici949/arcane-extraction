--!strict
-- 0.47 F professions (bible F04, GDE-J01-10; docs/audits/0.47/F/PROFESSIONS.md).
-- Owner of the save's `Professions` record (v30; Shared/Util/ProfessionRules):
-- profession xp, today's per-target caps and credited outcomes, the garden
-- plantings and the committed restoration counts. Flag Professions047.
--
-- XP only follows a verified outcome another owner already committed, named
-- by a unique action key (ProfessionRules.award: never twice, at most the
-- daily cap per target). The callers and their sources (Config/Professions047
-- .Sources):
--   Gather / Task  GatherService (a node, a work source)
--   Potion / Rune  CraftingService (a Cauldron consumable, a runestone
--                  recipe), RunestoneService (a runestone set into gear)
--   Restore / Sink ServiceDeskService, GardenService (home Workshop, FA-0.47-11)
--   Garden         GardenService (a mature harvest)
--   Secret         a committed "discovery:<id>" receipt (LedgerEvents)
--   Research       a committed "research:<id>" receipt (LedgerEvents)
-- Trades, purchases, idle time, cancelled or refused actions never credit.
-- Rank 5 / 6 give cosmetic titles (UnlockService); nothing gives power.
-- Rank 3 / 4 unlock the profession orders (0.47 G commissions, OB-F-51:
-- Config/ProfessionOrders047, fulfilled at a site service desk by the Map
-- ProfessionOrderService); the snapshot says which are done this cycle.
-- RequestProfessionSnapshot() -> ProfessionSnapshot (ranks + garden).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Professions = require(Shared.Config.Professions047)
local Gardening = require(Shared.Config.Gardening047)
local Cosmetics = require(Shared.Config.Cosmetics)
local ProfessionRules = require(Shared.Util.ProfessionRules)
local ProfessionOrders = require(Shared.Util.ProfessionOrders)
local GardenRules = require(Shared.Util.GardenRules)
local PropertyRooms = require(Shared.Util.PropertyRooms)
local Relocation = require(Shared.Util.Relocation)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Clock = require(Util.Clock)
local RateLimit = require(Util.RateLimit)
local LedgerEvents = require(Util.LedgerEvents)

local ProfessionService = {}

local DataService: any
local UnlockService: any
local ReceiptService: any -- 0.47 G commissions: which orders are done this cycle

local Notify = Net.get("Notify")
local Snapshot = Net.get("ProfessionSnapshot")
local canRequest = RateLimit.new(0.5)

function ProfessionService:Enabled(): boolean
	return FeatureFlags.isEnabled(Professions.Flag)
end

-- The save record (nil when not loaded). Owner-internal: callers use the API.
local function stateOf(player: Player): ProfessionRules.State?
	local data = DataService:GetData(player)
	local state = data and data.Professions
	return if type(state) == "table" then state else nil
end

local function grantTitles(player: Player, trackKey: string, rank: number)
	if not UnlockService then
		return
	end
	for _, titleId in ProfessionRules.titlesAt(trackKey, rank) do
		local cosmetic = (Cosmetics :: any)[titleId]
		if cosmetic and not UnlockService:Has(player, `Cosmetic_{titleId}`) then
			UnlockService:Grant(
				player,
				`Cosmetic_{titleId}`,
				Text.format("Profession.TitleUnlocked", { title = cosmetic.displayName })
			)
		end
	end
end

local function gardenView(state: ProfessionRules.State?, now: number): { any }
	local out = {}
	for slot, planting in (if state then state.Garden else {}) :: { [string]: any } do
		local profile = Gardening.ById[planting.P]
		table.insert(out, {
			slot = slot,
			profile = planting.P,
			name = if profile then profile.name else planting.P,
			left = GardenRules.remaining(planting, now),
		})
	end
	table.sort(out, function(a, b)
		return a.slot < b.slot
	end)
	return out
end

function ProfessionService:Push(player: Player)
	local state = stateOf(player)
	if not state or not self:Enabled() then
		return
	end
	local now = Clock.now()
	local data = DataService:GetData(player)
	Snapshot:FireClient(player, {
		tracks = ProfessionRules.view(state),
		garden = gardenView(state, now),
		greenhouse = PropertyRooms.greenhouseSlots(data),
		facilityTier = Relocation.facilityTier(data),
		now = now,
		orders = if ReceiptService
			then ProfessionOrders.doneMap(function(key: string): boolean
				return ReceiptService:Has(player, key)
			end, now)
			else {},
		-- FA-0.47-15: salvage chips paid this week
		salvage = if ReceiptService
			then ProfessionOrders.salvageView(function(key: string): boolean
				return ReceiptService:Has(player, key)
			end, now)
			else {},
	})
end

-- Credits the verified outcome `actionKey` (unique) on `target` to the track of
-- `source` (Config/Professions047.Sources). `amount` = the bible xp of that
-- outcome (default Professions047.Xp). Returns the xp granted (0 = none).
function ProfessionService:Credit(
	player: Player,
	source: string,
	target: string,
	actionKey: string,
	amount: number?
): number
	local trackKey = Professions.Sources[source]
	local state = stateOf(player)
	if not trackKey or not state or not self:Enabled() then
		return 0
	end
	local award = ProfessionRules.award(state, trackKey, target, actionKey, amount or Professions.Xp, Clock.now())
	if award.granted <= 0 then
		return 0
	end
	local track = Professions.ByKey[trackKey]
	player:SetAttribute(`Prof_{trackKey}`, award.after)
	if award.after > award.before then
		Notify:FireClient(player, Text.format("Profession.RankUp", { track = track.name, rank = award.after }), "good")
		grantTitles(player, trackKey, award.after)
	end
	self:Push(player)
	return award.granted
end

-- Rank of a track (1 when nothing earned / not loaded).
function ProfessionService:Rank(player: Player, trackKey: string): number
	local state = stateOf(player)
	local track = Professions.ByKey[trackKey]
	if not state or not track then
		return 1
	end
	return ProfessionRules.rank(track, state.Xp[trackKey] or 0)
end

-- Rank 2 "quality information" of a source's track.
function ProfessionService:ShowsQuality(player: Player, source: string): boolean
	local trackKey = Professions.Sources[source]
	return trackKey ~= nil and ProfessionRules.showsQuality(stateOf(player), trackKey)
end

-- Restoration: committed services per profile (OB-F-28 cache instances).
function ProfessionService:RestoredCount(player: Player, profileId: string): number
	local state = stateOf(player)
	return if state then state.Restored[profileId] or 0 else 0
end

function ProfessionService:NoteRestored(player: Player, profileId: string)
	local state = stateOf(player)
	if state then
		state.Restored[profileId] = (state.Restored[profileId] or 0) + 1
	end
end

-- OB-F-28: the service count a restoration cache answered (inside its receipt).
function ProfessionService:NoteCache(player: Player, cacheKey: string, count: number)
	local state = stateOf(player)
	if state then
		state.Restored[cacheKey] = count
	end
end

-- Garden (read-only copy of the plantings).
function ProfessionService:Garden(player: Player): { [string]: GardenRules.Planting }
	local state = stateOf(player)
	local out: { [string]: GardenRules.Planting } = {}
	for slot, planting in (if state then state.Garden else {}) :: { [string]: any } do
		out[slot] = { P = planting.P, At = planting.At }
	end
	return out
end

-- Records a planting (the caller checked GardenRules.plantRefusal and took the
-- seed in the same step). False when the slot is taken / not loaded.
function ProfessionService:Plant(player: Player, slot: string, profileId: string): boolean
	local state = stateOf(player)
	if not state or state.Garden[slot] ~= nil or not Gardening.ById[profileId] then
		return false
	end
	state.Garden[slot] = { P = profileId, At = Clock.now() }
	return true
end

-- Empties a ripe slot and returns its profile id (nil = nothing ripe there).
-- The caller grants the yield in the same receipt step (GardenService).
function ProfessionService:TakeHarvest(player: Player, slot: string): string?
	local state = stateOf(player)
	if not state or GardenRules.harvestRefusal(state.Garden, slot, Clock.now()) then
		return nil
	end
	local profileId = state.Garden[slot].P
	state.Garden[slot] = nil
	return profileId
end

-- Archaeology / Arcane Scholarship: credit committed receipts.
local function onReceipt(player: Player?, event: any)
	if not player or event.kind ~= "ReceiptCommitted" or type(event.key) ~= "string" then
		return
	end
	local secret = string.match(event.key, "^discovery:(.+)$")
	if secret then
		ProfessionService:Credit(player, "Secret", secret, event.key)
		return
	end
	local research = string.match(event.key, "^research:(.+)$")
	if research then
		ProfessionService:Credit(player, "Research", research, event.key)
	end
end
ProfessionService._onReceipt = onReceipt -- tests

local function onLoaded(player: Player, data: any)
	if not ProfessionService:Enabled() or type(data.Professions) ~= "table" then
		return
	end
	for _, track in Professions.List do
		local rank = ProfessionRules.rank(track, data.Professions.Xp[track.key] or 0)
		player:SetAttribute(`Prof_{track.key}`, rank)
		grantTitles(player, track.key, rank) -- a title a rank earned is never missing
	end
	ProfessionService:Push(player)
end

function ProfessionService:Init(registry)
	DataService = registry.DataService
	UnlockService = registry.UnlockService
	ReceiptService = registry.ReceiptService
end

function ProfessionService:Start()
	LedgerEvents.subscribe(onReceipt)
	DataService:OnLoaded(onLoaded)
	Net.get("RequestProfessionSnapshot").OnServerEvent:Connect(function(player: Player)
		if canRequest(player) then
			ProfessionService:Push(player)
		end
	end)
	-- Studio only (bench hook, mock saves): ServerStorage.DebugProfessionXp:Fire(
	-- player, trackKey, xp) sets a track's xp, so the rank 3 / 4 order gates
	-- can be checked without days of capped gathering. Never in a live game.
	if game:GetService("RunService"):IsStudio() then
		local debugHook = Instance.new("BindableEvent")
		debugHook.Name = "DebugProfessionXp"
		debugHook.Event:Connect(function(player: Player, trackKey: string, xp: number)
			local state = stateOf(player)
			local track = Professions.ByKey[trackKey]
			if not state or not track or type(xp) ~= "number" then
				return
			end
			state.Xp[trackKey] = math.max(0, math.floor(xp))
			player:SetAttribute(`Prof_{trackKey}`, ProfessionRules.rank(track, state.Xp[trackKey]))
			ProfessionService:Push(player)
		end)
		debugHook.Parent = game:GetService("ServerStorage")
	end
end

return ProfessionService
