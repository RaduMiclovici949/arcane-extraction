--!strict
-- Owns gear effects (UPDATE_0.2 WP2): the stats a player's equipped traits
-- add up to (Config/Traits + the combine rules in Config/GearStats), and the
-- trait effects that need their own timers or events:
--   ambush (Shadowthorn), killMana (Bonewand), lastStand (Phoenix Charm,
--   once per run), plateRegen (Ward Stone), plateBreakHeal (Phoenix Raiment).
--
-- It stores no saved data: stats are recomputed from InventoryService's
-- equipped items whenever they change. Owners of each number ask here:
--   PlayerStateService (max mana), SpellService + spell handlers (mana cost,
--   cooldown, damage, range, chains, burn, frost, shields), CombatService
--   (damage taken by element), StatusService (walk speed, slow resist),
--   BroomService (speed), MerchantService (sell
--   price), Prompts (break-in / search hold times), LootService (WP3 luck).
-- Police use issued gear, so their own traits don't count during a police run.
-- 0.47 H02 Equal Focus Cup: SetNormalized(player, true) makes a duelist's
-- own gear, identity, Ascension and paid stats count for nothing (like a
-- police run), the wand multiplier 1 and max health the base 100, until
-- SetNormalized(player, false) (TournamentService, practice bouts only).
-- 0.3 WP2: identity modifiers (IdentityService: lineage + Path) combine with
-- gear here, clamped by Config/StatCaps; empty while the Identities flag is
-- off. With the flag on, identity also sets the character's MaxHealth.
--
-- Replicates Player attributes for the client: "BreakInTime", "SearchTime", "GatherTime"
-- (hold-time multipliers), "ContainerSense" (studs), "Monocle" (bool).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Traits = require(Shared.Config.Traits)
local GearStats = require(Shared.Config.GearStats)
local ItemRules = require(Shared.Util.ItemRules)
local Modifiers = require(Shared.Util.Modifiers)
local GearBonuses = require(Shared.Util.GearBonuses)
local GearRarity = require(Shared.Util.GearRarity)
local Enhancement = require(Shared.Util.Enhancement)
local SocketRules = require(Shared.Util.SocketRules)
local CurseRules = require(Shared.Util.CurseRules)
local Items = require(Shared.Config.Items)
local StatCaps = require(Shared.Config.StatCaps)
local Ascension = require(script.Parent.Parent.Parent.Util.Ascension)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlayerConfig = require(Shared.Config.Player)
local Prompts = require(script.Parent.Parent.Parent.Util.Prompts)

local GearService = {}
-- Place-specific services this one uses when they exist (nil elsewhere). Loader enforces it.
GearService.OptionalDependencies = { "StateService" }

local InventoryService: any
local RaidService: any
local CombatService: any
local PlayerStateService: any
local StateService: any -- Map only
local StatusService: any
local IdentityService: any
local DataService: any

local AMBUSH_SECONDS = 3

local stats: { [Player]: { [string]: any } } = {}
local changedCallbacks: { (Player) -> () } = {}
local schoolStats: { [Player]: { [string]: { [string]: any } }? } = {} -- 0.47 F school -> stats
local ambushUntil: { [Player]: number } = {}
local lastStandUsed: { [Player]: boolean } = {}
local lastPlateRegen: { [Player]: number } = {}
local normalized: { [Player]: boolean? } = {} -- 0.47 H02 Equal Focus bouts
-- 0.48 WP01 wand trial (ED-0.48-06): a loaner wand { tier, e } that the wand
-- multiplier uses instead of the equipped one, only against the trial dummy,
-- while the trial runs. Never an item: nothing to sell, trade or keep.
-- Cleared on leave / session end.
local loaners: { [Player]: { tier: number, e: number }? } = {}

local function defaultOf(rule: string): any
	return Modifiers.default(rule :: any)
end

