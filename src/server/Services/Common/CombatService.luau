--!strict
-- The ONLY place in the game that changes a Humanoid's health or applies
-- status effects. Spells, traps, AI mobs, fall damage: all go through here.
-- When you later add armor, damage logs, kill feed, or anti-cheat checks,
-- you change one file.
--
-- Who may hurt whom:
--   * Player vs player: only where StateService exists (Maps), and only if
--     StateService:CanAttack(attacker, victim) says so (both Red).
--     Tavern / Neighborhood have no StateService, so no PvP there.
--   * Player vs non-player humanoid (dummies, later AI guards): allowed,
--     unless the attacker is a Ghost.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerConfig = require(ReplicatedStorage.Shared.Config.Player)

export type DamageInfo = {
	amount: number,
	source: Player?, -- nil for environment / AI
	slow: { multiplier: number, duration: number }?,
}

local CombatService = {}

local StateService -- Map only; nil elsewhere
local damagedCallbacks: { (Humanoid, DamageInfo) -> () } = {}

-- Active slows: humanoid -> token so a newer slow overrides an older one cleanly
local slowTokens: { [Humanoid]: number } = {}

local function applySlow(humanoid: Humanoid, multiplier: number, duration: number)
	local token = (slowTokens[humanoid] or 0) + 1
	slowTokens[humanoid] = token
	humanoid.WalkSpeed = PlayerConfig.BaseWalkSpeed * multiplier
	task.delay(duration, function()
		if slowTokens[humanoid] == token and humanoid.Parent then
			humanoid.WalkSpeed = PlayerConfig.BaseWalkSpeed
			slowTokens[humanoid] = nil
		end
	end)
end

function CombatService:Init(registry)
	StateService = registry.StateService
end

-- Can this attacker damage this humanoid right now?
function CombatService:CanDamage(source: Player?, humanoid: Humanoid): boolean
	local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
	if source and victim == source then
		return false -- no self-damage
	end
	if source and StateService and not StateService:CanAct(source) then
		return false -- ghosts can't attack anything
	end
	if victim then
		if not StateService then
			return false -- no PvP outside maps
		end
		if source then
			return StateService:CanAttack(source, victim)
		end
		return StateService:CanBeHurt(victim) -- environment / AI damage
	end
	return true
end

function CombatService:ApplyDamage(humanoid: Humanoid, info: DamageInfo)
	if humanoid.Health <= 0 then
		return
	end
	if not self:CanDamage(info.source, humanoid) then
		return
	end

	-- Armor / resistances hook in here later
	local finalDamage = math.max(0, info.amount)
	humanoid:TakeDamage(finalDamage)

	if info.slow and humanoid.Health > 0 then
		applySlow(humanoid, info.slow.multiplier, info.slow.duration)
	end

	for _, callback in damagedCallbacks do
		task.spawn(callback, humanoid, info)
	end
end

-- Fires after damage was actually applied (e.g. to interrupt extraction).
function CombatService:OnDamaged(callback: (Humanoid, DamageInfo) -> ())
	table.insert(damagedCallbacks, callback)
end

return CombatService
