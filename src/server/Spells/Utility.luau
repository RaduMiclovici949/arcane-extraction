--!strict
-- Utility spells.
--   Knock       : aim at a locked door; it opens silently after the
--                 building's break-in time minus `timeSaved` (a short
--                 channel: stay close). Still a break-in: you turn Red.
--   Telekinesis : aim at a container to search it from up to `range`, or at
--                 an enemy player to yank them `distance` toward you
--   Dispel      : removes spell walls/zones/summons within `radius`,
--                 enemies' shields and buffs there, and your own debuffs
--   Crossing    : 0.47A Ice Bridge / Rootbridge. Bridges the tagged
--                 SpellCrossing anchor (attribute Crossing = spell.crossing)
--                 nearest your aim for `duration`; only authored crossings,
--                 never arbitrary geometry. Anyone may walk it; it vanishes.
--   Illuminate  : 0.47A Beacon Glyph. Lights hidden GlyphAnchor parts near
--                 your aim that you can see (attribute LitUntil, server time)
--                 and tells you their clue. Never reveals players or items.
--   Decoy       : 0.47A False Footsteps. A thrown sound at the aimed spot
--                 (Noise "decoy", twice): guards and townsfolk go to look.
--                 No crime change, no fake markers. Expeditions only.
--   Fixture     : 0.47A GDE-G02 noncombat utility (Kindle Lantern, Lift
--                 Fixture, Detect Resonance, Mend Fixture, Read Rune, Ground
--                 Conduit). Aim at a MagicFixture of the spell's `fixture`
--                 kind; FixtureService re-checks range, sight and access and
--                 does the effect. Legal for Ghosts, never a crime or PvP.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MovementGuard = require(script.Parent.Parent.Util.MovementGuard)

local CollectionService = game:GetService("CollectionService")
local Statuses = require(ReplicatedStorage.Shared.Config.Statuses)
local MapTags = require(ReplicatedStorage.Shared.Util.MapTags)
local Text = require(ReplicatedStorage.Shared.Util.Text)
local Context = require(script.Parent.Context)

local Utility = {}

local MIN_KNOCK_SECONDS = 0.5

-- What the caster's aim hits within `range` (first part, ignoring self).
local function aimHit(cast: Context.Cast, range: number): RaycastResult?
	local eye = cast.root.Position + Vector3.new(0, 1.5, 0)
	local direction = cast.aim - eye
	if direction.Magnitude < 0.01 then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { cast.character }
	return workspace:Spherecast(eye, 0.75, direction.Unit * range, params)
end

