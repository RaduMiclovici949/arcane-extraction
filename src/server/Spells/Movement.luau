--!strict
-- Dash and Teleport spells. The server picks the destination from the aim
-- and its own checks (distance, line of sight, ground); the client never
-- sends a position the server trusts. Rooted players can't use them.
--   Dash       : Lightning Dash, damages enemies along the way
--   Blink      : to a spot you can see, up to `distance`
--   ShadowStep : behind the enemy player nearest your aim, within `distance`
--   PhaseDoor  : through ONE wall in front of you (wall up to 4 studs thick)
--   Rewind     : back to where you were `duration` seconds ago (and that
--                health, if it was higher)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Context = require(script.Parent.Context)
local Effects = require(script.Parent.Effects)

local Movement = {}

local BODY_HEIGHT = 3 -- root height above the ground
local DASH_HIT_RADIUS = 4
local PHASE_MAX_THICKNESS = 4
local HISTORY_STEP = 0.25
local HISTORY_SECONDS = 6

type Sample = { at: number, position: Vector3, health: number }
local history: { [Player]: { Sample } } = {}

local function flatDirection(from: Vector3, to: Vector3, fallback: Vector3): Vector3
	local offset = to - from
	local flat = Vector3.new(offset.X, 0, offset.Z)
	return if flat.Magnitude > 0.01 then flat.Unit else Vector3.new(fallback.X, 0, fallback.Z).Unit
end

-- A standing spot at (or just below) `point`, or nil if there's no ground.
local function standAt(point: Vector3): Vector3?
	local ground = Context.groundBelow(point + Vector3.new(0, 2, 0), 12)
	return ground and ground + Vector3.new(0, BODY_HEIGHT, 0)
end

