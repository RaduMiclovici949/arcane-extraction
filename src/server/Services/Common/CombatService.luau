--!strict
-- The ONLY place in the game that changes a Humanoid's health. Spells,
-- burns, AI mobs, traps: all go through here. When you later add armor
-- traits, damage logs, kill feed, or anti-cheat checks, you change one file.
-- Status effects (slow, burn, frailty...) belong to StatusService; this
-- service asks it for damage / healing modifiers and invulnerability.
--
-- Who may hurt whom:
--   * Player vs player: only where StateService exists (Maps), and only if
--     StateService:CanAttack(attacker, victim) says so (both Red).
--     Tavern / Neighborhood have no StateService, so no PvP there.
--   * Player vs non-player humanoid (dummies, AI guards, decoys): allowed,
--     unless the attacker is a Ghost.
--
-- Damage order: invulnerable? -> x DamageTakenMultiplier (Frailty) ->
-- shields (Arcane Ward...) -> armor plates -> death prevention hooks
-- (Phoenix Rebirth) -> health.
--
-- Armor plates (DESIGN §6): each plate absorbs Config/Player.PlateHealth
-- damage before health. Max plates come from the equipped armor's tier.
-- Plates refill on spawn and at run start; an armor change keeps that
-- piece's wear this run (0.46 M5.12). During a run they only come back
-- through RestorePlates (Mend Plate scrolls).
-- Replicated as Player attributes "PlateHP", "MaxPlateHP" and "ShieldHP".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerConfig = require(ReplicatedStorage.Shared.Config.Player)
local Build = require(script.Parent.Parent.Parent.Util.Build)
local CraftedKitRules = require(script.Parent.Parent.Parent.Util.CraftedKitRules)

export type DamageInfo = {
	amount: number,
	effective: number?,
	spellId: string?,
	source: Player?, -- nil for environment / AI
	element: string?, -- Config/Spells element (armor traits later)
	isTick: boolean?, -- damage over time (burn); doesn't knock off brooms etc.
	unpreventable: boolean?, -- skips death prevention (police arrest)
	ignoreShield: boolean?, -- skips the first active shield (Void Scepter)
	provoked: boolean?, -- 0.46: a hunted creature hitting back at the Ghost who attacked it
	interrupt: boolean?, -- 0.46 M5.8: breaks casts/channels even when it isn't a heavy hit
	finish: boolean?, -- 0.46 GC.B.25: the Finish prompt (only damage that lands on a downed player)
	cause: string?, -- 0.46 WP16: what dealt it, for the death recap ("Bandit", "a fall"); never trusted for rules
	delivery: string?, -- 0.47A: the spell kind that delivered it ("Projectile", "Beam"...), for wards
	direct: boolean?, -- 0.47A: a direct hit (projectile impact / beam), not an area or a tick
	healthLost: number?, -- 0.47A (OnDamaged facts only): health actually lost, after shields and plates
	trait: string?, -- 0.47 E closure: the boss piece trait that dealt it (never re-triggers boss traits)
	combo: string?, -- 0.48 WP04: the approved spell combo element that applied (Config/Spells `combo`); presentation fact only
}

-- 0.47A shield options (Spells/Shield): what happens when a hit breaks it
-- or it absorbs something; major shields never stack with each other.
export type ShieldOptions = {
	major: boolean?,
	onBreak: ((info: DamageInfo) -> ())?,
	onAbsorb: ((info: DamageInfo, used: number) -> ())?,
}

-- Returns the health to leave the humanoid at instead of dying, or nil.
export type DeathPreventer = (humanoid: Humanoid, info: DamageInfo) -> number?

local CombatService = {}
local encounterFilter: ((Player?, Humanoid) -> boolean)?
function CombatService:SetEncounterCheck(fn: (Player?, Humanoid) -> boolean)
	encounterFilter = fn
