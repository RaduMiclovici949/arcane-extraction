--!strict
-- Handles cast requests. The client only says "I want to cast slot N toward
-- this point". The server decides everything else: which spell that is,
-- where it starts, whether it's allowed, what it hits, and how much damage.
--
-- Validation order (cheapest first):
--   1. types & finite numbers   2. rate limit   3. alive + character
--   4. slot -> spell lookup     5. cooldown     6. mana
-- Then: commit cost, broadcast visuals, simulate projectile server-side.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Spells = require(Shared.Config.Spells)
local Projectile = require(Shared.Util.Projectile)
local CollisionGroups = require(Shared.Util.CollisionGroups)

local SpellService = {}

local PlayerStateService
local CombatService
local StateService -- Map only
local BroomService

local RequestCast = Net.get("RequestCast")
local SpellCast = Net.get("SpellCast")
local SpellEnded = Net.get("SpellEnded")
local CastRejected = Net.get("CastRejected")

type LiveProjectile = {
	caster: Player,
	spell: Spells.SpellDef,
	origin: Vector3,
	direction: Vector3,
	position: Vector3,
	traveled: number,
	seq: number,
	params: RaycastParams,
}

local live: { LiveProjectile } = {}

function SpellService:Init(registry)
	PlayerStateService = registry.PlayerStateService
	CombatService = registry.CombatService
	StateService = registry.StateService
	BroomService = registry.BroomService
	CollisionGroups.ensure()
end

local function reject(player: Player, seq: number, reason: string)
	CastRejected:FireClient(player, seq, reason)
end

local function getCastOrigin(character: Model): Vector3?
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	-- Spawn slightly in front of the chest. Server-chosen, never client-sent.
	return root.Position + Vector3.new(0, 1.5, 0) + root.CFrame.LookVector * 2
end

local function onRequestCast(player: Player, slot: unknown, aimPoint: unknown, seq: unknown)
	-- 1. Types. Everything from the client is untrusted input.
	if typeof(slot) ~= "number" or typeof(aimPoint) ~= "Vector3" or typeof(seq) ~= "number" then
		return
	end
	local slotN = slot :: number
	local aim = aimPoint :: Vector3
	local seqN = seq :: number
	if slotN ~= slotN or slotN % 1 ~= 0 or not Projectile.isFiniteVector(aim) then
		return
	end

	-- 2. Rate limit
	if not PlayerStateService:CheckRateLimit(player) then
		return reject(player, seqN, "RateLimited")
	end

	-- 3. Alive
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return reject(player, seqN, "Dead")
	end

	-- 3b. State: ghosts can't fight (DESIGN §3)
	if StateService and not StateService:CanFight(player) then
		return reject(player, seqN, "Ghost")
	end
	if BroomService and BroomService:IsFlying(player) then
		return reject(player, seqN, "Flying") -- no casting from a broom [DEFAULT]
	end

	-- 4. Slot lookup (client can't choose an arbitrary spell id)
	local spellId = PlayerStateService:GetSpellInSlot(player, slotN)
	local spell = spellId and Spells[spellId]
	if not spell then
		return reject(player, seqN, "EmptySlot")
	end

	-- 5/6. Cooldown & mana
	if PlayerStateService:IsOnCooldown(player, spell.id) then
		return reject(player, seqN, "Cooldown")
	end
	if not PlayerStateService:HasMana(player, spell.manaCost) then
		return reject(player, seqN, "NoMana")
	end

	local origin = getCastOrigin(character)
	if not origin then
		return reject(player, seqN, "NoCharacter")
	end

	local toAim = aim - origin
	if toAim.Magnitude < 0.01 then
		return reject(player, seqN, "BadAim")
	end
	local direction = toAim.Unit

	PlayerStateService:CommitCast(player, spell.id, spell.manaCost, spell.cooldown)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.CollisionGroup = CollisionGroups.Projectile -- passes through ghosts

	table.insert(live, {
		caster = player,
		spell = spell,
		origin = origin,
		direction = direction,
		position = origin,
		traveled = 0,
		seq = seqN,
		params = params,
	})

	SpellCast:FireAllClients(player, spell.id, origin, direction, seqN)
end

local function findHumanoid(part: BasePart): Humanoid?
	local model = part:FindFirstAncestorOfClass("Model")
	return model and model:FindFirstChildOfClass("Humanoid")
end

local function step(dt: number)
	for i = #live, 1, -1 do
		local p = live[i]
		local stepDist = math.min(p.spell.speed * dt, p.spell.range - p.traveled)
		local result = workspace:Spherecast(p.position, p.spell.radius, p.direction * stepDist, p.params)

		if result then
			local humanoid = findHumanoid(result.Instance)
			if humanoid then
				CombatService:ApplyDamage(humanoid, {
					amount = p.spell.damage,
					source = p.caster,
					slow = p.spell.slow,
				})
			end
			SpellEnded:FireAllClients(p.caster, p.seq, result.Position, humanoid ~= nil)
			table.remove(live, i)
		else
			p.position += p.direction * stepDist
			p.traveled += stepDist
			if p.traveled >= p.spell.range then
				SpellEnded:FireAllClients(p.caster, p.seq, p.position, false)
				table.remove(live, i)
			end
		end
	end
end

function SpellService:Start()
	RequestCast.OnServerEvent:Connect(onRequestCast)
	RunService.Heartbeat:Connect(step)

	Players.PlayerRemoving:Connect(function(player)
		for i = #live, 1, -1 do
			if live[i].caster == player then
				table.remove(live, i)
			end
		end
	end)
end

return SpellService
