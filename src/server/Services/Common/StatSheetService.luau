--!strict
-- 0.46 WP16 IP.3: RequestStatSheet() -> StatSheet(sheet). The server's own
-- combined numbers (GearService, CombatService plates, PlayerState mana,
-- InventoryService gear score) in one Shared/Util/StatSheet snapshot.
-- Read-only; owns no data.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Net)
local StatSheet = require(ReplicatedStorage.Shared.Util.StatSheet)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local StatSheetService = {}

local GearService: any
local CombatService: any
local InventoryService: any
local SheetRemote = Net.get("StatSheet")
local canAsk = RateLimit.new(0.5)

function StatSheetService:Build(player: Player): StatSheet.Sheet
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local plates, maxPlates = CombatService:GetPlates(player)
	return {
		health = if humanoid then math.floor(humanoid.Health) else 0,
		maxHealth = if humanoid then math.floor(humanoid.MaxHealth) else 0,
		mana = tonumber(player:GetAttribute("Mana")) or 0,
		maxMana = tonumber(player:GetAttribute("MaxMana")) or 0,
		plates = plates,
		maxPlates = maxPlates,
		gearScore = InventoryService:GetGearScore(player),
		wandMultiplier = GearService:WandMultiplier(player),
		rows = StatSheet.rows(GearService:GetAll(player)),
	}
end

function StatSheetService:Init(registry)
	GearService = registry.GearService
	CombatService = registry.CombatService
	InventoryService = registry.InventoryService
end

function StatSheetService:Start()
	Net.get("RequestStatSheet").OnServerEvent:Connect(function(player: Player)
		if canAsk(player) then
			SheetRemote:FireClient(player, StatSheetService:Build(player))
		end
	end)
end

return StatSheetService
