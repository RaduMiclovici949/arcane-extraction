--!strict
-- Noise in expeditions (0.3 M10.15, wired in 0.46). Rules: Util/Noise.
-- Sources: forced and breached doors (BreakInService), accepted spell casts
-- (SpellService), and the footsteps of wanted (Red) wizards. Each noise
-- sends the guards who hear it to investigate the spot (AIService:Hear).
-- The wizard's noiseReduction stat (GearService: gear, sets, lineage, path)
-- shrinks every radius. Police make no noise for guards (they are allies).
-- Player attribute "NoiseRadius" (last radius, studs) is for the HUD/tests.
-- 0.46 WS.29: townsfolk and scheduled NPCs near the noise look too
-- (TownsfolkService:Hear / NpcService:Hear, investigate priority).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Spells = require(ReplicatedStorage.Shared.Config.Spells)
local Noise = require(script.Parent.Parent.Parent.Util.Noise)

local NoiseService = {}

local AIService: any
local BreakInService: any
local SpellService: any
local GearService: any
local RaidService: any
local StateService: any
local CurseService: any
local TownsfolkService: any
local NpcService: any

NoiseService.OptionalDependencies = { "CurseService", "TownsfolkService", "NpcService" }

local FOOTSTEP_INTERVAL = 0.5

-- Emits a noise of `kind` made by `player` at `position`. Returns how many
-- guards turned to investigate.
function NoiseService:Emit(player: Player, position: Vector3, kind: string): number
	if not RaidService:IsInRun(player) or RaidService:IsPolice(player) then
		return 0
	end
	local weather = workspace:GetAttribute("Weather")
	local radius = Noise.radius(
		kind,
		GearService:Get(player, "noiseReduction"),
		if typeof(weather) == "string" then weather else nil
	)
	if CurseService then
		radius *= CurseService:NoiseFactor(player) -- GC.D.13 Cursed Doll
	end
	player:SetAttribute("NoiseRadius", math.floor(radius * 10 + 0.5) / 10)
	if TownsfolkService then
		TownsfolkService:Hear(position, radius)
	end
	if NpcService then
		NpcService:Hear(position, radius)
	end
	return AIService:Hear(position, radius, player.Character)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

function NoiseService:Init(registry)
	AIService = registry.AIService
	BreakInService = registry.BreakInService
	SpellService = registry.SpellService
	GearService = registry.GearService
	RaidService = registry.RaidService
	StateService = registry.StateService
	CurseService = registry.CurseService
	TownsfolkService = registry.TownsfolkService
	NpcService = registry.NpcService
end

function NoiseService:Start()
	BreakInService:OnOpened(function(player: Player, building: Model, how: string)
		local kind = Noise.entryKind(how)
		local door = building:FindFirstChild("Door")
		if kind and door and door:IsA("BasePart") then
			NoiseService:Emit(player, door.Position, kind)
		end
	end)
	SpellService:OnCastAccepted(function(player: Player, spellId: string)
		local spell: any = (Spells :: any)[spellId]
		local root = rootOf(player)
		if spell and root then
			NoiseService:Emit(player, root.Position, Noise.spellKind(spell))
		end
	end)
	task.spawn(function()
		while true do
			task.wait(FOOTSTEP_INTERVAL)
			for _, player in Players:GetPlayers() do
				local root = rootOf(player)
				-- 0.46 M5.5: crouching wizards make no footstep noise
				if root and StateService:IsRed(player) and player:GetAttribute("MoveMode") ~= "Crouch" then
					local velocity = root.AssemblyLinearVelocity
					local kind = Noise.movementKind(Vector3.new(velocity.X, 0, velocity.Z).Magnitude)
					if kind then
						NoiseService:Emit(player, root.Position, kind)
					end
				end
			end
		end
	end)
end

return NoiseService
