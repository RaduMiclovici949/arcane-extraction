--!strict
-- Owns the Police role inside a map (DESIGN §5, Config/Roles):
--   * issued loadout (spells + plates) instead of the player's own gear,
--     via the override hooks on PlayerStateService / CombatService
--   * the police cap per server (arrivals over the cap go back, nothing lost)
--   * bounties: when a Red player dies and a police officer dealt the last
--     hit (within killCreditSeconds), the officer gets a share (< 1) of the
--     coins + unbound valuables the Red player carried, banked immediately.
--     The victim always loses more than the officer gains, so it can't be farmed.
-- Fighting rules live in StateService (police: fight Red only, can't loot).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Roles = require(Shared.Config.Roles)
local Items = require(Shared.Config.Items)
local Net = require(Shared.Net)

local PoliceService = {}

local RaidService
local StateService
local CombatService
local PlayerStateService
local DataService

local Notify = Net.get("Notify")
local Police = Roles.Police

local function policeCount(): number
	local count = 0
	for _, player in Players:GetPlayers() do
		if StateService:IsPolice(player) then
			count += 1
		end
	end
	return count
end

local function capacity(): number
	return math.max(Police.minSlots, math.floor(#Players:GetPlayers() * Police.maxShare))
end

local function equip(player: Player)
	PlayerStateService:SetLoadoutOverride(player, table.clone(Police.spells) :: any)
	CombatService:SetPlateOverride(player, Police.plates)
end

local function unequip(player: Player)
	PlayerStateService:SetLoadoutOverride(player, nil)
	CombatService:SetPlateOverride(player, nil)
end

-- What a Red player had that is worth real gold: carried coins + unbound
-- Valuables (exactly what a merchant would pay). Gear and bound items don't
-- count, so free starter gear can't be turned into bounty gold.
local function carriedValue(run: any): number
	local value = run.CarriedGold or 0
	for _, item in run.Carried do
		local template = Items[item.id]
		if template and template.kind == "Valuable" and not item.bound then
			value += template.goldValue
		end
	end
	return value
end

-- Called by DeathService right before a Red player's death is applied.
function PoliceService:OnRedPlayerKilled(victim: Player, victimHumanoid: Humanoid)
	local killer = CombatService:GetLastAttacker(victimHumanoid, Police.killCreditSeconds)
	if not killer or not StateService:IsPolice(killer) then
		return
	end
	local run = RaidService:GetRun(victim)
	local bounty = math.floor((if run then carriedValue(run) else 0) * Police.bountyShare)
	RaidService:AddArrest(killer)
	if bounty > 0 then
		DataService:AddGold(killer, bounty)
		Notify:FireClient(killer, `Arrest! You took down {victim.DisplayName}: +{bounty} gold bounty.`, "good")
	else
		Notify:FireClient(killer, `Arrest! {victim.DisplayName} carried nothing of value, so no bounty.`, "info")
	end
end

function PoliceService:Init(registry)
	RaidService = registry.RaidService
	StateService = registry.StateService
	CombatService = registry.CombatService
	PlayerStateService = registry.PlayerStateService
	DataService = registry.DataService
end

function PoliceService:Start()
	RaidService:OnRunStarted(function(player)
		if not RaidService:IsPolice(player) then
			return
		end
		-- StateService sets "Police" in its own OnRunStarted; count others only
		local others = policeCount() - (if StateService:IsPolice(player) then 1 else 0)
		if others >= capacity() then
			Notify:FireClient(player, "This map already has enough police. Try again soon.", "bad")
			-- Deferred so every OnRunStarted listener sees the start before the end.
			-- Nothing carried; MapSessionService sends them home.
			task.defer(function()
				RaidService:Extract(player)
			end)
			return
		end
		equip(player)
		Notify:FireClient(player, "You are POLICE: take down Red players for bounties. You can't loot, and you lose nothing if you fall.", "info")
	end)
	RaidService:OnRunEnded(function(player)
		unequip(player)
	end)

	-- Police respawn in the map with the issued loadout (Roblox respawns the
	-- character; the run continues because police are never Red).
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function()
			if RaidService:IsPolice(player) then
				task.defer(equip, player)
			end
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return PoliceService