end
-- Place-specific services this one uses when they exist (nil elsewhere). Loader enforces it.
CombatService.OptionalDependencies = { "StateService", "CrimeConsentService" }

local StateService -- Map only; nil elsewhere
local CrimeConsentService: any -- Map only (0.46)
local StatusService
local InventoryService
local RaidService
local damagedCallbacks: { (Humanoid, DamageInfo) -> () } = {}
local evadedCallbacks: { (Humanoid, DamageInfo) -> () } = {} -- 0.48 WP04
local healingCallbacks: { (Humanoid, Player, number) -> () } = {}
local killedCallbacks: { (Humanoid, Player?) -> () } = {}
local plateBrokenCallbacks: { (Player) -> () } = {}
local lastDamagedAt: { [Player]: number } = {}
local GearService: any
local deathPreventers: { DeathPreventer } = {}

type Plates = { hp: number, max: number, key: string? }
local plates: { [Player]: Plates } = {}
local plateOverrides: { [Player]: number? } = {} -- forced plate count (e.g. police-issued armor)
-- 0.46 M5.12: plate damage taken this run per armor piece (uid), so swapping
-- armor out and back never repairs it; only a run start / respawn / Mend Plate does.
local plateWear: { [Player]: { [string]: number } } = {}

type Shield = { amount: number, expires: number, visual: BasePart?, options: ShieldOptions? }

-- 0.47A: multipliers on incoming damage before shields (projectile wards)
local incomingModifiers: { (Humanoid, DamageInfo) -> number } = {}
local shields: { [Humanoid]: { Shield } } = setmetatable({}, { __mode = "k" }) :: any

-- For kill credit. Weak keys: entries vanish with their humanoids.
local lastAttacker: { [Humanoid]: { player: Player, at: number } } = setmetatable({}, { __mode = "k" }) :: any

local function replicatePlates(player: Player, state: Plates)
	player:SetAttribute("PlateHP", state.hp)
	player:SetAttribute("MaxPlateHP", state.max)
end

local function armorKey(player: Player): string?
	if plateOverrides[player] then
		return "override"
	end
	local equipped = InventoryService:GetEquipped(player)
	local armor = equipped and equipped.Armor
	return if type(armor) == "table" and type(armor.uid) == "string" then armor.uid else nil
end

local function wearPlates(player: Player, state: Plates)
	if state.key then
		local wear = plateWear[player] or {}
		plateWear[player] = wear
		wear[state.key] = math.max(0, state.max - state.hp)
	end
end

-- Recomputes max plate HP from the equipped armor. `fresh` (run start,
-- respawn) fills plates up; an equipment change keeps that armor's wear.
local function refillPlates(player: Player, fresh: boolean?)
	if fresh then
		plateWear[player] = nil
	end
	local count = plateOverrides[player] or InventoryService:GetArmorPlates(player)
	local max = count * PlayerConfig.PlateHealth
	local key = armorKey(player)
	local worn = if key and plateWear[player] then plateWear[player][key] or 0 else 0
	local state = { hp = math.max(0, max - worn), max = max, key = key }
	plates[player] = state
	replicatePlates(player, state)
end

---------------------------------------------------------------------------
-- Shields
---------------------------------------------------------------------------

local function shieldTotal(humanoid: Humanoid): number
	local total = 0
	local now = os.clock()
	for _, shield in (shields[humanoid] or {}) :: { Shield } do
		if shield.expires > now then
			total += shield.amount
		end
	end
	return total
end

local function replicateShield(humanoid: Humanoid)
	local player = Players:GetPlayerFromCharacter(humanoid.Parent)
	local total = shieldTotal(humanoid)
	if player then
		player:SetAttribute("ShieldHP", if total > 0 then math.ceil(total) else nil)
	end
end

local function pruneShields(humanoid: Humanoid)
	local list = shields[humanoid]
	if not list then
		return
	end
	local now = os.clock()
	for i = #list, 1, -1 do
		local shield = list[i]
		if shield.amount <= 0 or shield.expires <= now then
			if shield.visual then
				shield.visual:Destroy()
			end
			table.remove(list, i)
		end
	end
	if #list == 0 then
		shields[humanoid] = nil
	end
	replicateShield(humanoid)
