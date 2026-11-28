--!strict
-- Client side of casting. Two jobs:
--   1. Send cast REQUESTS (with a local cooldown/mana pre-check so the UI
--      feels instant; the server still has the final say).
--   2. Draw spell VISUALS for everyone, driven by server FACTS.
--
-- Your own casts are predicted: the projectile appears the moment you press
-- the key, then gets corrected or removed when the server responds.
-- Nothing in this file can deal damage, by design.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Spells = require(Shared.Config.Spells)
local Loadout = require(Shared.Util.Loadout)
local Projectile = require(Shared.Util.Projectile)

local LocalPlayer = Players.LocalPlayer

local RequestCast = Net.get("RequestCast")
local SpellCast = Net.get("SpellCast")
local SpellEnded = Net.get("SpellEnded")
local CastRejected = Net.get("CastRejected")

type Visual = {
	part: BasePart,
	origin: Vector3,
	direction: Vector3,
	speed: number,
	range: number,
	startTime: number,
}

local SpellController = {}

local visuals: { [string]: Visual } = {} -- key = "userId:seq"
local localCooldowns: { [string]: number } = {}
local nextSeq = 0

local function key(player: Player, seq: number): string
	return `{player.UserId}:{seq}`
end

local function makeOrb(color: Color3, radius: number): BasePart
	local orb = Instance.new("Part")
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.one * radius * 2
	orb.Color = color
	orb.Material = Enum.Material.Neon
	orb.Anchored = true
	orb.CanCollide = false
	orb.CanQuery = false
	orb.CanTouch = false
	orb.CastShadow = false
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 10
	light.Parent = orb
	orb.Parent = workspace
	return orb
end

local function spawnVisual(k: string, spell: Spells.SpellDef, origin: Vector3, direction: Vector3)
	local existing = visuals[k]
	if existing then
		existing.part:Destroy()
	end
	visuals[k] = {
		part = makeOrb(spell.color, spell.radius),
		origin = origin,
		direction = direction,
		speed = spell.speed,
		range = spell.range,
		startTime = os.clock(),
	}
end

local function endVisual(k: string, endPoint: Vector3?)
	local v = visuals[k]
	if not v then
		return
	end
	visuals[k] = nil
	if endPoint then
		v.part.Position = endPoint
	end
	-- Impact flash hook: swap this for a proper VFX module later
	v.part.Transparency = 0.5
	task.delay(0.08, function()
		v.part:Destroy()
	end)
end

local function getPredictedOrigin(): Vector3?
	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	return root.Position + Vector3.new(0, 1.5, 0) + root.CFrame.LookVector * 2
end

-- Public API: called by InputController. Returns true if a request was sent.
function SpellController:TryCast(slot: number, aimPoint: Vector3): boolean
	if LocalPlayer:GetAttribute("RunState") == "Ghost" or LocalPlayer:GetAttribute("Flying") == true then
		return false -- ghosts and broom riders can't cast (server enforces this too)
	end
	local spellId = Loadout.decode(LocalPlayer:GetAttribute("Loadout") :: string?)[slot]
	local spell = if spellId and spellId ~= "" then Spells[spellId] else nil
	if not spell then
		return false
	end

	local now = os.clock()
	if (localCooldowns[spell.id] or 0) > now then
		return false
	end
	if (LocalPlayer:GetAttribute("Mana") :: number? or 0) < spell.manaCost then
		return false
	end

	local origin = getPredictedOrigin()
	if not origin or (aimPoint - origin).Magnitude < 0.01 then
		return false
	end

	nextSeq += 1
	localCooldowns[spell.id] = now + spell.cooldown
	spawnVisual(key(LocalPlayer, nextSeq), spell, origin, (aimPoint - origin).Unit)
	RequestCast:FireServer(slot, aimPoint, nextSeq)
	return true
end

function SpellController:GetCooldownRemaining(spellId: string): number
	return math.max(0, (localCooldowns[spellId] or 0) - os.clock())
end

function SpellController:Start()
	SpellCast.OnClientEvent:Connect(function(caster: Player, spellId: string, origin: Vector3, direction: Vector3, seq: number)
		local spell = Spells[spellId]
		if not spell then
			return
		end
		local k = key(caster, seq)
		-- Our own casts are already predicted; respawning would make the orb
		-- jump backwards by our ping. Keep the prediction.
		if caster == LocalPlayer and visuals[k] then
			return
		end
		spawnVisual(k, spell, origin, direction)
	end)

	SpellEnded.OnClientEvent:Connect(function(caster: Player, seq: number, endPoint: Vector3)
		endVisual(key(caster, seq), endPoint)
	end)

	CastRejected.OnClientEvent:Connect(function(seq: number, _reason: string)
		-- Server said no: remove the predicted orb and clear the fake cooldown.
		endVisual(key(LocalPlayer, seq), nil)
		table.clear(localCooldowns)
	end)

	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		for k, v in visuals do
			local elapsed = now - v.startTime
			if v.speed * elapsed > v.range + 5 then
				-- Safety net if an end message is lost
				endVisual(k, nil)
			else
				v.part.Position = Projectile.positionAt(v.origin, v.direction, v.speed, elapsed)
			end
		end
	end)
end

return SpellController