local function knock(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	if not ctx.BreakIn then
		return false, "NoDoors"
	end
	local range = spell.range or 12
	local result = aimHit(cast, range)
	local building = result and ctx.BreakIn:GetBuildingOf(result.Instance)
	if not result or not building or (result.Instance.Name ~= "Door" and result.Instance.Name ~= "Lever") then
		return false, "NoDoor"
	end
	if ctx.BreakIn:IsOpen(building) then
		return false, "AlreadyOpen"
	end
	local doorPart = result.Instance :: BasePart
	local seconds = math.max(MIN_KNOCK_SECONDS, (ctx.BreakIn:GetBreakInSeconds(building) or 3) - (spell.timeSaved or 0))
	ctx.startChannel(cast.player, {
		spell = spell,
		seconds = seconds,
		tick = function(): boolean
			return cast.humanoid.Health > 0 and MovementGuard.withinRange(cast.player, doorPart.Position, range + 4)
		end,
		finish = function()
			if ctx.BreakIn and ctx.BreakIn:OpenBy(cast.player, building, "knocked open") then
				ctx.fx(spell.id, "Burst", { position = doorPart.Position, radius = 3 })
				Context.report(ctx, cast.player, spell, "control", nil, doorPart.Position) -- 0.47 G02
			end
		end,
	})
	return true
end

local function telekinesis(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local result = aimHit(cast, spell.range or 30)
	if not result then
		return false, "NoTarget"
	end
	local humanoid = Context.humanoidOf(result.Instance)
	if humanoid then
		local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
		local root = Context.rootOf(humanoid)
		if not victim or not root or not Context.canAffect(ctx, cast.player, humanoid) then
			return false, "NoTarget"
		end
		local toward = cast.root.Position - root.Position
		local flat = Vector3.new(toward.X, 0, toward.Z)
		if flat.Magnitude > 0.01 then
			-- impulse lasts ~0.2s on the client: distance / 0.2 = speed
			ctx.impulse(humanoid, flat.Unit * ((spell.distance or 10) / 0.2) + Vector3.new(0, 12, 0))
		end
		Context.hit(ctx, cast.player, spell, humanoid) -- interrupt (breaks their channel)
		ctx.fx(spell.id, "Chain", { points = { cast.root.Position, root.Position } })
		return true
	end
	if ctx.Loot and result.Instance:IsA("BasePart") and ctx.Loot:SearchFrom(cast.player, result.Instance) then
		ctx.fx(spell.id, "Chain", { points = { cast.root.Position, result.Position } })
		Context.report(ctx, cast.player, spell, "control", nil, result.Position) -- 0.47 G02: a real container
		return true
	end
	return false, "NoTarget"
end

local function dispel(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local radius = spell.radius or 8
	local center = cast.root.Position
	-- 0.47 G02: removing a hostile spell object, an enemy's shield or buff, or
	-- one of your own debuffs is a meaningful use (nothing removed: none)
	local removed = false
	for _, entry in ctx.objects.near(center, radius) do
		removed = removed or entry.owner ~= cast.player
		entry.destroy()
	end
	for _, humanoid in Context.inRadius(center, radius) do
		if humanoid ~= cast.humanoid and Context.canAffect(ctx, cast.player, humanoid) then
			removed = removed or ctx.Combat:HasShield(humanoid)
			ctx.Combat:ClearShields(humanoid)
			ctx.Status:Clear(humanoid, function(_, def: Statuses.StatusDef)
				removed = removed or def.buff == true
				return def.buff == true
			end)
		end
	end
	ctx.Status:Clear(cast.humanoid, function(_, def: Statuses.StatusDef)
		removed = removed or def.negative == true
		return def.negative == true
	end)
	if removed then
		Context.report(ctx, cast.player, spell, "control", nil, center)
	end
	ctx.fx(spell.id, "Burst", { position = center, radius = radius })
	return true
end

-- 0.47A Ice Bridge / Rootbridge
local function crossing(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local reach = spell.castRange or 40
	local best: BasePart? = nil
	local bestDistance = 15 -- the anchor must be near where you aim
	for _, anchor in CollectionService:GetTagged(MapTags.SpellCrossing) do
		if anchor:IsA("BasePart") and anchor:GetAttribute("Crossing") == spell.crossing then
			local fromCaster = (anchor.Position - cast.root.Position).Magnitude
			local fromAim = (anchor.Position - cast.aim).Magnitude
			if fromCaster <= reach + anchor.Size.Magnitude / 2 and fromAim < bestDistance then
				best, bestDistance = anchor, fromAim
			end
		end
	end
	if not best then
		ctx.notify(cast.player, Text.get("Spell.NoCrossing"), "info")
		return false, "NoCrossing"
	end
	local anchor = best :: BasePart
	local now = workspace:GetServerTimeNow()
	local busy = anchor:GetAttribute("BridgedUntil")
	if type(busy) == "number" and busy > now then
		ctx.notify(cast.player, Text.get("Spell.CrossingBusy"), "info")
		return false, "CrossingBusy"
	end
	local duration = spell.duration :: number
	anchor:SetAttribute("BridgedUntil", now + duration)
	local deck = Context.visualPart(
		`{spell.id}Deck`,
		Vector3.new(anchor.Size.X, 1, anchor.Size.Z),
		anchor.CFrame * CFrame.new(0, anchor.Size.Y / 2 + 0.5, 0),
		spell.color,
		0.1
	)
	deck.Material = if spell.crossing == "Ice" then Enum.Material.Ice else Enum.Material.Wood
	deck.CanCollide = true
	deck.CanQuery = true
	ctx.fx(spell.id, "Burst", { position = deck.Position, radius = math.max(deck.Size.X, deck.Size.Z) / 2 })
	Context.report(ctx, cast.player, spell, "control", nil, deck.Position) -- 0.47 G02: an authored crossing
	task.delay(duration, function()
		deck:Destroy()
		if anchor:GetAttribute("BridgedUntil") == now + duration then
			anchor:SetAttribute("BridgedUntil", nil)
		end
	end)
	return true
end

-- 0.47A Beacon Glyph
local function illuminate(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local radius = spell.radius or 20
	local eye = cast.root.Position + Vector3.new(0, 1.5, 0)
	local lit = 0
	local until_ = workspace:GetServerTimeNow() + (spell.duration :: number)
	for _, glyph in CollectionService:GetTagged(MapTags.GlyphAnchor) do
		if
			glyph:IsA("BasePart")
			and (glyph.Position - cast.aim).Magnitude <= radius
			and (glyph.Position - eye).Magnitude <= (spell.castRange or 40) + radius
		then
			local toGlyph = glyph.Position - eye
			local blocked = workspace:Raycast(eye, toGlyph, Context.worldParams({ cast.character :: Instance, glyph }))
			if not blocked then
				glyph:SetAttribute("LitUntil", until_)
				glyph:SetAttribute("LitBy", cast.player.UserId)
				ctx.fx(spell.id, "Burst", { position = glyph.Position, radius = 2.5 })
				local clueKey = glyph:GetAttribute("ClueKey")
				ctx.notify(
					cast.player,
					if type(clueKey) == "string"
						then Text.format("Spell.GlyphRevealed", { clue = Text.get(clueKey) })
						else Text.get("Spell.GlyphNoClue"),
					"info"
				)
				lit += 1
			end
		end
	end
	if lit == 0 then
		ctx.notify(cast.player, Text.get("Spell.NothingToReveal"), "info")
		return false, "NothingToReveal"
	end
	Context.report(ctx, cast.player, spell, "control", nil, cast.aim) -- 0.47 G02: a real glyph
	return true
end

-- 0.47A False Footsteps
local function decoy(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local noise = ctx.Noise
	if not noise then
		ctx.notify(cast.player, Text.get("Spell.NoListeners"), "info")
		return false, "NoListeners"
	end
	local point = Context.clampRange(cast.root.Position, cast.aim, spell.castRange or 40)
	local ground = Context.groundBelow(point, 30)
	if not ground then
		return false, "NoGround"
	end
	local duration = spell.duration :: number
	ctx.fx(spell.id, "Marker", { position = ground, radius = 2, duration = duration })
	noise:Emit(cast.player, ground, "decoy")
	task.delay(duration / 2, function()
		if cast.player.Parent then
			noise:Emit(cast.player, ground, "decoy")
		end
	end)
	return true
end

-- 0.47A GDE-G02 noncombat utility on marked fixtures
local function fixture(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local fixtures = ctx.Fixtures
	local result = aimHit(cast, (spell.range or 12) + 4)
	local target = result and fixtures:Resolve(result.Instance)
	local reason: string? = nil
	if not target then
		reason = "Fixture.NoTarget"
	elseif target:GetAttribute("Fixture") ~= spell.fixture then
		reason = "Fixture.WrongKind"
	else
		local ok, why = fixtures:Use(cast.player, target, spell.fixture :: string, spell.range)
		if ok then
			ctx.fx(spell.id, "Burst", { position = target.Position, radius = 2 })
			Context.report(ctx, cast.player, spell, "control", nil, target.Position) -- 0.47 G02
			return true
		end
		reason = why or "Fixture.NoTarget"
	end
	ctx.notify(cast.player, Text.get(reason :: string), "info")
	return false, reason
end

local MODES: { [string]: (Context.Ctx, Context.Cast) -> (boolean, string?) } = {
	Knock = knock,
	Telekinesis = telekinesis,
	Dispel = dispel,
	Crossing = crossing,
	Illuminate = illuminate,
	Decoy = decoy,
	Fixture = fixture,
}

function Utility.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local mode = MODES[cast.spell.mode or ""]
	if not mode then
		return false, "UnknownMode"
	end
	return mode(ctx, cast)
end

return Utility
