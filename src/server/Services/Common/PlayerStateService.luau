--!strict
-- Owns all per-player runtime state: mana, cooldowns, loadout.
-- Other services READ and REQUEST changes through this API; nobody else
-- stores mana or cooldowns. One owner per piece of data = no spaghetti.
--
-- Mana is replicated to the client via a Player attribute ("Mana"),
-- which is read-only from the client's point of view.
--
-- Loadout = the spells usable right now. InventoryService decides WHAT is
-- equipped; this service holds the active copy for fast cast checks and
-- replicates it as the "Loadout" attribute (see Shared/Util/Loadout) and the
-- number of usable slots as "SpellSlots".
--
-- Free casts (Overcharge): the next N casts cost no mana, then regen pauses.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerConfig = require(ReplicatedStorage.Shared.Config.Player)
local Loadout = require(ReplicatedStorage.Shared.Util.Loadout)

type State = {
	mana: number,
	cooldowns: { [string]: number }, -- spellId -> os.clock() when ready
	loadout: { string },
	castTimestamps: { number }, -- for rate limiting
	maxMana: number, -- Config/Player.MaxMana + gear (GearService maxMana)
	freeCasts: number, -- casts left that cost no mana (Overcharge)
	regenPause: number, -- seconds of no regen once the free casts run out
	regenPausedUntil: number, -- os.clock()
	regenFactor: number, -- 0.46 GC.D.13: x regen (Lich's Phylactery 0.8; CurseService)
}

local PlayerStateService = {}
local states: { [Player]: State } = {}
local overrides: { [Player]: { string }? } = {} -- forced loadouts (SetLoadoutOverride)

local InventoryService
local GearService: any

local function newState(): State
	return {
		mana = PlayerConfig.MaxMana,
		maxMana = PlayerConfig.MaxMana,
		cooldowns = {},
		loadout = Loadout.empty(),
		castTimestamps = {},
		freeCasts = 0,
		regenPause = 0,
		regenPausedUntil = 0,
		regenFactor = 1,
	}
end

function PlayerStateService:Init(registry)
	InventoryService = registry.InventoryService
	GearService = registry.GearService
end

function PlayerStateService:Start()
	local function setup(player: Player)
		if states[player] then
			return
		end
		local state = newState()
		states[player] = state
		player:SetAttribute("Mana", PlayerConfig.MaxMana)
		player:SetAttribute("MaxMana", PlayerConfig.MaxMana)
		player:SetAttribute("Loadout", Loadout.encode(state.loadout))
		player:SetAttribute("SpellSlots", PlayerConfig.BaseSpellSlots)
	end
	Players.PlayerAdded:Connect(setup)
	for _, player in Players:GetPlayers() do
		setup(player) -- players who joined before this service started
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		overrides[player] = nil
	end)

	-- Studio only: ServerStorage.DebugSetLoadout:Fire(player, { spellIds })
	-- forces a loadout (like police) with full mana and no cooldowns, so
	-- automated tests can cast any spell. Fire(player, nil) goes back to gear.
	if RunService:IsStudio() then
		local debug = Instance.new("BindableEvent")
		debug.Name = "DebugSetLoadout"
		debug.Event:Connect(function(player: any, spellIds: any)
			local state = states[player]
			if state then
				state.mana = state.maxMana
				table.clear(state.cooldowns)
				player:SetAttribute("Mana", state.maxMana)
			end
			self:SetLoadoutOverride(player, spellIds)
		end)
		debug.Parent = game:GetService("ServerStorage")
	end

	-- Gear with +max mana (Mana Pearl, Apprentice's Focus, Celestial Robe)
	if GearService then
		GearService:OnChanged(function(player)
			local state = states[player]
			if state then
				-- 0.3 identity maxManaPct (capped; 0 when the Identities flag is off)
				state.maxMana = PlayerConfig.MaxMana * (1 + GearService:Get(player, "maxManaPct"))
					+ GearService:Get(player, "maxMana")
				state.mana = math.min(state.mana, state.maxMana)
				player:SetAttribute("MaxMana", state.maxMana)
				player:SetAttribute("Mana", math.floor(state.mana))
			end
		end)
	end

	-- Equipment changed (or data just loaded): refresh the active loadout
	if InventoryService then
		InventoryService:OnEquippedChanged(function(player)
			self:SetLoadout(player, InventoryService:GetEquippedSpellIds(player))
		end)
	end

	-- Mana regen
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for player, state in states do
			if state.mana < state.maxMana and now >= state.regenPausedUntil then
				local before = math.floor(state.mana)
				state.mana =
					math.min(state.maxMana, state.mana + PlayerConfig.ManaRegenPerSecond * state.regenFactor * dt)
				-- Only replicate whole-number changes to avoid spamming the network every frame
				if math.floor(state.mana) ~= before then
					player:SetAttribute("Mana", math.floor(state.mana))
				end
			end
		end
	end)
end

-- Returns nil for an empty slot.
function PlayerStateService:GetSpellInSlot(player: Player, slot: number): string?
	local state = states[player]
	local spellId = state and state.loadout[slot]
	return if spellId and spellId ~= "" then spellId else nil
end

