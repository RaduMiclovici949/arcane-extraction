--!strict
-- Client side of casting. Two jobs:
--   1. Send cast REQUESTS (with a local cooldown/mana pre-check so the UI
--      feels instant; the server still has the final say). Held spells
--      (Beam) keep sending where you aim until you release.
--   2. Draw PROJECTILE visuals for everyone, driven by server FACTS
--      (SpellCast / SpellEnded). Everything else (bursts, beams, markers)
--      is drawn by SpellFxController.
--
-- Your own projectiles are predicted: they appear the moment you press the
-- key (pellet spread and arcs use the same math as the server, Util/
-- Projectile), then get corrected or removed when the server responds.
-- Nothing in this file can deal damage, by design.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Spells = require(Shared.Config.Spells)
local Loadout = require(Shared.Util.Loadout)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local BroomCast = require(Shared.Util.BroomCast)
local FixtureRules = require(Shared.Util.FixtureRules)
local Projectile = require(Shared.Util.Projectile)
local MasteryRules = require(Shared.Util.MasteryRules)
local CastState = require(Shared.Util.CastState)
local SpellTiming = require(Shared.Util.SpellTiming)

local LocalPlayer = Players.LocalPlayer

-- 0.47 G02: draw a caster's spell as their equipped mastery choice changes it
-- (speed, range, pellets...; the server is the authority, this is the look)
local function withMastery(caster: Player, spell: Spells.SpellDef): Spells.SpellDef
	if not FeatureFlags.isEnabled("SpellMastery047") then
		return spell
	end
	local choiceId = MasteryRules.decode(caster:GetAttribute(MasteryRules.AttributeName) :: string?)[spell.id]
	return MasteryRules.effective(spell, choiceId, FeatureFlags.isEnabled("CombatModel"))
end

local RequestCast = Net.get("RequestCast")
local RequestChannelAim = Net.get("RequestChannelAim")
local RequestChannelStop = Net.get("RequestChannelStop")
local SpellCast = Net.get("SpellCast")
local SpellEnded = Net.get("SpellEnded")
local CastRejected = Net.get("CastRejected")

type Visual = {
	part: BasePart,
	spell: Spells.SpellDef,
	origin: Vector3,
	direction: Vector3,
	position: Vector3,
	startTime: number,
	target: Model?, -- homing
	levelAt: number?, -- 0.49 F5: same path as the server (Util/Projectile)
}

local SpellController = {}
local InputController

local visuals: { [string]: Visual } = {} -- key = "userId:seq:pellet"
local localCooldowns: { [string]: number } = {}
local seqSpell: { [number]: string } = {} -- 0.49 F6: which spell a pending seq was
local lastCastId: string? = nil -- 0.47 E closure: Return Current spares the spell that hit
local nextSeq = 0
local holding = false -- a held spell is being channeled by us
local aimElapsed = 0
-- 0.48 (PX06-06, Targeting048): when the server stopped one of our spells
-- (a wind-up cut short, a held channel ended while still held), for the hotbar
local interruptedAt: { [string]: number } = {}
local holdStartedAt = 0

local AIM_SEND_INTERVAL = 1 / 15
local PREDICTED_KINDS = { Projectile = true, Status = true }
-- Statuses that stop casting (mirrors Config/Statuses noCast; server decides)
local NO_CAST = { Frog = true, Silence = true, CatForm = true, Invulnerable = true }

local function key(player: Player, seq: number, pellet: number?): string
	return `{player.UserId}:{seq}:{pellet or 0}`
end

local function makeOrb(spell: Spells.SpellDef): BasePart
	local radius = (spell.radius or 1) * (spell.size or 1)
	local orb = Instance.new("Part")
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.one * radius * 2
	orb.Color = spell.color
	orb.Material = Enum.Material.Neon
	orb.Anchored = true
	orb.CanCollide = false
	orb.CanQuery = false
	orb.CanTouch = false
	orb.CastShadow = false
	local light = Instance.new("PointLight")
	light.Color = spell.color
	light.Range = 10
	light.Parent = orb
	orb.Parent = workspace
	return orb
end