end

-- Shields absorb damage first, oldest first. Returns what's left over.
local function absorbWithShields(humanoid: Humanoid, amount: number, skipFirst: boolean?, info: DamageInfo?): number
	local list = shields[humanoid]
	if not list then
		return amount
	end
	local now = os.clock()
	local skip = skipFirst == true
	for _, shield in list do
		if amount <= 0 then
			break
		end
		if shield.expires > now and skip then
			skip = false -- Void Scepter: this one is ignored
		elseif shield.expires > now then
			local used = math.min(shield.amount, amount)
			shield.amount -= used
			amount -= used
			local options = shield.options
			if options and info and used > 0 then
				if options.onAbsorb then
					task.spawn(options.onAbsorb, info, used)
				end
				if options.onBreak and shield.amount <= 0 then
					task.spawn(options.onBreak, info)
				end
			end
		end
	end
	pruneShields(humanoid)
	return amount
end

-- Returns false when it can't be added (dead, or a second major shield).
function CombatService:AddShield(
	humanoid: Humanoid,
	amount: number,
	duration: number,
	color: Color3?,
	options: ShieldOptions?
): boolean
	if humanoid.Health <= 0 or amount <= 0 then
		return false
	end
	if options and options.major then
		local now = os.clock()
		for _, other in (shields[humanoid] or {}) :: { Shield } do
			if other.expires > now and other.amount > 0 and other.options and other.options.major then
				return false
			end
		end
	end
	local root = humanoid.Parent and humanoid.Parent:FindFirstChild("HumanoidRootPart") :: BasePart?
	local visual: BasePart? = nil
	if root then
		local bubble = Build.attached(
			humanoid.Parent :: Instance,
			root,
			"SpellShield",
			Vector3.one * 7,
			CFrame.new(),
			color or Color3.fromRGB(180, 160, 255),
			Enum.Material.ForceField
		)
		bubble.Shape = Enum.PartType.Ball
		bubble.CanQuery = false
		bubble.CanTouch = false
		bubble.CastShadow = false
		visual = bubble
	end
	local list = shields[humanoid] or {}
	shields[humanoid] = list
	local shield: Shield = { amount = amount, expires = os.clock() + duration, visual = visual, options = options }
	table.insert(list, shield)
	replicateShield(humanoid)
	task.delay(duration, function()
		pruneShields(humanoid)
	end)
	return true
end

-- 0.47A: `modifier` returns a multiplier for one incoming hit (1 = unchanged).
function CombatService:AddIncomingModifier(modifier: (Humanoid, DamageInfo) -> number)
	table.insert(incomingModifiers, modifier)
end

-- Removes every shield (Dispel).
function CombatService:ClearShields(humanoid: Humanoid)
	for _, shield in (shields[humanoid] or {}) :: { Shield } do
		shield.amount = 0
	end
	pruneShields(humanoid)
end

function CombatService:HasShield(humanoid: Humanoid): boolean
	return shieldTotal(humanoid) > 0
end

-- 0.48 WP01 Ward lesson (ED-0.48-07, FE11): a harmless practice pulse in the
-- Tavern lane. Only active shields take it, by their real absorb rules and
-- hooks; health and plates are never touched and nothing else reacts (no
-- OnDamaged fact). Returns how much the shields absorbed (0 = unshielded).
function CombatService:AbsorbPractice(humanoid: Humanoid, info: DamageInfo): number
	if humanoid.Health <= 0 or info.amount ~= info.amount or info.amount <= 0 then
		return 0
	end
	local remaining = absorbWithShields(humanoid, info.amount, false, info)
	return math.max(0, info.amount - remaining)
end

---------------------------------------------------------------------------
-- Damage and healing
---------------------------------------------------------------------------

