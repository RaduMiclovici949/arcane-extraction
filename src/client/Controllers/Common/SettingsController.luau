--!strict
-- Saved settings on the client (0.46 WP16). Display + intent only: the
-- server (SettingsService) validates and saves; SettingsSnapshot is the
-- truth. Other controllers read prefs with Get / Watch:
--   Watch(fn(prefs)) runs now (defaults until the snapshot arrives) and on
--   every change.
-- Applied here: UI / text scale and colorblind palette (Util/Ui); the old
-- session attributes ReducedMotion / AimAssist / QuestWaypoints are mirrored
-- from the saved prefs so their readers keep working.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Settings = require(Shared.Config.Settings)
local SettingsRules = require(Shared.Util.SettingsRules)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local SettingsController = {}

local prefs: { [string]: any } = SettingsRules.resolve({})
local pins: { string } = {}
local markers: { SettingsRules.Marker } = {}
local watchers: { ({ [string]: any }) -> () } = {}
local MIRRORED = { "ReducedMotion", "AimAssist", "QuestWaypoints" }

local function apply()
	Ui.setScale(prefs.TextScale)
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
