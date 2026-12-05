--!strict
-- 0.48 Adaptive spell targeting rules (FA-0.48-02, contract C-TGT). Pure: no
-- Instances, no services; TargetingController feeds it facts it can see
-- (replicated, on-screen, line-of-sight checked) and Lune specs pin it
-- (tests/Targeting048.spec).
--
--   resolve(spell)                 the spell's deliberate profile (Config/Targeting)
--   eligible(resolved, info)       may this spell select that target?
--   hostilePlayer(...)             Ghost / Red / Watch / squad / duel rules
--   strength(device, context, mode, scale)  assistance numbers (PvP capped)
--   score / step / lock / switch / release / validity   selection state
--   bend(origin, aim, target, cone, share)  the assisted aim point
--   newPlacement / place / commit / cancel  Ground preview
--   colorFor / glyphFor            highlight look (colour-blind palette + shapes)
--
-- Assistance only moves the aim point the player sends with RequestCast
-- toward the selected target's CURRENT position. It never predicts a lead,
-- never selects what the player cannot see, and never decides a hit: the
-- server validates and resolves every cast (SpellService.onRequestCast).

local Targeting = require(script.Parent.Parent.Config.Targeting)
local SpellTypes = require(script.Parent.Parent.Config.Spells.Types)

local TargetSelect = {}

export type Resolved = {
	spellId: string,
	profile: Targeting.ProfileId,
	rule: string, -- which rule chose it (Override / Ally / Mode / Center / Kind)
	highlight: Targeting.HighlightKind?,
	classes: { [string]: boolean },
	assist: boolean,
	preview: string?,
	follow: boolean, -- Ground: the preview may centre on a target
	context: string?,
	range: number,
	fixture: string?, -- Fixture spells: only fixtures of this kind
	crossing: string?, -- Crossing spells: only crossings of this kind
	healthBelow: number?, -- Police Bind: the target must be at or below this share
	watch: boolean, -- Police spells: the Watch rules
	tracks: boolean, -- the spell itself homes (server-side, chosen at cast time)
}

local function profileFor(spell: SpellTypes.SpellDef): (Targeting.ProfileId?, string)
	local override = Targeting.Overrides[spell.id]
	if override then
		return override.profile, "Override"
	end
	if spell.allyTarget or (spell.kind == "Beam" and spell.heal ~= nil) then
		return "Friendly", "Ally"
	end
	if spell.mode then
		local byMode = Targeting.ByMode[`{spell.kind}.{spell.mode}`]
		if byMode then
			return byMode, "Mode"
		end
	end
	local byCenter = Targeting.ByCenter[spell.kind]
	if byCenter then
		return byCenter[spell.center or ""], "Center"
	end
	return Targeting.ByKind[spell.kind], "Kind"
end

-- The spell's deliberate profile, or nil + the reason when no rule covers it
-- (a config error: tests/Targeting048 fails on it; the client then treats
-- the spell as manual).
function TargetSelect.resolve(spell: SpellTypes.SpellDef): (Resolved?, string?)
	local id, rule = profileFor(spell)
	if not id then
		return nil, `no targeting rule for {spell.id} ({spell.kind}{if spell.mode then "." .. spell.mode else ""})`
	end
	local profile = Targeting.Profiles[id]
	if not profile then
		return nil, `unknown profile {id} for {spell.id}`
	end
	local classes: { [string]: boolean } = {}
	if id == "Environment" then
		local class = Targeting.EnvironmentClass[spell.mode or ""]
		if not class then
			return nil, `no environment class for {spell.id}`
		end
		classes[class] = true
	else
		for _, class in profile.classes do
			classes[class] = true
		end
	end
	local override = Targeting.Overrides[spell.id]
	local follow = profile.preview == "Ground" and not (override and override.follow == false)
	if profile.preview == "Ground" and not follow then
		table.clear(classes) -- ground-only: nothing is selected
	end
	local range = spell.castRange or spell.range or spell.distance or spell.radius or 0
	if spell.kind == "Utility" and spell.range then
		range = spell.range
	end
	return {
		spellId = spell.id,
		profile = id,
		rule = rule,
		highlight = if next(classes) then profile.highlight else nil,
		classes = classes,
		assist = profile.assist and next(classes) ~= nil,
		preview = profile.preview,
		follow = follow,
		context = profile.context,
		range = range,
		fixture = if spell.mode == "Fixture" then spell.fixture else nil,
		crossing = if spell.mode == "Crossing" then spell.crossing else nil,
		healthBelow = spell.healthThreshold,
		watch = spell.kind == "Police",
		tracks = spell.homing ~= nil,
	},
		nil
