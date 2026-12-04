--!strict
-- 0.47 C03 noncombat rare flex (RareProvenance flag). Owns no save data:
-- the line is derived from the player's stash (InventoryService, owner of
-- items) and their ShowRareFlex pref (SettingsService, owner of prefs).
-- Sets the Player attribute "RareFlex" (fixed-template text, Shared/Util/
-- RareFlex) in the Tavern and the Neighborhood only; in expedition maps the
-- attribute is never set, so the nameplate shows nothing there.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local RareFlex = require(Shared.Util.RareFlex)

local RareFlexService = {}

local InventoryService: any
local SettingsService: any

local ATTRIBUTE = "RareFlex"

-- The line this player shows now (nil = none). Pure read.
function RareFlexService:LineFor(player: Player): string?
	local prefs = SettingsService:Get(player)
	if not RareFlex.allowed(PlaceInfo.kind(), FeatureFlags.isEnabled("RareProvenance"), prefs.ShowRareFlex) then
		return nil
	end
	local pick = RareFlex.best(InventoryService:GetStash(player))
	return if pick then RareFlex.label(pick) else nil
end

local function refresh(player: Player)
	if player.Parent == nil then
		return
	end
	player:SetAttribute(ATTRIBUTE, RareFlexService:LineFor(player))
end

function RareFlexService:Init(registry)
	InventoryService = registry.InventoryService
	SettingsService = registry.SettingsService
end

function RareFlexService:Start()
	if not RareFlex.Places[PlaceInfo.kind()] or not FeatureFlags.isEnabled("RareProvenance") then
		return -- maps never show a flex; flag off = nothing to do
	end
	InventoryService:OnChanged(refresh)
	SettingsService:OnPrefChanged(function(player: Player, key: string)
		if key == "ShowRareFlex" then
			refresh(player)
		end
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(refresh, player)
	end
end

return RareFlexService
