--!strict
-- 0.46 GC.D.13: disclosed penalties of carried cursed valuables (rules:
-- Shared/Util/CurseRules, data: Config/Items `curse`). Every second, for each
-- player in a run:
--   * a newly carried cursed item is announced with its penalty (pickup
--     disclosure; the reveal card and item info show the same text);
--   * Slow    -> CurseWeight status (StatusService owns speed);
--   * ManaRegen -> PlayerStateService:SetManaRegenFactor;
--   * Noise   -> NoiseService asks :NoiseFactor;
--   * Pulse   -> a noise of that radius every CurseRules.PulseSeconds;
--   * Lure    -> creatures within that radius come every CurseRules.LureSeconds.
-- Cleansing (D.15) or dropping / selling the item ends the penalty.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local CurseRules = require(Shared.Util.CurseRules)

local CurseService = {}

local InventoryService: any
local StatusService: any
local PlayerStateService: any
local RaidService: any
local AIService: any

local Notify = Net.get("Notify")

type Track = { known: { [string]: boolean }, active: CurseRules.Active, pulseAt: number, lureAt: number }
local tracks: { [Player]: Track } = {}

local NEUTRAL: CurseRules.Active = { noise = 1, speed = 1, regen = 1, pulse = 0, lure = 0, names = {} }

function CurseService:NoiseFactor(player: Player): number
	local track = tracks[player]
	return if track then track.active.noise else 1
end

function CurseService:Active(player: Player): CurseRules.Active
	local track = tracks[player]
	return if track then track.active else NEUTRAL
end

local function tick(player: Player, now: number)
	local track = tracks[player]
	if not track then
		track = { known = {}, active = NEUTRAL, pulseAt = 0, lureAt = 0 }
		tracks[player] = track
	end
	local carried = if RaidService:IsInRun(player) then InventoryService:GetCarried(player) else {}
	local seen: { [string]: boolean } = {}
	for _, item in carried do
		local text = CurseRules.text(item, Items)
		if text and item.uid then
			seen[item.uid] = true
			if not track.known[item.uid] then
				local template = Items[item.id]
				Notify:FireClient(
					player,
					Text.format("Curse.IsCursed", { displayName = template.displayName, text = text }),
					"bad"
				)
			end
		end
	end
	track.known = seen
	local active = CurseRules.active(carried, Items)
	track.active = active

	PlayerStateService:SetManaRegenFactor(player, active.regen)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid and humanoid.Health > 0 then
		if active.speed < 1 then
			StatusService:Apply(humanoid, "CurseWeight", { duration = 1.6, magnitude = active.speed })
		elseif StatusService:Has(humanoid, "CurseWeight") then
			StatusService:Remove(humanoid, "CurseWeight")
		end
	end
	if root and active.pulse > 0 then
		if track.pulseAt == 0 then
			track.pulseAt = now + CurseRules.PulseSeconds
		elseif now >= track.pulseAt then
			track.pulseAt = now + CurseRules.PulseSeconds
			AIService:Hear(root.Position, active.pulse, character)
		end
	else
		track.pulseAt = 0
	end
	if root and active.lure > 0 then
		if track.lureAt == 0 then
			track.lureAt = now + CurseRules.LureSeconds
		elseif now >= track.lureAt then
			track.lureAt = now + CurseRules.LureSeconds
			AIService:Hear(root.Position, active.lure, character, true)
		end
	else
		track.lureAt = 0
	end
end

function CurseService:Init(registry)
	InventoryService = registry.InventoryService
	StatusService = registry.StatusService
	PlayerStateService = registry.PlayerStateService
	RaidService = registry.RaidService
	AIService = registry.AIService
end

function CurseService:Start()
	Players.PlayerRemoving:Connect(function(player)
		tracks[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			local now = os.clock()
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(function()
					tick(player, now)
				end)
				if not ok then
					warn(`[CurseService] {err}`)
				end
			end
		end
	end)
end

return CurseService