local function dash(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local from = cast.root.Position
	local direction = flatDirection(from, cast.aim, cast.root.CFrame.LookVector)
	local distance = spell.distance :: number
	local blocked = workspace:Raycast(from, direction * distance, Context.worldParams({ cast.character :: Instance }))
	local travel = if blocked then math.max(0, (blocked.Position - from).Magnitude - 2) else distance
	if travel < 2 then
		return false, "Blocked"
	end
	local to = standAt(from + direction * travel) or (from + direction * travel)
	-- Enemies along the path (a dash with no payload, like Cinder Step, hurts nobody directly)
	local payload = spell.damage ~= nil or spell.statuses ~= nil
	local pathTargets: { Humanoid } = if payload then Context.allHumanoids() else {}
	for _, humanoid in pathTargets do
		local root = Context.rootOf(humanoid)
		if root and Context.canAffect(ctx, cast.player, humanoid) then
			local offset = root.Position - from
			local along = math.clamp(offset:Dot(direction), 0, travel)
			if (offset - direction * along).Magnitude <= DASH_HIT_RADIUS then
				Context.hit(ctx, cast.player, spell, humanoid, { origin = from })
			end
		end
	end
	Context.moveCharacter(cast.character, to, direction)
	ctx.fx(spell.id, "Dash", { from = from, to = to })
	-- 0.47A Cinder Step: a trail of ember patches along the path
	local wake = spell.wake
	if wake then
		local count = wake.count or 1
		local shared = Effects.share()
		for i = 1, count do
			Effects.patch(ctx, cast.player, spell, from + direction * travel * ((i - 0.5) / count), wake, shared)
		end
	end
	return true
end

local function blink(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local eye = cast.root.Position + Vector3.new(0, 1.5, 0)
	local target = Context.clampRange(eye, cast.aim, spell.distance :: number)
	local toTarget = target - eye
	if toTarget.Magnitude < 2 then
		return false, "TooClose"
	end
	local seen = workspace:Raycast(eye, toTarget, Context.worldParams({ cast.character :: Instance }))
	if seen then
		target = seen.Position - toTarget.Unit * 2 -- stop in front of what's in the way
	end
	local spot = standAt(target)
	if not spot then
		return false, "NoGround"
	end
	local from = cast.root.Position
	Context.moveCharacter(cast.character, spot, toTarget)
	ctx.fx(spell.id, "Teleport", { from = from, to = spot })
	return true
end

local function shadowStep(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local from = cast.root.Position
	local aimDirection = (cast.aim - from).Unit
	local best: BasePart? = nil
	local bestScore = -math.huge
	for _, player in Players:GetPlayers() do
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local root = humanoid and Context.rootOf(humanoid)
		if humanoid and root and player ~= cast.player and Context.canAffect(ctx, cast.player, humanoid) then
			local offset = root.Position - from
			if offset.Magnitude <= (spell.distance :: number) then
				local score = offset.Unit:Dot(aimDirection) -- closest to where you aim
				if score > bestScore then
					best = root
					bestScore = score
				end
			end
		end
	end
	if not best then
		return false, "NoTarget"
	end
	local behind = best.Position - best.CFrame.LookVector * 3
	if workspace:Raycast(best.Position, behind - best.Position, Context.worldParams()) then
		return false, "Blocked"
	end
	local spot = standAt(behind) or behind
	Context.moveCharacter(cast.character, spot, best.Position - spot)
	Context.report(ctx, cast.player, spell, "control", nil, best.Position) -- 0.47 G02: a valid enemy
	ctx.fx(spell.id, "Teleport", { from = from, to = spot })
	return true
end

local function phaseDoor(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local from = cast.root.Position
	local direction = flatDirection(from, cast.aim, cast.root.CFrame.LookVector)
	local distance = spell.distance :: number
	local params = Context.worldParams({ cast.character :: Instance })
	local near = workspace:Raycast(from, direction * distance, params)
	if not near then
		return false, "NoWall"
	end
	-- Find the far side: cast back from beyond the wall
	local beyond = near.Position + direction * (PHASE_MAX_THICKNESS + 1)
	local far = workspace:Raycast(beyond, near.Position - beyond, params)
	local exit = if far then far.Position else near.Position
	if (exit - near.Position).Magnitude > PHASE_MAX_THICKNESS then
		return false, "TooThick"
	end
	local spot = standAt(exit + direction * 2.5)
	if not spot then
		return false, "NoGround"
	end
	-- Only one wall: nothing else between the exit and the spot
	if workspace:Raycast(exit + direction * 0.2, spot - exit, params) then
		return false, "Blocked"
	end
	Context.moveCharacter(cast.character, spot, direction)
	ctx.fx(spell.id, "Teleport", { from = from, to = spot })
	return true
end

local function rewind(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local samples = history[cast.player]
	local wanted = os.clock() - (cast.spell.duration or 3)
	local pick: Sample? = nil
	for _, sample in (samples or {}) :: { Sample } do
		if sample.at <= wanted then
			pick = sample -- newest sample that is old enough
		end
	end
	if not pick then
		return false, "TooEarly"
	end
	local from = cast.root.Position
	Context.moveCharacter(cast.character, pick.position, cast.root.CFrame.LookVector)
	-- FA-0.47-13 Deep Return: the heal back is capped `rewindHealCut` lower
	local back = pick.health - cast.humanoid.Health - (cast.spell.rewindHealCut or 0)
	if back > 0 then
		ctx.Combat:Heal(cast.humanoid, back)
	end
	ctx.fx(cast.spell.id, "Teleport", { from = from, to = pick.position })
	return true
end

local MODES: { [string]: (Context.Ctx, Context.Cast) -> (boolean, string?) } = {
	Blink = blink,
	ShadowStep = shadowStep,
	PhaseDoor = phaseDoor,
	Rewind = rewind,
}

function Movement.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	if not ctx.Status:CanUseMovement(cast.humanoid) then
		return false, "Rooted"
	end
	if cast.spell.kind == "Dash" then
		return dash(ctx, cast)
	end
	local mode = MODES[cast.spell.mode or ""]
	if not mode then
		return false, "UnknownMode"
	end
	return mode(ctx, cast)
end

function Movement.start(_ctx: Context.Ctx)
	-- Position + health history for Rewind (a few seconds per player)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < HISTORY_STEP then
			return
		end
		elapsed = 0
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if root and humanoid and humanoid.Health > 0 then
				local samples = history[player] or {}
				history[player] = samples
				table.insert(samples, { at = now, position = root.Position, health = humanoid.Health })
				while samples[1] and now - samples[1].at > HISTORY_SECONDS do
					table.remove(samples, 1)
				end
			else
				history[player] = nil -- dead or respawning: no rewinding into a past life
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		history[player] = nil
	end)
end

return Movement
