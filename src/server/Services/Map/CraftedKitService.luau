--!strict
-- 0.47 F (lane F-items): the crafted restore kit (Config/Items/Crafted047F
-- Mending Tonics, Focus Draughts and Repair Pastes; rules in
-- server Util/CraftedKitRules). ConsumableService keeps the bag, the cast bar
-- and RequestUseConsumable; it hands these items here (:Handles):
--   :Blocked  why using it now would do nothing (dead, category cooldown,
--             nothing missing, in combat, not at the safe arrival point);
--             the item is kept
--   :Apply    after ConsumableService took the item: an instant restore, or
--             an over-time job (1 s ticks) that hostile damage ends when the
--             item says breakOnDamage. Owners do the restoring: health
--             through CombatService:Heal, mana through PlayerStateService:
--             GiveMana, plates through CombatService:MendPlates (all capped).
-- Owns the per-player category cooldowns (Heal / Mana / Plate, set only on a
-- committed use) and the running jobs; both live in memory and end with the
-- run. No save data, no crime, nothing for anyone but the user.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local CraftedKitRules = require(script.Parent.Parent.Parent.Util.CraftedKitRules)

type Job = { effect: string, perTick: number, left: number, nextAt: number, breakOnDamage: boolean, name: string }

local CraftedKitService = {}

local CombatService: any
local PlayerStateService: any
local RaidService: any
local ArrivalService: any

local Notify = Net.get("Notify")

local readyAt: { [Player]: { [string]: number } } = {} -- category -> os.clock() it is ready again
local jobs: { [Player]: { [string]: Job } } = {} -- category -> running over-time restore

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 then humanoid else nil
end

local function facts(player: Player, def: any): CraftedKitRules.Facts
	local humanoid = humanoidOf(player)
	local mana, maxMana = PlayerStateService:GetMana(player)
	local plateHp, plateMax = CombatService:GetPlates(player)
	return {
		alive = humanoid ~= nil,
		now = os.clock(),
		readyAt = (readyAt[player] or {})[def.effect] or 0,
		health = if humanoid then humanoid.Health else 0,
		maxHealth = if humanoid then humanoid.MaxHealth else 0,
		mana = mana,
		maxMana = maxMana,
		plateHp = plateHp,
		plateMax = plateMax,
		lastDamagedAt = CombatService:GetLastDamagedAt(player),
		safe = if def.safeOnly then ArrivalService:IsAtSafeArrival(player) == true else false,
	}
end

local function restore(player: Player, effect: string, amount: number): boolean
	if effect == "Heal" then
		local humanoid = humanoidOf(player)
		if not humanoid then
			return false
		end
		CombatService:Heal(humanoid, amount)
	elseif effect == "Mana" then
		PlayerStateService:GiveMana(player, amount)
	end
	return true
end

-- Is this consumable one of the crafted kit's?
function CraftedKitService:Handles(def: any): boolean
	return CraftedKitRules.handles(def)
end

-- Why using `def` now would do nothing (nil = it can be used). Player text.
function CraftedKitService:Blocked(player: Player, def: any): string?
	local key = CraftedKitRules.blocked(def, facts(player, def))
	return if key then Text.get(key) else nil
end

-- Applies `def` after ConsumableService took the item (it checked :Blocked in
-- the same frame). True when it took effect.
function CraftedKitService:Apply(player: Player, def: any, name: string): boolean
	if CraftedKitRules.blocked(def, facts(player, def)) then
		return false
	end
	local ok
	if def.effect == "Plate" then
		ok = CombatService:MendPlates(player, def.amount, def.plateHp or 0) > 0
	else
		local perTick, count = CraftedKitRules.ticks(def)
		if count <= 0 then
			ok = restore(player, def.effect, perTick)
		else
			local mine = jobs[player] or {}
			jobs[player] = mine
			mine[def.effect] = {
				effect = def.effect,
				perTick = perTick,
				left = count,
				nextAt = os.clock() + 1,
				breakOnDamage = def.breakOnDamage == true,
				name = name,
			}
			ok = true
		end
	end
	if ok then
		local list = readyAt[player] or {}
		readyAt[player] = list
		list[def.effect] = os.clock() + def.cooldown
	end
	return ok
end

-- Runs every over-time restore tick that is due at `now` (os.clock()); the
-- Start loop calls it every 0.1 s (tests call it with a chosen time).
function CraftedKitService:Step(now: number)
	for player, mine in jobs do
		if not humanoidOf(player) then
			jobs[player] = nil
			continue
		end
		for effect, job in mine do
			if now >= job.nextAt then
				restore(player, effect, job.perTick)
				job.left -= 1
				job.nextAt += 1
				if job.left <= 0 then
					mine[effect] = nil
				end
			end
		end
	end
end

-- The running over-time restores of this player (tests, Studio checks).
function CraftedKitService:JobsOf(player: Player): { [string]: Job }
	return table.clone(jobs[player] or {})
end

-- Seconds until this player's `category` may be used again (0 = ready).
function CraftedKitService:CooldownLeft(player: Player, category: string): number
	return math.max(0, ((readyAt[player] or {})[category] or 0) - os.clock())
end

function CraftedKitService:Init(registry)
	CombatService = registry.CombatService
	PlayerStateService = registry.PlayerStateService
	RaidService = registry.RaidService
	ArrivalService = registry.ArrivalService
end

function CraftedKitService:Start()
	local function forget(player: Player)
		jobs[player] = nil
		readyAt[player] = nil
	end
	RaidService:OnRunEnded(forget)
	Players.PlayerRemoving:Connect(forget)
	-- hostile damage ends a breakOnDamage restore (the item stays used)
	CombatService:OnDamaged(function(humanoid: Humanoid, _fact)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		local mine = player and jobs[player]
		if not player or not mine then
			return
		end
		for effect, job in mine do
			if job.breakOnDamage then
				mine[effect] = nil
				Notify:FireClient(player, Text.format("CraftedKit.Interrupted", { name = job.name }), "bad")
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.1)
			CraftedKitService:Step(os.clock())
		end
	end)
end

return CraftedKitService
