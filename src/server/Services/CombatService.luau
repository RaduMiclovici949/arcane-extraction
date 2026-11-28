--!strict
-- The ONLY place in the game that changes a Humanoid's health or applies
-- status effects. Spells, traps, AI mobs, fall damage: all go through here.
-- When you later add armor, damage logs, kill feed, or anti-cheat checks,
-- you change one file.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerConfig = require(ReplicatedStorage.Shared.Config.Player)

export type DamageInfo = {
	amount: number,
	source: Player?, -- nil for environment / AI
	slow: { multiplier: number, duration: number }?,
}

local CombatService = {}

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

function CombatService:ApplyDamage(humanoid: Humanoid, info: DamageInfo)
	if humanoid.Health <= 0 then
		return
	end

	-- No self-damage from your own spells
	local victimPlayer = Players:GetPlayerFromCharacter(humanoid.Parent)
	if info.source and victimPlayer == info.source then
		return
	end

	-- Armor / resistances hook in here later
	local finalDamage = math.max(0, info.amount)
	humanoid:TakeDamage(finalDamage)

	if info.slow and humanoid.Health > 0 then
		applySlow(humanoid, info.slow.multiplier, info.slow.duration)
	end
end

return CombatService
