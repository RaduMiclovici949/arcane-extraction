--!strict
-- 0.48 WP06 two-stage discovery, stage two (flag Loot048; PX03-060,
-- PX04-11 / 12; docs/audits/0.48/LOOT.md). Display only.
-- The run summary (RunEnded in Studio, teleport data on arrival) is never
-- trusted on its own: a ceremony plays only for items whose uid is in the
-- server's InventorySnapshot stash afterwards (Shared/Util/LootPresentation
-- .ceremonies), so a death, an arrest or a refused settlement never
-- celebrates anything. The homecoming line counts the same verified items.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FeatureFlags = require(Shared.Util.FeatureFlags)
local LootPresentation = require(Shared.Util.LootPresentation)
local Net = require(Shared.Net)
local LootCeremony = require(script.Parent.Parent.Parent.Util.LootCeremony)

local LootCeremonyController = {}

local InventoryController: any
local SettingsController: any
local pending: any = nil -- the latest Extracted summary waiting for its stash proof
local WAIT_SECONDS = 20 -- [DEFAULT] (0.48 autonomous design) how long a summary waits for its snapshot

local function enabled(): boolean
	return FeatureFlags.isEnabled("Loot048")
end

local function secured(summary: any, stash: { any }): number
	local byUid: { [string]: boolean } = {}
	for _, item in stash do
		if type(item) == "table" and type(item.uid) == "string" then
			byUid[item.uid] = true
		end
	end
	local count = 0
	for _, entry in (if type(summary.items) == "table" then summary.items else {}) :: { any } do
		if type(entry) == "table" and type(entry.uid) == "string" and byUid[entry.uid] then
			count += 1
		end
	end
	return count
end

-- Plays once the stash proves the items arrived (or never, if it doesn't).
local function try(snapshot: any)
	local summary = pending
	if not summary or type(snapshot) ~= "table" or type(snapshot.stash) ~= "table" or snapshot.inRun then
		return
	end
	local count = secured(summary, snapshot.stash)
	if count == 0 then
		return -- not settled into this stash (yet): no celebration
	end
	pending = nil
	LootCeremony.present(LootPresentation.ceremonies(summary, snapshot.stash), count)
end

local function onSummary(summary: any)
	if not enabled() or type(summary) ~= "table" or summary.outcome ~= "Extracted" then
		return
	end
	pending = summary
	task.delay(WAIT_SECONDS, function()
		if pending == summary then
			pending = nil
		end
	end)
	local current = InventoryController:Get()
	if current then
		try(current)
	end
end

function LootCeremonyController:Init(registry)
	InventoryController = registry.InventoryController
	SettingsController = registry.SettingsController
end

function LootCeremonyController:Start()
	if not enabled() then
		return
	end
	LootCeremony.setPrefs(SettingsController:All())
	SettingsController:Watch(function(prefs)
		LootCeremony.setPrefs(prefs)
	end)
	InventoryController:OnChanged(try)
	Net.get("RunEnded").OnClientEvent:Connect(onSummary)
	local ok, data = pcall(function()
		return TeleportService:GetLocalPlayerTeleportData()
	end)
	if ok and typeof(data) == "table" and data.runSummary then
		onSummary(data.runSummary)
	end
end

return LootCeremonyController
