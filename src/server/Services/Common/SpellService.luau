--!strict
-- Handles cast requests. The client only says "I want to cast slot N toward
-- this point". The server decides everything else: which spell that is,
-- where it starts, whether it's allowed, what it hits, and how much damage.
--
-- Validation order (CLAUDE.md rule 5, cheapest first):
--   1. types & finite numbers   2. rate limit   3. alive + character
--   4. state (ghost, flying, silenced/frog/cat, busy channeling)
--   5. slot -> spell lookup     6. cooldown     7. mana
-- Then the spell's KIND handler (src/server/Spells/<Kind>) checks its own
-- rules (range, line of sight, target) and does the effect. Mana and
-- cooldown are only spent if the handler succeeded.
--
-- Channels (held Beams; timed Recall, Bind, Knock) live here: one per
-- player, replicated as Player attributes "ChannelSpell", "ChannelAim"
-- (Vector3, held beams) and "ChannelEndsAt"/"ChannelDuration" (timed).
-- Releasing (RequestChannelStop), interrupts (StatusService), damage
-- (breakOnDamage), death and leaving end them.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Spells = require(Shared.Config.Spells)
local Projectile = require(Shared.Util.Projectile)
local CollisionGroups = require(Shared.Util.CollisionGroups)
local SpellsFolder = script.Parent.Parent.Parent.Spells
local Context = require(SpellsFolder.Context)
local Objects = require(SpellsFolder.Objects)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local SpellService = {}

local PlayerStateService
local CombatService
local StatusService
local StateService -- Map only
local BroomService
local GearService: any

local RequestCast = Net.get("RequestCast")
local RequestChannelAim = Net.get("RequestChannelAim")
local RequestChannelStop = Net.get("RequestChannelStop")
local CastRejected = Net.get("CastRejected")
local SpellFx = Net.get("SpellFx")
local ApplyImpulse = Net.get("ApplyImpulse")
local Notify = Net.get("Notify")

local canAim = RateLimit.new(0.05)
local canStop = RateLimit.new(0.05)

type Handler = {
	cast: (Context.Ctx, Context.Cast) -> (boolean, string?),
	start: ((Context.Ctx) -> ())?,
}

local HANDLERS: { [string]: Handler } = {
	Projectile = require(SpellsFolder.Projectile) :: any,
	Status = require(SpellsFolder.Projectile) :: any, -- a projectile that carries statuses
	Beam = require(SpellsFolder.Beam) :: any,
	Area = require(SpellsFolder.Area) :: any,
	Zone = require(SpellsFolder.Zone) :: any,
	Wall = require(SpellsFolder.Wall) :: any,
	Shield = require(SpellsFolder.Shield) :: any,
	Dash = require(SpellsFolder.Movement) :: any,
	Teleport = require(SpellsFolder.Movement) :: any,
	Self = require(SpellsFolder.Self) :: any,
	Summon = require(SpellsFolder.Summon) :: any,
	Utility = require(SpellsFolder.Utility) :: any,
	SingleUse = require(SpellsFolder.SingleUse) :: any,
	Police = require(SpellsFolder.Police) :: any,
}

type ActiveChannel = Context.Channel & { aim: Vector3?, startedAt: number }
local channels: { [Player]: ActiveChannel } = {}

local ctx: Context.Ctx

---------------------------------------------------------------------------
-- Channels
---------------------------------------------------------------------------

local function clearChannelAttributes(player: Player)
	player:SetAttribute("ChannelSpell", nil)
	player:SetAttribute("ChannelAim", nil)
	player:SetAttribute("ChannelEndsAt", nil)
	player:SetAttribute("ChannelDuration", nil)
end

-- Ends the player's channel. completed = a timed channel ran its full time.
local function endChannel(player: Player, completed: boolean)
	local channel = channels[player]
	if not channel then
		return
	end
	channels[player] = nil
	clearChannelAttributes(player)
	if completed then
		if channel.finish then
			channel.finish()
		end
	elseif channel.cancel then
		channel.cancel()
	end
end

local function startChannel(player: Player, channel: Context.Channel)
	endChannel(player, false)
	local active = channel :: ActiveChannel
	active.startedAt = os.clock()
	channels[player] = active
	player:SetAttribute("ChannelSpell", channel.spell.id)
	if channel.seconds then
		player:SetAttribute("ChannelEndsAt", workspace:GetServerTimeNow() + channel.seconds)
		player:SetAttribute("ChannelDuration", channel.seconds)
	end
end

local function stepChannels(dt: number)
	for player, channel in channels do
		local keep = if channel.tick then channel.tick(dt) else true
		if not keep then
			endChannel(player, false)
		elseif channel.seconds and os.clock() - channel.startedAt >= channel.seconds then
			endChannel(player, true)
		end
	end
end

---------------------------------------------------------------------------
-- Casting
---------------------------------------------------------------------------

local function reject(player: Player, seq: number, reason: string)
	CastRejected:FireClient(player, seq, reason)
end