-- Can this attacker damage this humanoid right now?
local duelCheck: ((Player, Player) -> boolean)? = nil

-- 0.3 completion: DuelService decides who may hit whom outside maps.
function CombatService:SetDuelCheck(check: (Player, Player) -> boolean)
	duelCheck = check
end

function CombatService:CanDamage(source: Player?, humanoid: Humanoid): boolean
	if encounterFilter and not encounterFilter(source, humanoid) then
		return false
	end
	if
		humanoid:GetAttribute("EncounterProtected")
		or (humanoid.Parent and humanoid.Parent:GetAttribute("EncounterProtected"))
	then
		return false
	end
	local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
	if source and victim == source then
		return false -- no self-damage
	end
	if source and StateService and not StateService:CanFight(source) then
		return false -- ghosts can't attack anything
	end
	if source and StateService and StateService:IsGhost(source) then
		-- 0.46 (CrimePolicy): a Ghost hurts legal prey freely; anything else
		-- only as a confirmed crime (ApplyDamage turns them Red first)
		local category = CombatService:CrimeOf(source, humanoid)
		if category == nil then
			return true
		end
		return category ~= "none" and CrimeConsentService ~= nil and CrimeConsentService:IsConfirmed(source, category)
	end
	if victim then
		if not StateService then
			-- no PvP outside maps, except a consenting duel (0.3 DuelService)
			return source ~= nil and duelCheck ~= nil and duelCheck(source, victim)
		end
		if source then
			return StateService:CanAttack(source, victim)
		end
		return StateService:CanBeHurt(victim) -- environment / AI damage
	end
	return true
end

-- Applies damage if allowed. Returns how much was actually taken by plates
-- and health together (0 if nothing happened), e.g. for Soul Leech.
-- 0.46: what crime a Ghost's hit on this humanoid would be: nil = legal
-- (wild creature), "attack" (a Red wizard), "npc" (guards, constables,
-- villagers), "none" = not attackable at all (Ghosts, squadmates, truce).
function CombatService:CrimeOf(source: Player, humanoid: Humanoid): string?
	local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
	if victim then
		if not StateService or not StateService:IsRed(victim) or not StateService:GhostMayAttack(source, victim) then
			return "none"
		end
		return "attack"
	end
	local model = humanoid.Parent
	if model and model:GetAttribute("LegalHunt") == true then
		return nil
	end
	return "npc"
end