local function spawnVisual(
	k: string,
	spell: Spells.SpellDef,
	origin: Vector3,
	direction: Vector3,
	target: Model?,
	levelAt: number?
)
	local existing = visuals[k]
	if existing then
		existing.part:Destroy()
	end
	visuals[k] = {
		part = makeOrb(spell),
		spell = spell,
		origin = origin,
		direction = direction,
		position = origin,
		startTime = os.clock(),
		target = target,
		levelAt = levelAt,
	}
end

-- One visual per pellet (or a single one).
local function spawnAll(
	caster: Player,
	seq: number,
	spell: Spells.SpellDef,
	origin: Vector3,
	direction: Vector3,
	target: Model?,
	levelAt: number?
)
	if spell.pellets then
		for i, pelletDirection in Projectile.pelletDirections(direction, spell.pellets.count, spell.pellets.spread, seq) do
			spawnVisual(key(caster, seq, i), spell, origin, pelletDirection, target, levelAt)
		end
	else
		spawnVisual(key(caster, seq, nil), spell, origin, direction, target, levelAt)
	end
end

local function endVisual(k: string, endPoint: Vector3?)
	local v = visuals[k]
	if not v then
		return
	end
	visuals[k] = nil
	if endPoint then
		v.part.Position = endPoint
	end
	-- Impact flash hook: swap this for a proper VFX module later
	v.part.Transparency = 0.5
	task.delay(0.08, function()
		v.part:Destroy()
	end)
end