-- Gear stats via the shared modifier engine (Util/Modifiers, 0.25 WP6).
-- Same result as 0.2's per-slot loop (parity-tested in tests/Stats.spec.luau);
-- now deterministic, and bad modifiers are reported instead of combined.
-- 0.47 F: `school` = a spell element; school-scoped crafted traits add their
-- spell stats only there (Modifiers.fromGear).
local function combine(player: Player?, equipped: any, school: string?): { [string]: any }
	local list = Modifiers.fromGear(equipped, Traits, ItemRules.traitOf, school)
	-- 0.3 completion: enhanced trinkets and set bonuses (no effect on 0.25 gear:
	-- un-enhanced items and incomplete sets add nothing)
	GearBonuses.scaleTrinket(list, equipped)
	for _, slot in { "Armor", "Wand", "Trinket" } do
		for _, modifier in GearRarity.modifiers(slot, equipped and equipped[slot]) do
			table.insert(list, modifier)
		end
	end
	for _, modifier in GearBonuses.setBonus(equipped) do
		table.insert(list, modifier)
	end
	-- 0.47 C02: socketed runestones (Config/Runestones) and the disclosed
	-- penalties of cursed equipment (Config/CursedEquipment); both capped below
	for _, slot in { "Armor", "Wand", "Trinket" } do
		for _, modifier in SocketRules.modifiers(slot, equipped and equipped[slot]) do
			table.insert(list, modifier)
		end
	end
	for _, modifier in CurseRules.equipmentModifiers(equipped, Items) do
		table.insert(list, modifier)
	end
	if player and IdentityService then
		for _, modifier in IdentityService:GetModifiers(player) do
			table.insert(list, modifier)
		end
	end
	-- 0.3: Ascension ranks (A18) and paid Vitality (A06); one shared +20 % cap
	local data = player and DataService and DataService:GetData(player)
	if data then
		local rank = data.Ascension and data.Ascension.Rank or 0
		if rank > 0 then
			local bonus = Ascension.bonuses(rank)
			table.insert(list, { source = "ascension", stat = "maxHealthPct", value = bonus.maxHealthPct })
			table.insert(list, { source = "ascension", stat = "maxManaPct", value = bonus.maxManaPct })
		end
		-- 0.46 A06: +5 HP / +5 MP upgrades (and the retired +5 % product)
		local owned = data.Entitlements and data.Entitlements.Owned or {}
		local health = (owned.MaxHealthPct5 or 0) + (owned.MaxHealth5 or 0)
		if health > 0 then
			table.insert(list, { source = "premium", stat = "maxHealthPct", value = 0.05 * health })
		end
		if (owned.MaxMana5 or 0) > 0 then
			table.insert(list, { source = "premium", stat = "maxManaPct", value = 0.05 * owned.MaxMana5 })
		end
	end
	local result, problems = Modifiers.combine(list, GearStats.Rules :: any, StatCaps.Caps)
	for _, problem in problems do
		warn(
			`[GearService] ignored modifier {problem.source} {problem.stat} for {if player then player.UserId else "?"}: {problem.problem}`
		)
	end
	return result
end

local function replicate(player: Player)
	player:SetAttribute("BreakInTime", GearService:Get(player, "breakInTime"))
	player:SetAttribute("SearchTime", GearService:Get(player, "searchTime"))
	player:SetAttribute("GatherTime", GearService:Get(player, "gatherTime")) -- 0.47 F OB-F-23
	local sense = GearService:Get(player, "containerSense")
	player:SetAttribute("ContainerSense", if sense > 0 then sense else nil)
	player:SetAttribute("Monocle", if GearService:Get(player, "monocle") then true else nil)
end

