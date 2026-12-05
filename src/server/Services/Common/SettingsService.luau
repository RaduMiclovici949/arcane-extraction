--!strict
-- Owner of the save's `Settings` (v23, 0.46 WP16): { Prefs = { [key] = value,
-- Pins = { questId }, Markers = { [mapId] = { {x, z} } } } }.
-- Whitelist schema: Config/Settings; rules: Shared/Util/SettingsRules.
--   RequestSetPref(key, value)            one pref (types/range/enum/key conflicts)
--   RequestQuestPin(questId, on)          tracked quests (FD42.21.b)
--   RequestMapMarker("Add", x, z) / ("Remove", index)   personal markers (FD42.39.a)
--   -> SettingsSnapshot({ prefs, pins, markers, mapId }) to that player
-- 0.48 Access (WP09, flag Access048; contract C-OWN): owner of
-- Settings.Layout[controlId] = { X, Y, S } (save v34), the custom touch layout.
--   RequestTouchLayout("Set", layout, seq) / ("Reset", nil, seq)
--   validated by SettingsRules.validateLayout: a whole layout, all entries
--   valid or refused (the saved one stays); the snapshot then carries
--   `layout` (cleaned: a bad saved entry falls back to its default) and
--   `layoutAck = { seq, ok }` for the request (TxAck on the client).
--   Flag off: the remote does nothing and the snapshot has no layout.
-- Settings change nothing the server trusts: they are display / input choices.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Settings = require(Shared.Config.Settings)
local SettingsRules = require(Shared.Util.SettingsRules)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local SettingsService = {}

local DataService: any
local Snapshot = Net.get("SettingsSnapshot")
local canSet = RateLimit.new(0.1)
local canPin = RateLimit.new(0.25)
local canMark = RateLimit.new(0.25)
local canLayout = RateLimit.new(0.5) -- [DEFAULT] (0.48 autonomous design)
local prefCallbacks: { (Player, string) -> () } = {} -- 0.47 C03: OnPrefChanged

local function mapKey(): string
	return PlaceInfo.mapId() or PlaceInfo.kind()
end

local function prefsOf(player: Player): { [string]: any }?
	local data = DataService:GetData(player)
	if not data then
		return nil
	end
	data.Settings = data.Settings or { Prefs = {} }
	data.Settings.Prefs = if type(data.Settings.Prefs) == "table" then data.Settings.Prefs else {}
	return data.Settings.Prefs
end

local function accessOn(): boolean
	return FeatureFlags.isEnabled("Access048")
end

local function send(player: Player, layoutAck: { seq: number, ok: boolean }?)
	local stored = prefsOf(player)
	if not stored then
		return
	end
	local snapshot: { [string]: any } = {
		prefs = SettingsRules.resolve(stored),
		pins = SettingsRules.pinsOf(stored),
		markers = SettingsRules.markersOf(stored, mapKey()),
		mapId = mapKey(),
	}
	if accessOn() then
		local data = DataService:GetData(player)
		snapshot.layout = SettingsRules.layoutOf(data and data.Settings)
		snapshot.layoutAck = layoutAck
	end
	Snapshot:FireClient(player, snapshot)
end

-- Validation order: types/range (SettingsRules) -> rate limit -> loaded -> rules
local function onSetPref(player: Player, key: unknown, value: unknown)
	if type(key) ~= "string" or Settings.Prefs[key] == nil or not canSet(player) then
		return
	end
	if not SettingsRules.active(Settings.Prefs[key]) then
		return -- 0.48: a flagged pref (e.g. Targeting048) can't be set while its flag is off
	end
	local stored = prefsOf(player)
	if not stored then
		return
	end
	local ok, normalized = SettingsRules.validate(key, value, stored)
	if ok then
		stored[key] = if normalized == Settings.Prefs[key].default then nil else normalized
		for _, callback in prefCallbacks do
			task.spawn(callback, player, key)
		end
	end
	send(player) -- a refused value snaps the client back to the saved one
end

local function onPin(player: Player, questId: unknown, on: unknown)
	if type(questId) ~= "string" or type(on) ~= "boolean" or not canPin(player) then
		return
	end
	local stored = prefsOf(player)
	if not stored then
		return
	end
	local ok, pins = SettingsRules.pin(SettingsRules.pinsOf(stored), questId, on)
	if ok then
		stored.Pins = pins
	end
	send(player)
end

local function onMarker(player: Player, action: unknown, a: unknown, b: unknown)
	if (action ~= "Add" and action ~= "Remove") or not canMark(player) then
		return
	end
	local stored = prefsOf(player)
	if not stored then
		return
	end
	local key = mapKey()
	local markers = SettingsRules.markersOf(stored, key)
	local ok, changed
	if action == "Add" then
		ok, changed = SettingsRules.addMarker(markers, a, b)
	else
		ok, changed = SettingsRules.removeMarker(markers, a)
	end
	if ok then
		stored.Markers = if type(stored.Markers) == "table" then stored.Markers else {}
		stored.Markers[key] = changed
	end
	send(player)
end

-- 0.48 Access: types -> NaN / range (SettingsRules) -> rate limit -> loaded
-- -> flag. "Set" replaces the whole layout atomically; "Reset" clears it.
local function onTouchLayout(player: Player, action: unknown, layout: unknown, seq: unknown)
	if action ~= "Set" and action ~= "Reset" then
		return
	end
	local ack = if type(seq) == "number" and seq == seq and seq >= 0 and seq <= 1e9 and seq % 1 == 0 then seq else 0
	local ok, normalized = true, nil
	if action == "Set" then
		ok, normalized = SettingsRules.validateLayout(layout)
	end
	if not canLayout(player) or not accessOn() then
		return
	end
	local data = DataService:GetData(player)
	if not data then
		return
	end
	if ok then
		data.Settings = if type(data.Settings) == "table" then data.Settings else { Prefs = {} }
		data.Settings.Layout = if action == "Reset" then {} else normalized
	end
	send(player, { seq = ack, ok = ok })
end

-- Owner API: the resolved prefs (defaults for anything unset).
function SettingsService:Get(player: Player): { [string]: any }
	local stored = prefsOf(player)
	return SettingsRules.resolve(stored or {})
end

-- 0.47 C03: runs after a pref was saved (player, key), e.g. RareFlexService.
function SettingsService:OnPrefChanged(callback: (Player, string) -> ())
	table.insert(prefCallbacks, callback)
end

function SettingsService:Init(registry)
	DataService = registry.DataService
end

function SettingsService:Start()
	Net.get("RequestSetPref").OnServerEvent:Connect(onSetPref)
	Net.get("RequestQuestPin").OnServerEvent:Connect(onPin)
	Net.get("RequestMapMarker").OnServerEvent:Connect(onMarker)
	Net.get("RequestTouchLayout").OnServerEvent:Connect(onTouchLayout)
	DataService:OnLoaded(function(player: Player)
		send(player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(send, player)
	end
end

return SettingsService