-- 0.49 CH02 FA-0.49-02 F5: a Ghost's spell struck something it may hurt
-- only as a crime (a site's guard, a townsperson). The spell no longer lands
-- silently for nothing: the first-crime question is asked (CrimeConsent-
-- Service throttles it per kind). Nothing is damaged and nobody turns Red.
function CombatService:OfferCrime(source: Player, humanoid: Humanoid)
	if not (StateService and CrimeConsentService) or humanoid.Health <= 0 then
		return
	end
	if not StateService:IsGhost(source) or not StateService:CanFight(source) then
		return
	end
	local category = self:CrimeOf(source, humanoid)
	if category == nil or category == "none" or CrimeConsentService:IsConfirmed(source, category) then
		return
	end
	CrimeConsentService:Commit(
		source,
		category,
		if category == "attack" then "attacked a wizard" else "attacked a townsperson"
	)
end

function CombatService:ApplyDamage(humanoid: Humanoid, info: DamageInfo): number
	if humanoid.Health <= 0 or info.amount ~= info.amount then
		return 0
	end
	local source = info.source
	if source and StateService and CrimeConsentService and StateService:IsGhost(source) then
		local category = self:CrimeOf(source, humanoid)
		if category == "none" then
			return 0
		elseif
			category
			and not CrimeConsentService:Commit(
				source,
				category,
				if category == "attack" then "attacked a wizard" else "attacked a townsperson"
			)
		then
			return 0 -- unconfirmed: warned, nothing lands
		end
	end
	local victimPlayer = Players:GetPlayerFromCharacter(humanoid.Parent)
	if not source and info.provoked and victimPlayer and StateService and StateService:IsGhost(victimPlayer) then
		-- a hunted creature hits back at its Ghost hunter (legal PvE has risk)
		if humanoid:GetAttribute("EncounterProtected") then
			return 0
		end
	elseif not self:CanDamage(info.source, humanoid) then
		return 0
	end
	if StatusService:IsInvulnerable(humanoid) then
		-- 0.48 WP04: a hit that i-frames (dodge roll...) ignored, as a fact for
		-- presentation (FeedbackService); nothing about the outcome changes
		for _, callback in evadedCallbacks do
			task.spawn(callback, humanoid, info)
		end
		return 0
	end

	local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
	local remaining = math.max(0, info.amount) * StatusService:DamageTakenMultiplier(humanoid)
	for _, modifier in incomingModifiers do
		local factor = modifier(humanoid, info)
		if factor == factor and factor >= 0 then
			remaining *= factor
		end
	end
	if victim then
		remaining *= GearService:DamageTakenMultiplier(victim, info.element, info.isTick)
		lastDamagedAt[victim] = os.clock()
	end
	remaining = absorbWithShields(humanoid, remaining, info.ignoreShield, info)
	local healthBefore = humanoid.Health
	local dealt = 0

	-- Armor plates absorb next
	local plateState = victim and plates[victim]
	if victim and plateState and plateState.hp > 0 and remaining > 0 then
		local platesBefore = math.ceil(plateState.hp / PlayerConfig.PlateHealth)
		local absorbed = math.min(plateState.hp, remaining)
		plateState.hp -= absorbed
		remaining -= absorbed
		dealt += absorbed
		replicatePlates(victim, plateState)
		wearPlates(victim, plateState)
		for _ = 1, platesBefore - math.ceil(plateState.hp / PlayerConfig.PlateHealth) do
			for _, callback in plateBrokenCallbacks do
				task.spawn(callback, victim)
			end
		end
	end

	if info.source then
		lastAttacker[humanoid] = { player = info.source, at = os.clock() }
	end

	if remaining > 0 then
		if remaining >= humanoid.Health and not info.unpreventable then
			for _, preventer in deathPreventers do
				local keepHealth = preventer(humanoid, info)
				if keepHealth then
					dealt += math.max(0, humanoid.Health - keepHealth)
					humanoid.Health = math.min(humanoid.MaxHealth, keepHealth)
					remaining = 0
					break
				end
			end
		end
		if remaining > 0 then
			dealt += math.min(remaining, humanoid.Health)
			humanoid:TakeDamage(remaining)
		end
	end

	StatusService:BreakOn(humanoid, "Hit")
	local fact = table.clone(info)
	fact.effective = dealt
	fact.healthLost = math.max(0, healthBefore - humanoid.Health)
	for _, callback in damagedCallbacks do
		task.spawn(callback, humanoid, fact)
	end
	if humanoid.Health <= 0 then
		for _, callback in killedCallbacks do
			task.spawn(callback, humanoid, info.source)
		end
	end
	return dealt
end

-- Restores health, capped at MaxHealth (less while burning). Returns how
-- much was healed.
function CombatService:OnHealed(callback: (Humanoid, Player, number) -> ())
	table.insert(healingCallbacks, callback)
end

function CombatService:Heal(humanoid: Humanoid, amount: number, healer: Player?): number
	if humanoid.Health <= 0 or amount <= 0 then
		return 0
	end
	local before = humanoid.Health
	humanoid.Health = math.min(humanoid.MaxHealth, before + amount * StatusService:HealMultiplier(humanoid))
	local effective = humanoid.Health - before
	if healer and effective > 0 then
		for _, callback in healingCallbacks do
			task.spawn(callback, humanoid, healer, effective)
		end
	end
	return effective
end

-- Registers a hook that may stop a lethal hit (Phoenix Rebirth, later the
-- Phoenix Charm). The first hook that returns a health value wins.
function CombatService:AddDeathPreventer(preventer: DeathPreventer)
	table.insert(deathPreventers, preventer)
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
	wearPlates(player, state)
	return true
end

-- 0.47 F crafted Repair Paste: mends up to `count` missing plates by at
-- most `hpEach` HP each (a plate is Config/Player.PlateHealth), never above
-- the armor's max. Returns the HP mended (0 = no armor or nothing missing).
function CombatService:MendPlates(player: Player, count: number, hpEach: number): number
	local state = plates[player]
	if not state or state.max <= 0 or state.hp >= state.max then
		return 0
	end
	local mended = CraftedKitRules.mendAmount(state.hp, state.max, count, hpEach, PlayerConfig.PlateHealth)
	if mended <= 0 then
		return 0
	end
	state.hp += mended
	replicatePlates(player, state)
	wearPlates(player, state)
	return mended
end

-- Forces the number of armor plates regardless of equipped armor (e.g. the
-- police-issued loadout) and refills them. Pass nil to use the armor again.
function CombatService:SetPlateOverride(player: Player, count: number?)
	plateOverrides[player] = count
	refillPlates(player, true)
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
-- Fires when a hit through ApplyDamage kills a humanoid (killer = source).
function CombatService:OnKilled(callback: (Humanoid, Player?) -> ())
	table.insert(killedCallbacks, callback)
end

-- Fires once per armor plate that breaks on a player.
function CombatService:OnPlateBroken(callback: (Player) -> ())
	table.insert(plateBrokenCallbacks, callback)
end

-- os.clock() of the last damage this player took (0 = never): "out of combat".
function CombatService:GetLastDamagedAt(player: Player): number
	return lastDamagedAt[player] or 0
end

function CombatService:OnDamaged(callback: (Humanoid, DamageInfo) -> ())
	table.insert(damagedCallbacks, callback)
end

-- 0.48 WP04: fires when a hit was ignored because the target is
-- invulnerable (Dodge roll i-frames and the like). Presentation only.
function CombatService:OnEvaded(callback: (Humanoid, DamageInfo) -> ())
	table.insert(evadedCallbacks, callback)
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

local function removeRegen(character: Model)
	-- No natural regen (DESIGN §6): remove Roblox's default regen script,
	-- so health only comes back through heal scrolls and spells.
	local regen = character:FindFirstChild("Health")
	if regen and regen:IsA("Script") then
		regen:Destroy()
	end
end

function CombatService:Init(registry)
	StateService = registry.StateService
	CrimeConsentService = registry.CrimeConsentService
	StatusService = registry.StatusService
	GearService = registry.GearService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
end

function CombatService:Start()
	-- Studio only (bench hook, mock saves): a player with the `DebugNoDeath`
	-- attribute keeps 1 HP instead of dying, so a Red bench player survives
	-- hostile zones long enough to observe spell behaviour. Never in a live game.
	if game:GetService("RunService"):IsStudio() then
		CombatService:AddDeathPreventer(function(humanoid: Humanoid): number?
			local player = Players:GetPlayerFromCharacter(humanoid.Parent)
			return if player and player:GetAttribute("DebugNoDeath") == true then 1 else nil
		end)
	end
	InventoryService:OnEquippedChanged(function(player: Player)
		refillPlates(player) -- armor changed, loaded, or lost on death (keeps this run's wear)
	end)
	RaidService:OnRunStarted(function(player: Player)
		refillPlates(player, true) -- every run starts with full plates
	end)
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			refillPlates(player, true)
			character:WaitForChild("Health", 5)
			removeRegen(character)
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
		if player.Character then
			removeRegen(player.Character)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		plates[player] = nil
		plateOverrides[player] = nil
		plateWear[player] = nil
		lastDamagedAt[player] = nil
	end)
end

return CombatService