local function endAllOf(player: Player, seq: number)
	local prefix = `{player.UserId}:{seq}:`
	for k in visuals do
		if string.sub(k, 1, #prefix) == prefix then
			endVisual(k, nil)
		end
	end
end

local function myHumanoid(): Humanoid?
	local character = LocalPlayer.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function statusBlocksCasting(): boolean
	local humanoid = myHumanoid()
	local raw = humanoid and humanoid:GetAttribute("Status")
	if typeof(raw) ~= "string" then
		return false
	end
	for _, id in string.split(raw, ",") do
		if NO_CAST[id] then
			return true
		end
	end
	return false
end

-- Public API: called by InputController. Returns true if a request was sent.
function SpellController:TryCast(slot: number, aimPoint: Vector3): boolean
	if statusBlocksCasting() or LocalPlayer:GetAttribute("ChannelSpell") ~= nil then
		return false
	end
	local spellId = Loadout.decode(LocalPlayer:GetAttribute("Loadout") :: string?)[slot]
	local baseSpell = if spellId and spellId ~= "" then Spells[spellId] else nil
	if not baseSpell then
		return false
	end
	local spell = withMastery(LocalPlayer, baseSpell)
	-- 0.46: with CrimePolicy a Ghost may cast (legal hunting; crimes ask first);
	-- 0.47A noncombat fixture spells are always legal for a Ghost
	if
		LocalPlayer:GetAttribute("RunState") == "Ghost"
		and not FeatureFlags.isEnabled("CrimePolicy")
		and not FixtureRules.isFixtureSpell(spell)
	then
		return false
	end
	if LocalPlayer:GetAttribute("Flying") == true and not BroomCast.allowed(spell) then
		return false -- 0.46 M5.6: only shields, self spells and utility from a broom (server enforces)
	end

	local now = os.clock()
	if (localCooldowns[spell.id] or 0) > now then
		return false
	end
	local mana = (LocalPlayer:GetAttribute("Mana") :: number?) or 0
	local free = ((LocalPlayer:GetAttribute("FreeCasts") :: number?) or 0) > 0
	local combatModel = FeatureFlags.isEnabled("CombatModel") -- 0.49 F6: the server's numbers
	local manaCost = SpellTiming.manaCost(spell, combatModel) * (spell.manaScale or 1)
	local upfront = if spell.kind == "Beam" then manaCost * 0.25 else manaCost
	if mana < upfront and not free then
		return false
	end

	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end

	nextSeq += 1
	localCooldowns[spell.id] = now + SpellTiming.cooldown(spell, combatModel) * (spell.cooldownScale or 1)
	seqSpell[nextSeq] = spell.id
	seqSpell[nextSeq - 64] = nil
	lastCastId = spell.id
	if PREDICTED_KINDS[spell.kind] then
		local origin = Projectile.castOrigin(root)
		if (aimPoint - origin).Magnitude < 0.01 then
			return false
		end
		local levelAt = if spell.gravity or spell.homing then nil else Projectile.levelDistance(origin, aimPoint)
		spawnAll(LocalPlayer, nextSeq, spell, origin, (aimPoint - origin).Unit, nil, levelAt)
	end
	holding = spell.kind == "Beam"
	holdStartedAt = now
	RequestCast:FireServer(slot, aimPoint, nextSeq)
	return true
end

-- 0.48 (PX06-06): the same local pre-checks TryCast makes, as hotbar facts
-- (display only: the server still decides every cast).
function SpellController:GetSlotFacts(slot: number): CastState.Facts
	local spellId = Loadout.decode(LocalPlayer:GetAttribute("Loadout") :: string?)[slot]
	local baseSpell = if spellId and spellId ~= "" then Spells[spellId] else nil
	local now = os.clock()
	if not baseSpell then
		return {
			hasSpell = false,
			blocked = false,
			cooldown = 0,
			mana = 0,
			cost = 0,
			free = false,
			casting = false,
			interruptedAt = nil,
			now = now,
		}
	end
	local spell = withMastery(LocalPlayer, baseSpell)
	local channel = LocalPlayer:GetAttribute("ChannelSpell")
	local windUp = LocalPlayer:GetAttribute("WindUpSpell")
	local blocked = statusBlocksCasting()
		or (channel ~= nil and channel ~= spell.id)
		or (LocalPlayer:GetAttribute("RunState") == "Ghost" and not FeatureFlags.isEnabled("CrimePolicy") and not FixtureRules.isFixtureSpell(
			spell
		))
		or (LocalPlayer:GetAttribute("Flying") == true and not BroomCast.allowed(spell))
	local manaCost = SpellTiming.manaCost(spell, FeatureFlags.isEnabled("CombatModel")) * (spell.manaScale or 1)
	return {
		hasSpell = true,
		blocked = blocked,
		cooldown = SpellController:GetCooldownRemaining(spell.id),
		mana = (LocalPlayer:GetAttribute("Mana") :: number?) or 0,
		cost = if spell.kind == "Beam" then manaCost * 0.25 else manaCost,
		free = ((LocalPlayer:GetAttribute("FreeCasts") :: number?) or 0) > 0,
		casting = channel == spell.id or windUp == spell.id,
		interruptedAt = interruptedAt[spell.id],
		now = now,
	}
end

-- The cast button was released (ends held spells).
function SpellController:Release()
	if holding then
		holding = false
		RequestChannelStop:FireServer()
	end
end

function SpellController:GetCooldownRemaining(spellId: string): number
	return math.max(0, (localCooldowns[spellId] or 0) - os.clock())
end

function SpellController:Init(registry)
	InputController = registry.InputController
end

local function stepVisual(v: Visual, now: number, dt: number): boolean
	local spell = v.spell
	local speed = spell.speed or 0
	local elapsed = now - v.startTime
	if speed * elapsed > (spell.range or 0) + 5 then
		return false -- safety net if an end message is lost
	end
	if spell.homing and not spell.gravity then
		local targetRoot = v.target and v.target:FindFirstChild("HumanoidRootPart") :: BasePart?
		if targetRoot then
			v.direction = Projectile.steer(v.direction, targetRoot.Position - v.position, spell.homing * dt)
		end
		v.position += v.direction * speed * dt
	elseif spell.gravity then
		v.position = Projectile.arcPositionAt(v.origin, v.direction, speed, spell.gravity, elapsed)
	else
		v.position = Projectile.positionAt(v.origin, v.direction, speed, elapsed, v.levelAt)
	end
	v.part.Position = v.position
	return true
end

function SpellController:Start()
	SpellCast.OnClientEvent:Connect(
		function(
			caster: Player,
			spellId: string,
			origin: Vector3,
			direction: Vector3,
			seq: number,
			target: Model?,
			levelAt: number?
		)
			local baseSpell = Spells[spellId]
			if not baseSpell then
				return
			end
			local spell = withMastery(caster, baseSpell)
			-- Our own casts are already predicted; respawning would make the orb
			-- jump backwards by our ping. Keep the prediction, take the target.
			if caster == LocalPlayer and visuals[key(caster, seq, if spell.pellets then 1 else nil)] then
				-- 0.49 F5: take the server's level-off point (its origin may differ slightly)
				for k, v in visuals do
					if string.sub(k, 1, #`{caster.UserId}:{seq}:`) == `{caster.UserId}:{seq}:` then
						v.levelAt = if typeof(levelAt) == "number" then levelAt else nil
					end
				end
				if target then
					for k, v in visuals do
						if string.sub(k, 1, #`{caster.UserId}:{seq}:`) == `{caster.UserId}:{seq}:` then
							v.target = target
						end
					end
				end
				return
			end
			spawnAll(
				caster,
				seq,
				spell,
				origin,
				direction,
				target,
				if typeof(levelAt) == "number" then levelAt else nil
			)
		end
	)

	SpellEnded.OnClientEvent:Connect(
		function(caster: Player, seq: number, endPoint: Vector3, _hit: boolean, pellet: number?)
			endVisual(key(caster, seq, pellet), endPoint)
		end
	)

	-- 0.47 E closure (Return Current, FA-0.47-06): the server cut every
	-- running cooldown; the hotbar follows by the same number of seconds
	local lastCut = (LocalPlayer:GetAttribute("BossCooldownCut") :: number?) or 0
	LocalPlayer:GetAttributeChangedSignal("BossCooldownCut"):Connect(function()
		local cut = (LocalPlayer:GetAttribute("BossCooldownCut") :: number?) or 0
		local delta = cut - lastCut
		lastCut = cut
		if delta > 0 then
			for spellId, readyAt in localCooldowns do
				if spellId ~= lastCastId then
					localCooldowns[spellId] = readyAt - delta
				end
			end
		end
	end)

	CastRejected.OnClientEvent:Connect(function(seq: number, reason: string, remaining: number?)
		-- Server said no: remove the predicted orbs. 0.49 F6: only that spell's
		-- cooldown changes; on "Cooldown" it takes the server's remaining time
		-- (clearing every cooldown let the next click draw another phantom).
		endAllOf(LocalPlayer, seq)
		local spellId = seqSpell[seq]
		seqSpell[seq] = nil
		if spellId then
			if reason == "Cooldown" and typeof(remaining) == "number" and remaining == remaining then
				localCooldowns[spellId] = os.clock() + math.clamp(remaining, 0, 120)
			else
				localCooldowns[spellId] = nil
			end
		end
		holding = false
	end)

	RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		for k, v in visuals do
			if not stepVisual(v, now, dt) then
				endVisual(k, nil)
			end
		end
		-- Held spell: keep the server updated on where we aim
		if holding then
			aimElapsed += dt
			if aimElapsed >= AIM_SEND_INTERVAL then
				aimElapsed = 0
				RequestChannelAim:FireServer(InputController:GetAimPoint())
			end
		end
	end)

	-- The server ended our channel (out of mana, interrupted): stop holding
	local lastChannel: string? = nil
	LocalPlayer:GetAttributeChangedSignal("ChannelSpell"):Connect(function()
		local channel = LocalPlayer:GetAttribute("ChannelSpell")
		if channel == nil then
			-- 0.48 (PX06-06): ended while still held, before its own limit = stopped
			local spell = if lastChannel then Spells[lastChannel] else nil
			if
				holding
				and spell
				and FeatureFlags.isEnabled("Targeting048")
				and os.clock() - holdStartedAt < (spell.maxDuration or math.huge) - 0.2
			then
				interruptedAt[spell.id] = os.clock()
			end
			holding = false
		end
		lastChannel = if typeof(channel) == "string" then channel else nil
	end)

	-- 0.48 (PX06-06): a wind-up that ends before its time was cut short
	local windUpSpell: string? = nil
	local windUpEndsAt = 0
	LocalPlayer:GetAttributeChangedSignal("WindUpSpell"):Connect(function()
		local current = LocalPlayer:GetAttribute("WindUpSpell")
		if current == nil and windUpSpell and FeatureFlags.isEnabled("Targeting048") then
			if workspace:GetServerTimeNow() < windUpEndsAt - 0.15 then
				interruptedAt[windUpSpell] = os.clock()
			end
		end
		windUpSpell = if typeof(current) == "string" then current else nil
		windUpEndsAt = (LocalPlayer:GetAttribute("WindUpEndsAt") :: number?) or 0
	end)
	LocalPlayer:GetAttributeChangedSignal("WindUpEndsAt"):Connect(function()
		local endsAt = LocalPlayer:GetAttribute("WindUpEndsAt")
		if typeof(endsAt) == "number" then
			windUpEndsAt = endsAt
		end
	end)
end

return SpellController