end

---------------------------------------------------------------------------
-- Eligibility (what the client may select; the server decides every hit)
---------------------------------------------------------------------------

-- Would soft targeting offer this player as a hostile target? Mirrors the
-- server matrix (StateService:CanAttack without crimes): Red fights Red and
-- the Watch, the Watch fights Red, duellists fight each other, a squadmate
-- never. A Ghost is never auto-targeted (that would be an accidental crime,
-- PX06-09); the player can still aim by hand and the server asks first.
function TargetSelect.hostilePlayer(
	myState: string?,
	theirState: string?,
	sameSquad: boolean,
	dueling: boolean
): boolean
	if sameSquad then
		return false
	end
	if dueling then
		return true
	end
	if myState == "Red" then
		return theirState == "Red" or theirState == "Police"
	elseif myState == "Police" then
		return theirState == "Red"
	end
	return false
end

-- Would soft targeting offer this NPC as a hostile target? Legal prey
-- (LegalHunt: camps, habitats, events, bosses) and training dummies always;
-- a building guard or a Watch constable only once you are Red (they are
-- already after you), never for the Watch or a Ghost (a crime, PX06-09).
function TargetSelect.hostileNpc(myState: string?, legalHunt: boolean, guard: boolean, dummy: boolean): boolean
	if dummy or legalHunt then
		return true
	end
	return guard and myState == "Red"
end

