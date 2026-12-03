--!strict
-- Cosmetic effect slots (0.46 M12.9; Config/Cosmetics). Look only, no stats:
--   CastEffect    a small flash at the cast origin (SpellCast)
--   ImpactEffect  a small ring where the caster's spell hit (SpellEnded)
--   ExtractEffect a ring around a player channelling a Waygate (ExtractEndsAt)
-- The spell's own visuals (element colour, size, timing) are never changed;
-- these sit on top, small, short and semi-transparent, so combat stays
-- readable. Worn ids come from the "Cosmetic<Slot>" player attributes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Cosmetics = require(Shared.Config.Cosmetics)

local CosmeticFxController = {}

local FLASH_SECONDS = 0.35
local RING_SECONDS = 0.45

local function colorOf(player: Player?, slot: string): Color3?
	if not player then
		return nil
	end
	local id = player:GetAttribute(`Cosmetic{slot}`)
	local def = typeof(id) == "string" and Cosmetics[id] or nil
	return def and def.color or nil
end

local function fade(part: BasePart, seconds: number, grow: Vector3)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Transparency = 0.45
	part.Parent = workspace
	TweenService:Create(part, TweenInfo.new(seconds), { Transparency = 1, Size = part.Size + grow }):Play()
	task.delay(seconds + 0.05, function()
		part:Destroy()
	end)
end

local function flash(at: Vector3, color: Color3)
	local part = Instance.new("Part")
	part.Name = "CosmeticCastFlash"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(0.8, 0.8, 0.8)
	part.Color = color
	part.CFrame = CFrame.new(at)
	fade(part, FLASH_SECONDS, Vector3.new(0.8, 0.8, 0.8))
end

local function ring(at: Vector3, color: Color3, size: number, seconds: number): BasePart
	local part = Instance.new("Part")
	part.Name = "CosmeticRing"
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(0.1, size, size)
	part.Color = color
	part.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90))
	fade(part, seconds, Vector3.new(0, size * 0.5, size * 0.5))
	return part
end

-- Origin per cast sequence, so the impact ring knows whose spell hit.
local casters: { [number]: Player } = {}

local function watchExtract(player: Player)
	player:GetAttributeChangedSignal("ExtractEndsAt"):Connect(function()
		local endsAt = player:GetAttribute("ExtractEndsAt")
		local color = colorOf(player, "ExtractEffect")
		if typeof(endsAt) ~= "number" or not color then
			return
		end
		task.spawn(function()
			-- a ring every 0.8 s while the channel lasts
			while player.Parent and player:GetAttribute("ExtractEndsAt") == endsAt do
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root then
					ring(root.Position - Vector3.new(0, 2.8, 0), color, 5, 0.8)
				end
				task.wait(0.8)
			end
		end)
	end)
end

function CosmeticFxController:Init(_registry) end

function CosmeticFxController:Start()
	Net.get("SpellCast").OnClientEvent:Connect(function(caster: any, _spellId: any, origin: any, _dir: any, seq: any)
		if typeof(caster) ~= "Instance" or not caster:IsA("Player") or typeof(origin) ~= "Vector3" then
			return
		end
		if typeof(seq) == "number" then
			casters[seq] = caster
			task.delay(10, function()
				if casters[seq] == caster then
					casters[seq] = nil
				end
			end)
		end
		local color = colorOf(caster, "CastEffect")
		if color then
			flash(origin, color)
		end
	end)
	Net.get("SpellEnded").OnClientEvent:Connect(function(caster: any, seq: any, endPoint: any, hit: any)
		local who = if typeof(caster) == "Instance" and caster:IsA("Player") then caster else casters[seq]
		local color = colorOf(who, "ImpactEffect")
		if color and hit == true and typeof(endPoint) == "Vector3" then
			ring(endPoint, color, 2.5, RING_SECONDS)
		end
	end)
	for _, player in Players:GetPlayers() do
		watchExtract(player)
	end
	Players.PlayerAdded:Connect(watchExtract)
end

return CosmeticFxController
