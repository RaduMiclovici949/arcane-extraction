--!strict
-- Saved settings on the client (0.46 WP16). Display + intent only: the
-- server (SettingsService) validates and saves; SettingsSnapshot is the
-- truth. Other controllers read prefs with Get / Watch:
--   Watch(fn(prefs)) runs now (defaults until the snapshot arrives) and on
--   every change.
-- Applied here: UI / text scale and colorblind palette (Util/Ui); the old
-- session attributes ReducedMotion / AimAssist / QuestWaypoints are mirrored
-- from the saved prefs so their readers keep working.
-- 0.48 Access (Access048): the saved touch layout (Settings.Layout, from the
-- snapshot) for TouchLayoutController: Layout() / OnLayout(fn(layout, ack))
-- where ack = { seq, ok } answers a RequestTouchLayout; the UI scale also
-- follows the device's preferred text size when "Follow the device text
-- size" is on (AccessRules.textScale, never smaller than the setting).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Settings = require(Shared.Config.Settings)
local SettingsRules = require(Shared.Util.SettingsRules)
local Net = require(Shared.Net)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local AccessRules = require(Shared.Util.AccessRules)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local SettingsController = {}

local prefs: { [string]: any } = SettingsRules.resolve({})
local pins: { string } = {}
local markers: { SettingsRules.Marker } = {}
local watchers: { ({ [string]: any }) -> () } = {}
local MIRRORED = { "ReducedMotion", "AimAssist", "QuestWaypoints" }
local layout: { [string]: any } = {}
local layoutCallbacks: { ({ [string]: any }, any) -> () } = {}

-- The platform's preferred text size name ("Medium" .. "Largest"), if the
-- engine exposes it on this client.
local function platformTextSize(): string?
	local ok, value = pcall(function()
		return (game:GetService("GuiService") :: any).PreferredTextSize
	end)
	return if ok and typeof(value) == "EnumItem" then (value :: EnumItem).Name else nil
end

local function textScale(): number
	if FeatureFlags.isEnabled("Access048") and prefs.DeviceTextSize ~= false then
		return AccessRules.textScale(prefs.TextScale, platformTextSize())
	end
	return prefs.TextScale
end

local function apply()
	Ui.setScale(textScale())
	Ui.setPalette(SettingsRules.palette(prefs.Colorblind))
	for _, key in MIRRORED do
		LocalPlayer:SetAttribute(key, prefs[key])
	end
	for _, watcher in watchers do
		task.spawn(watcher, prefs)
	end
end

function SettingsController:Get(key: string): any
	return prefs[key]
end

function SettingsController:All(): { [string]: any }
	return prefs
end

function SettingsController:Watch(callback: ({ [string]: any }) -> ())
	table.insert(watchers, callback)
	task.spawn(callback, prefs)
end

-- Intent: change one pref. Shown at once; the snapshot confirms or reverts.
function SettingsController:Set(key: string, value: any)
	local ok, normalized = SettingsRules.validate(key, value, prefs)
	if not ok then
		return false
	end
	prefs = table.clone(prefs)
	prefs[key] = normalized
	apply()
	Net.get("RequestSetPref"):FireServer(key, normalized)
	return true
end

-- 0.48 Access: the saved touch layout (validated again by TouchLayoutRules).
function SettingsController:Layout(): { [string]: any }
	return layout
end

function SettingsController:OnLayout(callback: ({ [string]: any }, any) -> ())
	table.insert(layoutCallbacks, callback)
end

function SettingsController:Pins(): { string }
	return pins
end

function SettingsController:SetPin(questId: string, on: boolean)
	Net.get("RequestQuestPin"):FireServer(questId, on)
end

function SettingsController:Markers(): { SettingsRules.Marker }
	return markers
end

function SettingsController:AddMarker(x: number, z: number)
	Net.get("RequestMapMarker"):FireServer("Add", x, z)
end

function SettingsController:RemoveMarker(index: number)
	Net.get("RequestMapMarker"):FireServer("Remove", index)
end

-- Should a server notification of this kind be shown (QOL.42)?
function SettingsController:NotifyAllowed(kind: string?): boolean
	return SettingsRules.allowed(prefs, kind)
end

function SettingsController:Init(_registry) end

function SettingsController:Start()
	Net.get("SettingsSnapshot").OnClientEvent:Connect(function(snapshot: any)
		if typeof(snapshot) ~= "table" then
			return
		end
		prefs = SettingsRules.resolve(snapshot.prefs or {})
		pins = SettingsRules.pinsOf({ Pins = snapshot.pins })
		local mapId = if typeof(snapshot.mapId) == "string" then snapshot.mapId else "?"
		markers = SettingsRules.markersOf({ Markers = { [mapId] = snapshot.markers } }, mapId)
		if typeof(snapshot.layout) == "table" then
			layout = SettingsRules.layoutOf({ Layout = snapshot.layout })
			local ack = if typeof(snapshot.layoutAck) == "table" then snapshot.layoutAck else nil
			for _, callback in layoutCallbacks do
				task.spawn(callback, layout, ack)
			end
		end
		apply()
	end)
	apply()
	-- schema sanity for the Settings tab (unknown group = a config bug)
	for key, pref in Settings.Prefs do
		if not table.find(Settings.Groups, pref.group) then
			warn(`[SettingsController] {key} has an unknown group {pref.group}`)
		end
	end
end

return SettingsController