-- Identity max health (flag on): 100 x (1 + maxHealthPct), keeping the
-- current health fraction. Flag off leaves Roblox's default alone.
local function applyMaxHealth(player: Player)
	if normalized[player] then
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 and humanoid.MaxHealth ~= PlayerConfig.MaxHealth then
			humanoid.MaxHealth = PlayerConfig.MaxHealth
			humanoid.Health = math.min(humanoid.Health, PlayerConfig.MaxHealth)
		end
		return
	end
	local data = DataService and DataService:GetData(player)
	local persistent = data
		and (
			((data.Ascension and data.Ascension.Rank or 0) > 0)
			or next(data.Entitlements and data.Entitlements.Owned or {}) ~= nil
		)
	local equipped = InventoryService:GetEquipped(player)
	-- 0.47 C02: a socketed Ward runestone is persistent health too
	local socketed = false
	for _, slot in { "Armor", "Wand", "Trinket" } do
		socketed = socketed or SocketRules.profileOf(equipped and equipped[slot]) ~= nil
	end
	if
		not FeatureFlags.isEnabled("Identities")
		and not FeatureFlags.isEnabled("Enhancement")
		and not persistent
		and not socketed
	then
		return
	end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local maxHealth = PlayerConfig.MaxHealth * (1 + GearService:Get(player, "maxHealthPct"))
		+ GearBonuses.armorBuffer(equipped) -- A04: +1 HP per plate per enhancement level
	if math.abs(humanoid.MaxHealth - maxHealth) > 1e-6 then
		local fraction = humanoid.Health / math.max(1, humanoid.MaxHealth)
		humanoid.MaxHealth = maxHealth
		humanoid.Health = maxHealth * fraction
	end
end

local function recompute(player: Player)
	local isPolice = RaidService:IsPolice(player) or normalized[player] == true
	local equipped = InventoryService:GetEquipped(player)
	stats[player] = if equipped and not isPolice then combine(player, equipped) else {}
	-- 0.47 F: the stats of each school an equipped crafted trait is scoped to
	local bySchool: { [string]: { [string]: any } } = {}
	if equipped and not isPolice then
		for _, slot in { "Armor", "Wand", "Trinket" } do
			local item = equipped[slot]
			local traitId = item and ItemRules.traitOf(item)
			local trait = traitId and Traits[traitId]
			if trait and trait.school and not bySchool[trait.school] then
				bySchool[trait.school] = combine(player, equipped, trait.school)
			end
		end
	end
	schoolStats[player] = if next(bySchool) then bySchool else nil
	replicate(player)
	applyMaxHealth(player)
	for _, callback in changedCallbacks do
		task.spawn(callback, player)
	end
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------

-- Combined value of one stat (Config/GearStats) for this player's gear.
-- 0.47 F: `school` = the element of the spell being cast; a school-scoped
-- crafted trait's spell stats count only for its own school.
function GearService:Get(player: Player, stat: string, school: string?): any
	local rule = GearStats.Rules[stat]
	assert(rule, `Unknown gear stat {stat}`)
	local scoped = school and schoolStats[player]
	local mine = if scoped and scoped[school :: string] then scoped[school :: string] else stats[player]
	local value = mine and mine[stat]
	return if value ~= nil then value else defaultOf(rule)
end

-- 0.3 combat model (CombatModel flag): the equipped wand's tier multiplier
-- x its enhancement (Config/StatCaps.WandMultiplier, Util/Enhancement).
-- 1 with no wand or the flag off.
-- 0.48 WP01: `target` = the humanoid being hit; a wand-trial loaner counts
-- only against the trial dummy (model attribute WandTrialTarget), never
-- against anything else (duels, other targets, the stat sheet).
function GearService:WandMultiplier(player: Player, target: Humanoid?): number
	if not FeatureFlags.isEnabled("CombatModel") or normalized[player] then
		return 1
	end
	local loaner = loaners[player]
	local model = target and target.Parent
	if loaner and model and model:GetAttribute("WandTrialTarget") == true then
		return Enhancement.wandMultiplier(StatCaps.WandMultiplier[math.clamp(loaner.tier, 1, 4)], loaner.e)
	end
	local equipped = InventoryService:GetEquipped(player)
	local wand = equipped and equipped.Wand
	if not wand then
		return 1
	end
	local base = StatCaps.WandMultiplier[math.clamp(wand.tier or 1, 1, 4)]
	return Enhancement.wandMultiplier(base, wand.e or 0)