-- spellIds has one entry per usable slot ("" = empty), so its length is the
-- slot count; locked slots beyond it stay "".
local function applyLoadout(player: Player, state: State, spellIds: { string })
	local slots = math.clamp(#spellIds, 1, PlayerConfig.MaxSpellSlots)
	state.loadout = Loadout.decode(Loadout.encode(spellIds)) -- normalizes to MaxSpellSlots entries
	player:SetAttribute("Loadout", Loadout.encode(state.loadout))
	player:SetAttribute("SpellSlots", slots)
end

-- Is this spell in the active loadout (e.g. Phoenix Rebirth, passive)?
function PlayerStateService:HasSpell(player: Player, spellId: string): boolean
	local state = states[player]
	return state ~= nil and table.find(state.loadout, spellId) ~= nil
end

-- Loadout from equipped gear. Ignored while an override is active.
-- 0.46 GC.D.13: mana regen multiplier (1 = normal), set by CurseService.
function PlayerStateService:SetManaRegenFactor(player: Player, factor: number)
	local state = states[player]
	if state and factor == factor then
		state.regenFactor = math.clamp(factor, 0, 1)
	end
end

function PlayerStateService:SetLoadout(player: Player, spellIds: { string })
	local state = states[player]
	if state and not overrides[player] then
		applyLoadout(player, state, spellIds)
	end
end

-- Forces a loadout regardless of equipped gear (e.g. the police-issued
-- loadout). Pass nil to go back to the equipped gear.
function PlayerStateService:SetLoadoutOverride(player: Player, spellIds: { string }?)
	local state = states[player]
	if not state then
		return
	end
	overrides[player] = spellIds
	if spellIds then
		applyLoadout(player, state, spellIds)
	elseif InventoryService then
		applyLoadout(player, state, (InventoryService :: any):GetEquippedSpellIds(player))
	end
end

function PlayerStateService:IsOnCooldown(player: Player, spellId: string): boolean
	local state = states[player]
	if not state then
		return true
	end
	local readyAt = state.cooldowns[spellId]
	return readyAt ~= nil and os.clock() < readyAt
end

-- 0.49 F6: seconds until a spell is ready (0 = ready)
function PlayerStateService:CooldownRemaining(player: Player, spellId: string): number
	local state = states[player]
	local readyAt = state and state.cooldowns[spellId]
	return if readyAt then math.max(0, readyAt - os.clock()) else 0
end

function PlayerStateService:HasMana(player: Player, amount: number): boolean
	local state = states[player]
	return state ~= nil and (state.freeCasts > 0 or state.mana >= amount)
end

local function replicateMana(player: Player, state: State)
	player:SetAttribute("Mana", math.floor(state.mana))
end

-- Spends mana if there is enough (channels pay per tick). Free casts don't
-- cover channels. Returns false and spends nothing otherwise.
function PlayerStateService:SpendMana(player: Player, amount: number): boolean
	local state = states[player]
	if not state or state.mana < amount then
		return false
	end
	state.mana -= amount
	replicateMana(player, state)
	return true
end

-- 0.47 F crafted kit: current and max mana (0, 0 = no state).
function PlayerStateService:GetMana(player: Player): (number, number)
	local state = states[player]
	if not state then
		return 0, 0
	end
	return state.mana, state.maxMana
end

function PlayerStateService:GiveMana(player: Player, amount: number)
	local state = states[player]
	if state and amount > 0 then
		state.mana = math.min(state.maxMana, state.mana + amount)
		replicateMana(player, state)
	end
end

-- Takes up to `amount` mana (Mana Siphon). Returns how much was taken.
function PlayerStateService:DrainMana(player: Player, amount: number): number
	local state = states[player]
	if not state or amount <= 0 then
		return 0
	end
	local taken = math.min(state.mana, amount)
	state.mana -= taken
	replicateMana(player, state)
	return taken
end

-- Overcharge: the next `count` casts are free, then no regen for `pause` seconds.
function PlayerStateService:GrantFreeCasts(player: Player, count: number, pause: number)
	local state = states[player]
	if state then
		state.freeCasts = count
		state.regenPause = pause
		player:SetAttribute("FreeCasts", count)
	end
end

-- Returns false if the player exceeded the hard cast rate limit.
function PlayerStateService:CheckRateLimit(player: Player): boolean
	local state = states[player]
	if not state then
		return false
	end
	local now = os.clock()
	local stamps = state.castTimestamps
	-- drop timestamps older than 1s
	local i = 1
	while i <= #stamps do
		if now - stamps[i] > 1 then
			table.remove(stamps, i)
		else
			i += 1
		end
	end
	if #stamps >= PlayerConfig.MaxCastsPerSecond then
		return false
	end
	table.insert(stamps, now)
	return true
end

-- 0.47 E closure (Return Current, FA-0.47-06): every running cooldown
-- except `except` ends `seconds` sooner.
function PlayerStateService:ReduceCooldowns(player: Player, seconds: number, except: string?)
	local state = states[player]
	if not state or seconds ~= seconds or seconds <= 0 then
		return
	end
	for spellId, readyAt in state.cooldowns do
		if spellId ~= except then
			state.cooldowns[spellId] = readyAt - seconds
		end
	end
end

-- Commits a cast: spends mana and starts cooldown. Call only after validation.
function PlayerStateService:CommitCast(player: Player, spellId: string, manaCost: number, cooldown: number)
	local state = states[player]
	if not state then
		return
	end
	if state.freeCasts > 0 and manaCost > 0 then
		state.freeCasts -= 1
		if state.freeCasts == 0 then
			state.regenPausedUntil = os.clock() + state.regenPause
		end
		player:SetAttribute("FreeCasts", if state.freeCasts > 0 then state.freeCasts else nil)
	else
		state.mana -= manaCost
	end
	state.cooldowns[spellId] = os.clock() + cooldown
	replicateMana(player, state)
end

return PlayerStateService
