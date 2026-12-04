--!strict
-- Owns fall damage in maps (needed by the Feather Charm, UPDATE_0.2 §2.2).
-- Characters are simulated by their own client, so the server watches each
-- root's height and vertical speed: it remembers the highest point of a
-- fall and, when a fast fall stops, deals damage for the height beyond
-- Config/Player.FallDamage.safeHeight. Through CombatService like any
-- damage, so Ghosts (can't be hurt) take none.
-- No damage with the Feather Charm (GearService noFallDamage), the Feather
-- Fall status, or while flying a broom.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerConfig = require(ReplicatedStorage.Shared.Config.Player)

local FallDamageService = {}

local CombatService: any
local GearService: any
local StatusService: any
local BroomService: any

local TICK = 0.1
local FALLING_SPEED = -30 -- studs/s: faster than this counts as falling
local LANDED_SPEED = -6 -- slower than this again = landed

type Fall = { peak: number, falling: boolean }
local falls: { [Player]: Fall } = {}

local function check(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 or BroomService:IsFlying(player) then
		falls[player] = nil
		return
	end
	local y = root.Position.Y
	local vy = root.AssemblyLinearVelocity.Y
	local fall: Fall = falls[player] or { peak = y, falling = false }
	falls[player] = fall
	if vy < FALLING_SPEED then
		fall.falling = true
	elseif fall.falling and vy > LANDED_SPEED then
		fall.falling = false
		local height = fall.peak - y
		local rules = PlayerConfig.FallDamage
		local safe = GearService:Get(player, "noFallDamage") or StatusService:Has(humanoid, "FeatherFall")
		if height > rules.safeHeight and not safe then
			-- 0.47 E special loot: a broom item's landing trait right after a dismount
			local scale = BroomService:LandingScale(player)
			CombatService:ApplyDamage(
				humanoid,
				{ amount = (height - rules.safeHeight) * rules.perStud * scale, cause = "a fall" }
			)
		end
		fall.peak = y
	end
	if not fall.falling then
		fall.peak = y -- only a fall's own start counts
	end
end

function FallDamageService:Init(registry)
	CombatService = registry.CombatService
	GearService = registry.GearService
	StatusService = registry.StatusService
	BroomService = registry.BroomService
end

function FallDamageService:Start()
	task.spawn(function()
		while true do
			task.wait(TICK)
			for _, player in Players:GetPlayers() do
				check(player)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		falls[player] = nil
	end)
end

return FallDamageService