end

-- 0.47 H02: normalized practice gear for an Equal Focus bout (on) or the
-- player's own gear again (off). Recomputes at once (max mana / health).
function GearService:SetNormalized(player: Player, on: boolean)
	if (normalized[player] == true) == on then
		return
	end
	normalized[player] = if on then true else nil
	recompute(player)
end

function GearService:IsNormalized(player: Player): boolean
	return normalized[player] == true
end

-- 0.48 WP01 (ED-0.48-06): lend a wand ({ tier, e }) for the same-target
-- trial, or nil to end the loan. Only PracticeLessonService calls this.
function GearService:SetLoanerWand(player: Player, wand: { tier: number, e: number }?)
	loaners[player] = if wand then { tier = wand.tier, e = wand.e } else nil
end

-- The multiplier a wand { tier, e } gives (the same rule as the equipped
-- one; 1 while CombatModel is off). For the trial readout.
function GearService:WandMultiplierOf(wand: { tier: number, e: number }): number
	if not FeatureFlags.isEnabled("CombatModel") then
		return 1
	end
	return Enhancement.wandMultiplier(StatCaps.WandMultiplier[math.clamp(wand.tier, 1, 4)], wand.e)
end

-- Every combined stat of this player (read-only copy; missing = default).
-- 0.46 M5.E4 / QOL.15: what the stats WOULD be with `equipped` (same
-- pipeline and caps as the real ones), plus max health / mana and the wand
-- multiplier. Pure on the player's current identity / ascension / entitlements.
function GearService:PreviewWith(player: Player, equipped: any): { [string]: any }
	local combined: { [string]: any } = if RaidService:IsPolice(player) then {} else combine(player, equipped)
	local wand = equipped and equipped.Wand
	local wandMultiplier = 1
	if wand and FeatureFlags.isEnabled("CombatModel") then
		wandMultiplier =
			Enhancement.wandMultiplier(StatCaps.WandMultiplier[math.clamp(wand.tier or 1, 1, 4)], wand.e or 0)
	end
	return {
		stats = combined,
		maxHealth = math.floor(
			PlayerConfig.MaxHealth * (1 + (combined.maxHealthPct or 0)) + GearBonuses.armorBuffer(equipped) + 0.5
		),
		maxManaPct = combined.maxManaPct or 0,
		wandMultiplier = wandMultiplier,
	}
end

function GearService:GetAll(player: Player, school: string?): { [string]: any }
	local scoped = school and schoolStats[player]
	if scoped and scoped[school :: string] then
		return table.clone(scoped[school :: string])
	end
	return table.clone(stats[player] or {})
end

-- Fires when a player's gear stats change (equip, run start/end).
function GearService:OnChanged(callback: (Player) -> ())
	table.insert(changedCallbacks, callback)
end

-- Damage multiplier for a hit landing on this player (element resistances).
function GearService:DamageTakenMultiplier(player: Player, element: string?, isTick: boolean?): number
	if element == "Fire" and isTick then
		return self:Get(player, "burnTaken")
	elseif element == "Storm" then
		return self:Get(player, "stormTaken")
	end
	return 1
end

-- Shadowthorn: the bonus for this cast if the ambush window is open, then
-- closes it (first spell only). 1 when there's no bonus.
function GearService:ConsumeAmbush(player: Player): number
	local untilTime = ambushUntil[player]
	if not untilTime then
		return 1
	end
	ambushUntil[player] = nil
	if os.clock() > untilTime then
		return 1
	end
	return 1 + self:Get(player, "ambush")
