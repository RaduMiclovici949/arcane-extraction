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
-- replicates it as the "Loadout" attribute (see Shared/Util/Loadout).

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
}

local PlayerStateService = {}
local states: { [Player]: State } = {}
local overrides: { [Player]: { string }? } = {} -- forced loadouts (SetLoadoutOverride)

local InventoryService

local function newState(): State
	return {
		mana = PlayerConfig.MaxMana,
		cooldowns = {},
		loadout = Loadout.empty(),
		castTimestamps = {},
	}
end

function PlayerStateService:Init(registry)
	InventoryService = registry.InventoryService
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
	end
	Players.PlayerAdded:Connect(setup)
	for _, player in Players:GetPlayers() do
		setup(player) -- players who joined before this service started
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		overrides[player] = nil
	end)

	-- Equipment changed (or data just loaded): refresh the active loadout
	if InventoryService then
		InventoryService:OnEquippedChanged(function(player)
			self:SetLoadout(player, InventoryService:GetEquippedSpellIds(player))
		end)
	end

	-- Mana regen
	RunService.Heartbeat:Connect(function(dt)
		for player, state in states do
			if state.mana < PlayerConfig.MaxMana then
				local before = math.floor(state.mana)
				state.mana = math.min(PlayerConfig.MaxMana, state.mana + PlayerConfig.ManaRegenPerSecond * dt)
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

local function applyLoadout(player: Player, state: State, spellIds: { string })
	state.loadout = Loadout.decode(Loadout.encode(spellIds)) -- normalizes to SpellSlots entries
	player:SetAttribute("Loadout", Loadout.encode(state.loadout))
end

-- Loadout from equipped gear. Ignored while an override is active.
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
		applyLoadout(player, state, InventoryService:GetEquippedSpellIds(player))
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

function PlayerStateService:HasMana(player: Player, amount: number): boolean
	local state = states[player]
	return state ~= nil and state.mana >= amount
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

-- Commits a cast: spends mana and starts cooldown. Call only after validation.
function PlayerStateService:CommitCast(player: Player, spellId: string, manaCost: number, cooldown: number)
	local state = states[player]
	if not state then
		return
	end
	state.mana -= manaCost
	state.cooldowns[spellId] = os.clock() + cooldown
	player:SetAttribute("Mana", math.floor(state.mana))
end

return PlayerStateService