export type Info = {
	class: string, -- Player / Npc / Ally / Fixture / Door / Container / Crossing
	alive: boolean,
	concealed: boolean, -- Invisible / Glamour / Hidden / transparent / undiscovered
	protected: boolean?, -- EncounterProtected (can't be hurt)
	hostile: boolean?, -- Player / Npc: hostilePlayer / hostileNpc said yes
	healthShare: number?, -- Health / MaxHealth (Police Bind)
	fixtureKind: string?,
	crossingKind: string?,
	locked: boolean?, -- Door: the building is still locked (Knock)
	solved: boolean?, -- Fixture: its puzzle is already solved / used up
}

-- Returns ok, or false and why (for the invalidation reason).
function TargetSelect.eligible(resolved: Resolved, info: Info): (boolean, string?)
	if not resolved.classes[info.class] then
		return false, "class"
	end
	if info.concealed then
		return false, "concealed"
	end
	if not info.alive then
		return false, "dead"
	end
	if info.protected then
		return false, "protected"
	end
	if info.class == "Player" or info.class == "Npc" then
		if not info.hostile then
			return false, "ineligible"
		end
		if resolved.watch and info.class ~= "Player" then
			return false, "ineligible" -- Bind arrests Red wizards only
		end
		if resolved.healthBelow and (info.healthShare or 1) > resolved.healthBelow then
			return false, "ineligible"
		end
	elseif info.class == "Fixture" then
		if resolved.fixture and info.fixtureKind ~= resolved.fixture then
			return false, "ineligible"
		end
		if info.solved then
			return false, "ineligible"
		end
	elseif info.class == "Crossing" then
		if resolved.crossing and info.crossingKind ~= resolved.crossing then
			return false, "ineligible"
		end
	elseif info.class == "Door" then
		if info.locked == false then
			return false, "ineligible"
		end
	end
	return true, nil
end

---------------------------------------------------------------------------
-- Strength
---------------------------------------------------------------------------

export type Strength = Targeting.Strength

-- Assistance for this device / context / mode. `scale` (0..1, the
-- strength setting) shrinks the bend share. Manual = nothing. PvP is
-- always held under Targeting.PvpCap.
function TargetSelect.strength(device: string, context: string, mode: string, scale: number?): Strength
	if mode == "Manual" then
		return { cone = 0, bend = 0, acquire = 0 }
	end
	local table_ = Targeting.Strengths[device] or Targeting.Strengths.Mouse
	local base = table_[context] or table_.PvE
	local s = math.clamp(if scale and scale == scale then scale else 1, 0, 1)
	local out = { cone = base.cone, bend = base.bend * s, acquire = base.acquire }
	if context == "PvP" then
		out.cone = math.min(out.cone, Targeting.PvpCap.cone)
		out.bend = math.min(out.bend, Targeting.PvpCap.bend)
		out.acquire = math.min(out.acquire, Targeting.PvpCap.acquire)
	end
	return out
end

-- The cone the aim bends inside: the context cone, or the wider lock cone
-- for a locked target; PvP never beyond the PvP cap.
function TargetSelect.aimCone(strength: Strength, locked: boolean, device: string, context: string): number
	local cone = strength.cone
	if locked and cone > 0 then
		cone = math.max(cone, Targeting.LockCone[device] or Targeting.LockCone.Mouse)
	end
	if context == "PvP" then
		cone = math.min(cone, Targeting.PvpCap.cone)
	end
	return cone
end

-- The strength context: a player target is always PvP.
function TargetSelect.contextOf(resolved: Resolved, class: string?): string
	if class == "Player" then
		return "PvP"
	end
	return resolved.context or "PvE"
end

-- The mode in force. The 0.3 touch "AimAssist" switch, when turned off,
-- still means no assistance on touch (the player's earlier choice).
function TargetSelect.modeOf(prefs: { [string]: any }, touch: boolean): string
	local mode = prefs.TargetMode
	if type(mode) ~= "string" or not table.find(Targeting.Modes, mode) then
		mode = "Assisted"
	end
	if touch and prefs.AimAssist == false then
		return "Manual"
	end
	return mode
end

---------------------------------------------------------------------------
-- Selection
---------------------------------------------------------------------------

export type Candidate = {
	id: string,
	class: string,
	angle: number, -- degrees between the aim ray and the target
	distance: number, -- studs from the caster
	visible: boolean, -- on screen and in line of sight (raycast)
	eligible: boolean,
	acquire: number?, -- this target's own acquire cone (a player: the PvP one)
}

export type Opts = {
	range: number,
	acquire: number, -- degrees
	auto: boolean, -- Assisted mode: pick soft targets by itself
}

export type State = {
	current: string?,
	locked: boolean,
	since: number, -- when the current target was chosen
	score: number?,
	hiddenSince: number?, -- when the current target went out of sight
	reason: string?, -- the last drop reason (tests / debugging)
}

function TargetSelect.new(): State
	return { current = nil, locked = false, since = 0, score = nil, hiddenSince = nil, reason = nil }
end

-- Lower is better; nil = not selectable now (outside the cone, out of
-- range, not visible or not eligible).
function TargetSelect.score(candidate: Candidate, opts: Opts): number?
	if not candidate.eligible or not candidate.visible then
		return nil
	end
	local acquire = math.min(candidate.acquire or opts.acquire, opts.acquire)
	if candidate.distance > opts.range or candidate.angle > acquire or acquire <= 0 then
		return nil
	end
	local w = Targeting.Selection.angleWeight
	return (candidate.angle / acquire) * w + (candidate.distance / math.max(opts.range, 1)) * (1 - w)
end

local function find(candidates: { Candidate }, id: string?): Candidate?
	if not id then
		return nil
	end
	for _, candidate in candidates do
		if candidate.id == id then
			return candidate
		end
	end
	return nil
end

-- Is the current target still valid? Reasons: gone (despawned / left the
-- game), dead / concealed / ineligible, range, sight (out of sight longer
-- than the grace time).
function TargetSelect.validity(state: State, candidate: Candidate?, opts: Opts, now: number): (boolean, string?)
	if not candidate then
		return false, "gone"
	end
	if not candidate.eligible then
		return false, "ineligible"
	end
	if candidate.distance > opts.range * Targeting.Selection.rangeMargin then
		return false, "range"
	end
	if not candidate.visible then
		local grace = if state.locked then Targeting.Selection.lockSightGrace else Targeting.Selection.sightGrace
		if state.hiddenSince and now - state.hiddenSince > grace then
			return false, "sight"
		end
	end
	return true, nil
end

local function drop(state: State, reason: string)
	state.current = nil
	state.locked = false
	state.score = nil
	state.hiddenSince = nil
	state.reason = reason
end

local function best(candidates: { Candidate }, opts: Opts, except: string?): (Candidate?, number?)
	local chosen, chosenScore = nil, math.huge
	for _, candidate in candidates do
		if candidate.id ~= except then
			local s = TargetSelect.score(candidate, opts)
			if s and s < chosenScore then
				chosen, chosenScore = candidate, s
			end
		end
	end
	return chosen, if chosen then chosenScore else nil
end

-- One update. Keeps a valid target (locked targets are never replaced by
-- the soft logic); replaces a soft target only after minDwell and only by a
-- clearly better one (switchMargin), so nearby targets don't flicker.
-- Returns the selected id (or nil) and whether it changed.
function TargetSelect.step(state: State, candidates: { Candidate }, now: number, opts: Opts): (string?, boolean)
	local before = state.current
	local current = find(candidates, state.current)
	if state.current then
		if current and not current.visible then
			state.hiddenSince = state.hiddenSince or now
		elseif current then
			state.hiddenSince = nil
		end
		local ok, why = TargetSelect.validity(state, current, opts, now)
		if not ok then
			drop(state, why :: string)
			current = nil
		end
	end
	if state.locked then
		return state.current, state.current ~= before
	end
	if not opts.auto then
		if state.current then
			drop(state, "manual")
		end
		return nil, before ~= nil
	end
	local currentScore = if current then TargetSelect.score(current, opts) else nil
	local candidate, candidateScore = best(candidates, opts, nil)
	if not candidate then
		if state.current and not currentScore and current and current.visible then
			drop(state, "cone") -- aimed away from it: let it go
		end
		return state.current, state.current ~= before
	end
	if not state.current or not current then
		state.current, state.score, state.since, state.hiddenSince = candidate.id, candidateScore, now, nil
		return state.current, state.current ~= before
	end
	if candidate.id == state.current then
		state.score = candidateScore
		return state.current, false
	end
	if currentScore == nil and current.visible then
		-- the old target left the cone: take the new one at once
		state.current, state.score, state.since, state.hiddenSince = candidate.id, candidateScore, now, nil
		return state.current, true
	end
	local dwelt = now - state.since >= Targeting.Selection.minDwell
	local clearly = currentScore == nil or (candidateScore :: number) < currentScore - Targeting.Selection.switchMargin
	if dwelt and clearly then
		state.current, state.score, state.since, state.hiddenSince = candidate.id, candidateScore, now, nil
	end
	return state.current, state.current ~= before
end

-- Lock: the current soft target, or else the best one in reach (a wider
-- cone than the soft one). Returns the locked id or nil.
function TargetSelect.lock(state: State, candidates: { Candidate }, now: number, opts: Opts): string?
	local current = find(candidates, state.current)
	if current and TargetSelect.validity(state, current, opts, now) and current.visible then
		state.locked = true
		return state.current
	end
	local wide = { range = opts.range, acquire = math.max(opts.acquire, 1) * 2, auto = true }
	local candidate, s = best(candidates, wide, nil)
	if not candidate then
		return nil
	end
	state.current, state.score, state.since, state.hiddenSince, state.locked = candidate.id, s, now, nil, true
	return candidate.id
end

-- Lock a specific target (touch tap). Only an eligible, visible one in range.
function TargetSelect.lockOn(state: State, candidate: Candidate, now: number, opts: Opts): boolean
	if not candidate.eligible or not candidate.visible or candidate.distance > opts.range then
		return false
	end
	state.current, state.score, state.since, state.hiddenSince, state.locked = candidate.id, nil, now, nil, true
	return true
end

-- Switch to the next eligible, visible target in range, ordered by angle
-- (direction 1 = the next one further from your aim, -1 = back). The new
-- target is locked. Returns the new id (or the old one when there is no other).
function TargetSelect.switch(
	state: State,
	candidates: { Candidate },
	now: number,
	opts: Opts,
	direction: number
): string?
	local list: { Candidate } = {}
	for _, candidate in candidates do
		if candidate.eligible and candidate.visible and candidate.distance <= opts.range then
			table.insert(list, candidate)
		end
	end
	if #list == 0 then
		return state.current
	end
	table.sort(list, function(a, b)
		if a.angle ~= b.angle then
			return a.angle < b.angle
		end
		return a.id < b.id
	end)
	local at = 0
	for i, candidate in list do
		if candidate.id == state.current then
			at = i
		end
	end
	local nextIndex = ((at - 1 + (if direction < 0 then -1 else 1)) % #list) + 1
	if at == 0 then
		nextIndex = if direction < 0 then #list else 1
	end
	local chosen = list[nextIndex]
	-- an explicit switch is the player's choice: it locks
	state.current, state.score, state.since, state.hiddenSince, state.locked = chosen.id, nil, now, nil, true
	return chosen.id
end

-- Release: drop the target (locked or soft).
function TargetSelect.release(state: State)
	drop(state, "released")
end

---------------------------------------------------------------------------
-- Aim
---------------------------------------------------------------------------

local function angleBetween(a: Vector3, b: Vector3): number
	local dot = math.clamp(a.Unit:Dot(b.Unit), -1, 1)
	return math.deg(math.acos(dot))
end

TargetSelect.angleBetween = angleBetween

-- The assisted aim point: when the target's CURRENT position lies within
-- `cone` degrees of the player's own aim, the aim direction (from `origin`,
-- the cast point) turns `share` of the way toward it (1 = onto it). Outside
-- the cone, or with no target, the player's aim is returned unchanged. No
-- lead prediction: a moving target still has to be led by hand.
-- `eye` (B02 bench fix): where the cone is measured from = the camera, the
-- same view the selection uses. With a third-person camera the angle seen
-- from the hand is larger, so a highlighted target inside the cone could
-- get no bend at all. Omitted = measured from `origin` (as before).
function TargetSelect.bend(
	origin: Vector3,
	aim: Vector3,
	target: Vector3?,
	cone: number,
	share: number,
	eye: Vector3?
): Vector3
	if not target or cone <= 0 or share <= 0 then
		return aim
	end
	local toAim = aim - origin
	local toTarget = target - origin
	if toAim.Magnitude < 0.01 or toTarget.Magnitude < 0.01 then
		return aim
	end
	local from = eye or origin
	local angle = if (aim - from).Magnitude < 0.01 or (target - from).Magnitude < 0.01
		then angleBetween(toAim, toTarget)
		else angleBetween(aim - from, target - from)
	if angle > cone then
		return aim
	end
	local s = math.clamp(share, 0, 1)
	if s >= 1 then
		return target
	end
	local direction = toAim.Unit:Lerp(toTarget.Unit, s)
	if direction.Magnitude < 0.01 then
		return aim
	end
	local length = toAim.Magnitude + (toTarget.Magnitude - toAim.Magnitude) * s
	return origin + direction.Unit * length
end

---------------------------------------------------------------------------
-- Ground placement preview (FA-0.48-02 §4)
---------------------------------------------------------------------------

export type Placement = {
	mode: "Target" | "Free",
	point: Vector3?,
	committed: Vector3?,
	cancelled: boolean,
}

function TargetSelect.newPlacement(hasTarget: boolean): Placement
	return { mode = if hasTarget then "Target" else "Free", point = nil, committed = nil, cancelled = false }
end

-- Clamp a point to `range` studs from `origin`, exactly as the server does
-- (Spells/Context.clampRange), so the preview shows where it lands.
function TargetSelect.clamp(origin: Vector3, point: Vector3, range: number): Vector3
	local offset = point - origin
	if offset.Magnitude > range then
		return origin + offset.Unit * range
	end
	return point
end

-- One preview update. While in Target mode the preview sits on the
-- target's current position as long as the player's aim stays near it;
-- aiming further away (to lead, to place between targets or on the
-- ground) switches to Free for the rest of this placement.
function TargetSelect.place(
	p: Placement,
	origin: Vector3,
	aim: Vector3,
	target: Vector3?,
	range: number,
	radius: number
): Vector3
	if p.committed or p.cancelled then
		return p.point or aim
	end
	local breakDistance = math.max(Targeting.Placement.breakMin, radius * Targeting.Placement.breakShare)
	if p.mode == "Target" then
		local flatGap = if target then Vector3.new(aim.X - target.X, 0, aim.Z - target.Z).Magnitude else math.huge
		if not target or flatGap > breakDistance then
			p.mode = "Free"
		end
	end
	local point = if p.mode == "Target" and target then target else aim
	p.point = TargetSelect.clamp(origin, point, range)
	return p.point :: Vector3
end

-- Commit: freeze the point (the cast goes there; nothing tracks after).
function TargetSelect.commit(p: Placement): Vector3?
	if p.cancelled or not p.point then
		return nil
	end
	p.committed = p.point
	return p.committed
end

function TargetSelect.cancel(p: Placement)
	p.cancelled = true
end

---------------------------------------------------------------------------
-- Look
---------------------------------------------------------------------------

export type Palette = { Ghost: Color3, Red: Color3, Good: Color3, Bad: Color3, Rarity: { [string]: Color3 } }

-- Highlight colour for a kind; with a colour-blind palette the safe colours.
function TargetSelect.colorFor(kind: string, palette: Palette?): Color3
	if palette then
		if kind == "Hostile" then
			return palette.Bad
		elseif kind == "Friendly" then
			return palette.Good
		elseif kind == "Environment" then
			return palette.Ghost
		end
		return palette.Rarity.Mythical or Targeting.Colors.Neutral
	end
	return Targeting.Colors[kind] or Targeting.Colors.Neutral
end

-- The shape glyph for a kind (colour-independent).
function TargetSelect.glyphFor(kind: string): string
	return Targeting.Glyphs[kind] or Targeting.Glyphs.Neutral
end

return table.freeze(TargetSelect)