end

-- Opens the ambush window (turned Red / left invisibility).
function GearService:ArmAmbush(player: Player)
	if self:Get(player, "ambush") > 0 then
		ambushUntil[player] = os.clock() + AMBUSH_SECONDS
	end
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

function GearService:Init(registry)
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
	CombatService = registry.CombatService
	PlayerStateService = registry.PlayerStateService
	StateService = registry.StateService
	StatusService = registry.StatusService
	IdentityService = registry.IdentityService
	DataService = registry.DataService

	-- Break-in / search prompts take less time with the right gear
	Prompts.setHoldMultiplier(function(player: Player, holdKind: string): number
		if holdKind == "BreakIn" then
			return GearService:Get(player, "breakInTime")
		elseif holdKind == "Search" then
			return GearService:Get(player, "searchTime")
		elseif holdKind == "Gather" then
			-- 0.47 F professions (OB-F-23): gather nodes read the gear stat gatherTime
			return GearService:Get(player, "gatherTime")
		end
		return 1
	end)
end

function GearService:Start()
	InventoryService:OnEquippedChanged(recompute)
	IdentityService:OnChanged(recompute)
	local function watchCharacter(player: Player)
		player.CharacterAdded:Connect(function()
			task.defer(applyMaxHealth, player)
		end)
	end
	Players.PlayerAdded:Connect(watchCharacter)
	for _, player in Players:GetPlayers() do
		watchCharacter(player)
	end
	RaidService:OnRunStarted(function(player)
		lastStandUsed[player] = nil
		recompute(player) -- police runs ignore own gear
	end)
	RaidService:OnRunEnded(function(player)
		recompute(player)
	end)
	if StateService then
		StateService:OnTurnedRed(function(player)
			GearService:ArmAmbush(player)
		end)
	end
	-- Leaving invisibility (Vanish) also opens the ambush window
	local wasInvisible: { [Humanoid]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	StatusService:OnChanged(function(humanoid: Humanoid)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		local invisible = StatusService:Has(humanoid, "Invisible")
		if player and wasInvisible[humanoid] and not invisible then
			GearService:ArmAmbush(player)
		end
		wasInvisible[humanoid] = invisible
	end)

	-- Bonewand: kills restore mana
	CombatService:OnKilled(function(_humanoid, killer: Player?)
		if killer then
			local mana = GearService:Get(killer, "killMana")
			if mana > 0 then
				PlayerStateService:GiveMana(killer, mana)
			end
		end
	end)

	-- Phoenix Charm: once per run, a lethal hit leaves you at 1 HP
	CombatService:AddDeathPreventer(function(humanoid: Humanoid): number?
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		if player and GearService:Get(player, "lastStand") and not lastStandUsed[player] then
			lastStandUsed[player] = true
			return 1
		end
		return nil
	end)

	-- Phoenix Raiment: heal when a plate breaks
	CombatService:OnPlateBroken(function(player: Player)
		local heal = GearService:Get(player, "plateBreakHeal")
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if heal > 0 and humanoid then
			CombatService:Heal(humanoid, heal)
		end
	end)

	-- Ward Stone: one plate back every N seconds out of combat
	task.spawn(function()
		while true do
			task.wait(1)
			local now = os.clock()
			for _, player in Players:GetPlayers() do
				local every = GearService:Get(player, "plateRegen")
				if every > 0 then
					local quietFor = now - CombatService:GetLastDamagedAt(player)
					if quietFor >= every and now - (lastPlateRegen[player] or 0) >= every then
						if CombatService:RestorePlates(player, 1) then
							lastPlateRegen[player] = now
						end
					end
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		stats[player] = nil
		schoolStats[player] = nil
		ambushUntil[player] = nil
		lastStandUsed[player] = nil
		lastPlateRegen[player] = nil
		normalized[player] = nil
		loaners[player] = nil
	end)
end

return GearService
