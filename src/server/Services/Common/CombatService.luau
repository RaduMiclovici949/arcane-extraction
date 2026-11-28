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
--
-- Armor plates (DESIGN §6): each plate absorbs Config/Player.PlateHealth
-- damage before health. Max plates come from the equipped armor's tier.
-- Plates refill on spawn, at run start and when armor changes; during a run
-- they only come back through RestorePlates (Mend Plate scrolls).
-- Replicated as Player attributes "PlateHP" and "MaxPlateHP".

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
local InventoryService
local RaidService
local damagedCallbacks: { (Humanoid, DamageInfo) -> () } = {}

type Plates = { hp: number, max: number }
local plates: { [Player]: Plates } = {}
local plateOverrides: { [Player]: number } = {} -- forced plate count (e.g. police-issued armor)
-- For kill credit. Weak keys: entries vanish with their humanoids.
local lastAttacker: { [Humanoid]: { player: Player, at: number } } = setmetatable({}, { __mode = "k" }) :: any

local function replicatePlates(player: Player, state: Plates)
	player:SetAttribute("PlateHP", state.hp)
	player:SetAttribute("MaxPlateHP", state.max)
end

-- Recomputes max plate HP from the equipped armor and fills plates up.
local function refillPlates(player: Player)
	local count = plateOverrides[player] or InventoryService:GetArmorPlates(player)
	local max = count * PlayerConfig.PlateHealth
	local state = { hp = max, max = max }
	plates[player] = state
	replicatePlates(player, state)
end

-- Active slows: humanoid -> token so a newer slow overrides an older one cleanly
local slowTokens: { [Humanoid]: number } = {}

-- Speed each slowed humanoid had before its first active slow (players and
-- guards have different normal speeds, so never assume BaseWalkSpeed).
local speedBeforeSlow: { [Humanoid]: number } = {}

local function applySlow(humanoid: Humanoid, multiplier: number, duration: number)
	local token = (slowTokens[humanoid] or 0) + 1
	slowTokens[humanoid] = token
	local normalSpeed = speedBeforeSlow[humanoid] or humanoid.WalkSpeed
	speedBeforeSlow[humanoid] = normalSpeed
	humanoid.WalkSpeed = normalSpeed * multiplier
	task.delay(duration, function()
		if slowTokens[humanoid] == token then
			slowTokens[humanoid] = nil
			speedBeforeSlow[humanoid] = nil
			if humanoid.Parent then
				humanoid.WalkSpeed = normalSpeed
			end
		end
	end)
end

function CombatService:Init(registry)
	StateService = registry.StateService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
end

function CombatService:Start()
	InventoryService:OnEquippedChanged(refillPlates) -- armor changed, loaded, or lost on death
	RaidService:OnRunStarted(refillPlates) -- every run starts with full plates
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			refillPlates(player)
			-- No natural regen (DESIGN §6): remove Roblox's default regen script,
			-- so health only comes back through heal scrolls.
			local regen = character:WaitForChild("Health", 5)
			if regen and regen:IsA("Script") then
				regen:Destroy()
			end
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
		local character = player.Character
		local regen = character and character:FindFirstChild("Health")
		if regen and regen:IsA("Script") then
			regen:Destroy()
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		plates[player] = nil
		plateOverrides[player] = nil
	end)
end

-- Can this attacker damage this humanoid right now?
function CombatService:CanDamage(source: Player?, humanoid: Humanoid): boolean
	local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
	if source and victim == source then
		return false -- no self-damage
	end
	if source and StateService and not StateService:CanFight(source) then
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

	local finalDamage = math.max(0, info.amount)

	-- Armor plates absorb damage first
	local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
	local plateState = victim and plates[victim]
	if victim and plateState and plateState.hp > 0 then
		local absorbed = math.min(plateState.hp, finalDamage)
		plateState.hp -= absorbed
		finalDamage -= absorbed
		replicatePlates(victim, plateState)
	end

	if info.source then
		lastAttacker[humanoid] = { player = info.source, at = os.clock() }
	end
	if finalDamage > 0 then
		humanoid:TakeDamage(finalDamage)
	end

	if info.slow and humanoid.Health > 0 then
		applySlow(humanoid, info.slow.multiplier, info.slow.duration)
	end

	for _, callback in damagedCallbacks do
		task.spawn(callback, humanoid, info)
	end
end

-- Restores health, capped at MaxHealth. Returns how much was healed.
function CombatService:Heal(humanoid: Humanoid, amount: number): number
	if humanoid.Health <= 0 or amount <= 0 then
		return 0
	end
	local before = humanoid.Health
	humanoid.Health = math.min(humanoid.MaxHealth, before + amount)
	return humanoid.Health - before
end

-- Restores `count` armor plates, capped at the armor's max. Returns false if
-- there's no armor or the plates are already full.
function CombatService:RestorePlates(player: Player, count: number): boolean
	local state = plates[player]
	if not state or state.max <= 0 or state.hp >= state.max then
		return false
	end
	state.hp = math.min(state.max, state.hp + count * PlayerConfig.PlateHealth)
	replicatePlates(player, state)
	return true
end

-- Forces the number of armor plates regardless of equipped armor (e.g. the
-- police-issued loadout) and refills them. Pass nil to use the armor again.
function CombatService:SetPlateOverride(player: Player, count: number?)
	plateOverrides[player] = count
	refillPlates(player)
end

-- The player who last damaged this humanoid within `withinSeconds` (kill credit).
function CombatService:GetLastAttacker(humanoid: Humanoid, withinSeconds: number): Player?
	local entry = lastAttacker[humanoid]
	if entry and os.clock() - entry.at <= withinSeconds and entry.player.Parent == Players then
		return entry.player
	end
	return nil
end

-- Current and max plate HP.
function CombatService:GetPlates(player: Player): (number, number)
	local state = plates[player]
	if not state then
		return 0, 0
	end
	return state.hp, state.max
end

-- Fires after damage was actually applied (e.g. to interrupt extraction).
function CombatService:OnDamaged(callback: (Humanoid, DamageInfo) -> ())
	table.insert(damagedCallbacks, callback)
end

return CombatService