local function onRequestCast(player: Player, slot: unknown, aimPoint: unknown, seq: unknown)
	-- 1. Types. Everything from the client is untrusted input.
	if typeof(slot) ~= "number" or typeof(aimPoint) ~= "Vector3" or typeof(seq) ~= "number" then
		return
	end
	local slotN = slot :: number
	local aim = aimPoint :: Vector3
	local seqN = seq :: number
	if
		slotN ~= slotN
		or slotN % 1 ~= 0
		or seqN ~= seqN
		or math.abs(seqN) > 1e9
		or not Projectile.isFiniteVector(aim)
	then
		return
	end

	-- 2. Rate limit
	if not PlayerStateService:CheckRateLimit(player) then
		return reject(player, seqN, "RateLimited")
	end

	-- 3. Alive
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not humanoid or not root or humanoid.Health <= 0 then
		return reject(player, seqN, "Dead")
	end

	-- 4. State
	if StateService and not StateService:CanFight(player) then
		return reject(player, seqN, "Ghost") -- ghosts can't fight (DESIGN §3)
	end
	if BroomService and BroomService:IsFlying(player) then
		return reject(player, seqN, "Flying") -- no casting from a broom [DEFAULT]
	end
	if not StatusService:CanCast(humanoid) then
		return reject(player, seqN, "CantCast") -- silenced, frog, cat, frozen tomb
	end
	if channels[player] then
		return reject(player, seqN, "Busy")
	end

	-- 5. Slot lookup (client can't choose an arbitrary spell id)
	local spellId = PlayerStateService:GetSpellInSlot(player, slotN)
	local spell = spellId and Spells[spellId]
	local handler = spell and HANDLERS[spell.kind]
	if not spell or not handler then
		return reject(player, seqN, "EmptySlot")
	end

	-- 6/7. Cooldown & mana (a held beam needs a quarter second of mana to start)
	if PlayerStateService:IsOnCooldown(player, spell.id) then
		return reject(player, seqN, "Cooldown")
	end
	local manaCost = spell.manaCost * GearService:Get(player, "manaCost")
	local upfront = if spell.kind == "Beam" then manaCost * 0.25 else manaCost
	if not PlayerStateService:HasMana(player, upfront) then
		return reject(player, seqN, "NoMana")
	end

	-- Casting breaks Vanish / Glamour; Static Field punishes casting inside it
	StatusService:BreakOn(humanoid, "Cast")
	for _, zone in Objects.penaltyZonesAt(root.Position) do
		if zone.owner and zone.owner ~= player then
			CombatService:ApplyDamage(
				humanoid,
				{ amount = zone.castPenalty :: number, source = zone.owner, element = "Storm" }
			)
		end
	end
	if humanoid.Health <= 0 then
		return reject(player, seqN, "Dead")
	end

	local ok, reason = handler.cast(ctx, {
		player = player,
		character = character,
		humanoid = humanoid,
		root = root,
		spell = spell,
		aim = aim,
		seq = seqN,
	})
	if not ok then
		return reject(player, seqN, reason or "Failed")
	end
	local cooldown = spell.cooldown * GearService:Get(player, "cooldown")
	PlayerStateService:CommitCast(player, spell.id, if spell.kind == "Beam" then 0 else manaCost, cooldown)
end

local function onRequestChannelAim(player: Player, aimPoint: unknown)
	if typeof(aimPoint) ~= "Vector3" or not Projectile.isFiniteVector(aimPoint :: Vector3) then
		return
	end
	if not canAim(player) then
		return
	end
	local channel = channels[player]
	if channel and not channel.seconds then
		channel.aim = aimPoint :: Vector3
		player:SetAttribute("ChannelAim", aimPoint)
	end
end

local function onRequestChannelStop(player: Player)
	if not canStop(player) then
		return
	end
	local channel = channels[player]
	if channel and not channel.seconds then
		endChannel(player, false) -- only held channels end on release
	end
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

local function impulse(humanoid: Humanoid, velocity: Vector3)
	local player = Players:GetPlayerFromCharacter(humanoid.Parent)
	if player then
		ApplyImpulse:FireClient(player, velocity) -- characters are client-simulated
		return
	end
	local root = Context.rootOf(humanoid)
	if root and not root.Anchored then
		root.AssemblyLinearVelocity += velocity
	end
end

function SpellService:Init(registry)
	PlayerStateService = registry.PlayerStateService
	CombatService = registry.CombatService
	StatusService = registry.StatusService
	StateService = registry.StateService
	BroomService = registry.BroomService
	GearService = registry.GearService
	CollisionGroups.ensure()

	ctx = {
		Combat = registry.CombatService,
		Status = registry.StatusService,
		PlayerState = registry.PlayerStateService,
		State = registry.StateService,
		Broom = registry.BroomService,
		BreakIn = registry.BreakInService,
		Loot = registry.LootService,
		Inventory = registry.InventoryService,
		Raid = registry.RaidService,
		Squad = registry.SquadService,
		fx = function(spellId: string, fx: string, data: { [string]: any })
			SpellFx:FireAllClients(spellId, fx, data)
		end,
		impulse = impulse,
		notify = function(player: Player, text: string, kind: string)
			Notify:FireClient(player, text, kind)
		end,
		startChannel = startChannel,
		channelAim = function(player: Player): Vector3?
			local channel = channels[player]
			return channel and channel.aim
		end,
		objects = Objects,
		Gear = registry.GearService,
	}
end

function SpellService:Start()
	RequestCast.OnServerEvent:Connect(onRequestCast)
	RequestChannelAim.OnServerEvent:Connect(onRequestChannelAim)
	RequestChannelStop.OnServerEvent:Connect(onRequestChannelStop)
	RunService.Heartbeat:Connect(stepChannels)

	local started: { [Handler]: boolean } = {}
	for _, handler in HANDLERS do
		if handler.start and not started[handler] then
			started[handler] = true
			handler.start(ctx)
		end
	end

	StatusService:OnInterrupted(function(humanoid)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		if player then
			endChannel(player, false)
		end
	end)
	CombatService:OnDamaged(function(humanoid)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		local channel = player and channels[player]
		if player and channel and channel.breakOnDamage then
			endChannel(player, false)
			Notify:FireClient(player, `{channel.spell.displayName} interrupted: you took damage.`, "bad")
		end
	end)
	local function onPlayer(player: Player)
		player.CharacterRemoving:Connect(function()
			endChannel(player, false)
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		channels[player] = nil
	end)
end

return SpellService
