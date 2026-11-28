--!strict
-- Owns all per-player runtime state: mana, cooldowns, loadout.
-- Other services READ and REQUEST changes through this API; nobody else
-- stores mana or cooldowns. One owner per piece of data = no spaghetti.
--
-- Mana is replicated to the client via a Player attribute ("Mana"),
-- which is read-only from the client's point of view.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerConfig = require(ReplicatedStorage.Shared.Config.Player)

type State = {
	mana: number,
	cooldowns: { [string]: number }, -- spellId -> os.clock() when ready
	loadout: { string },
	castTimestamps: { number }, -- for rate limiting
}

local PlayerStateService = {}
local states: { [Player]: State } = {}

local function newState(): State
	return {
		mana = PlayerConfig.MaxMana,
		cooldowns = {},
		loadout = table.clone(PlayerConfig.DefaultLoadout),
		castTimestamps = {},
	}
end

function PlayerStateService:Start()
	local function setup(player: Player)
		if states[player] then
			return
		end
		states[player] = newState()
		player:SetAttribute("Mana", PlayerConfig.MaxMana)
		player:SetAttribute("MaxMana", PlayerConfig.MaxMana)
	end
	Players.PlayerAdded:Connect(setup)
	for _, player in Players:GetPlayers() do
		setup(player) -- players who joined before this service started
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)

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

function PlayerStateService:GetSpellInSlot(player: Player, slot: number): string?
	local state = states[player]
	return state and state.loadout[slot]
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
