--!strict
-- 0.46 WP16 M5.15: a weak wand strike when you are out of mana
-- (Config/CombatFeel.Melee). RequestWandStrike(aim: Vector3): the server
-- finds the closest damageable target in front of you within range and
-- deals the weak hit through CombatService (all PvP / crime rules apply).
-- Validation: types -> NaN -> rate limit -> alive/state -> rules.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local CombatFeel = require(ReplicatedStorage.Shared.Config.CombatFeel)
local Projectile = require(ReplicatedStorage.Shared.Util.Projectile)
local CombatRules = require(script.Parent.Parent.Parent.Util.CombatRules)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)
local MovementGuard = require(script.Parent.Parent.Parent.Util.MovementGuard)
local Context = require(script.Parent.Parent.Parent.Spells.Context)

local WandStrikeService = {}
WandStrikeService.OptionalDependencies = { "StateService", "BroomService" }

local CombatService: any
local StatusService: any
local InventoryService: any
local StateService: any
local BroomService: any

local canStrike = RateLimit.new(CombatFeel.Melee.Cooldown)

local function onStrike(player: Player, aim: unknown)
	if typeof(aim) ~= "Vector3" or not Projectile.isFiniteVector(aim :: Vector3) then
		return
	end
	if not canStrike(player) then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not humanoid or not root or humanoid.Health <= 0 then
		return
	end
	if StateService and not StateService:CanFight(player) then
		return
	end
	if
		not MovementGuard.isConsistent(player)
		or not StatusService:CanCast(humanoid)
		or (BroomService and BroomService:IsFlying(player))
	then
		return
	end
	local equipped = InventoryService:GetEquipped(player)
	local damage = CombatRules.meleeDamage(
		tonumber(player:GetAttribute("Mana")) or math.huge,
		equipped ~= nil and type(equipped.Wand) == "table"
	)
	if not damage then
		return -- only when out of mana
	end
	local forward = Vector3.new((aim :: Vector3).X - root.Position.X, 0, (aim :: Vector3).Z - root.Position.Z)
	forward = if forward.Magnitude > 0.1 then forward.Unit else root.CFrame.LookVector
	local best: Humanoid? = nil
	local bestDistance = math.huge
	for _, target in Context.inRadius(root.Position, CombatFeel.Melee.Range) do
		local targetRoot = Context.rootOf(target)
		if target ~= humanoid and targetRoot and target.Health > 0 then
			local offset = targetRoot.Position - root.Position
			local flat = Vector3.new(offset.X, 0, offset.Z)
			local inFront = flat.Magnitude < 1 or flat.Unit:Dot(forward) > 0.3
			if inFront and offset.Magnitude < bestDistance and CombatService:CanDamage(player, target) then
				best = target
				bestDistance = offset.Magnitude
			end
		end
	end
	StatusService:BreakOn(humanoid, "Cast")
	if best then
		CombatService:ApplyDamage(best, { amount = damage, source = player, spellId = "WandStrike" })
	end
end

function WandStrikeService:Init(registry)
	CombatService = registry.CombatService
	StatusService = registry.StatusService
	InventoryService = registry.InventoryService
	StateService = registry.StateService
	BroomService = registry.BroomService
end

function WandStrikeService:Start()
	Net.get("RequestWandStrike").OnServerEvent:Connect(onStrike)
end

return WandStrikeService
