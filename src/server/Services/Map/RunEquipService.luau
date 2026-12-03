--!strict
-- 0.46 GC.A.11: decides when looted gear may be equipped during a run
-- (rules in Util/RunEquip). Tracks the last combat moment per player (hostile
-- damage taken or dealt, accepted casts) and hands InventoryService the gate;
-- InventoryService owns the swap itself (bag <-> equipped slot).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Regions = require(Shared.Config.Regions)
local Items = require(Shared.Config.Items)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local StableIds = require(Shared.Util.StableIds)
local RunEquip = require(script.Parent.Parent.Parent.Util.RunEquip)

local RunEquipService = {}
RunEquipService.OptionalDependencies = { "DownedService" }

local InventoryService: any
local CombatService: any
local SpellService: any
local ExtractionService: any
local RaidService: any
local DownedService: any

local lastCombat: { [Player]: number } = {}

local function regionTier(): number
	local mapId = PlaceInfo.mapId()
	local region = mapId and Regions.ById[StableIds.region(mapId) or ""]
	return if region then region.tier else 1
end

local function mark(player: Player?)
	if player then
		lastCombat[player] = os.clock()
	end
end

-- Why `player` can't equip `item` right now (nil = allowed).
function RunEquipService:Refusal(player: Player, item: any): string?
	local template = Items[item.id]
	return RunEquip.refusal({
		now = os.clock(),
		lastCombat = lastCombat[player],
		downed = DownedService ~= nil and DownedService:IsDowned(player),
		extracting = ExtractionService:IsChanneling(player),
		ending = not RaidService:IsInRun(player),
		police = RaidService:IsPolice(player),
		itemTier = if template then template.tier or 1 else 1,
		regionTier = regionTier(),
	})
end

function RunEquipService:Init(registry)
	InventoryService = registry.InventoryService
	CombatService = registry.CombatService
	SpellService = registry.SpellService
	ExtractionService = registry.ExtractionService
	RaidService = registry.RaidService
	DownedService = registry.DownedService
end

function RunEquipService:Start()
	CombatService:OnDamaged(function(humanoid: Humanoid, info: any)
		if (info.effective or 0) <= 0 then
			return
		end
		mark(Players:GetPlayerFromCharacter(humanoid.Parent))
		mark(info.source)
	end)
	SpellService:OnCastAccepted(function(player: Player)
		mark(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastCombat[player] = nil
	end)
	InventoryService:SetRunEquipGate(function(player: Player, item: any): string?
		return RunEquipService:Refusal(player, item)
	end)
end

return RunEquipService
