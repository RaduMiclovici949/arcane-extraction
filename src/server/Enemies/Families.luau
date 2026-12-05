--!strict
-- 0.47 E01: the action handlers of the 32 bible enemies (Config/Enemies047),
-- one per behavior family, on top of AIService's state machine (AIService
-- owns the guard records, targeting and law rules; it hands each 047 guard's
-- tick to Families.think). Pure rules: Util/EnemyFamilies.
--
-- Every attack is a shaped telegraph (EnemyTelegraph kind "Pattern", drawn by
-- the client EnemyIntentController with the same Shared/Util/SpellPatterns
-- geometry the server hits with), then timed strikes that only hurt players
-- this enemy may attack (AIService isPrey: Red players, or a Ghost hunter who
-- provoked it), then a recovery window (state "Recover", damage taken x
-- Enemies047.Exposed) = the counter window.
--
--   caster     keeps a kiting band, casts its pattern, stands exposed
--   guardian   holds its post (guard radius), front arc shielded, sweeps, exposed
--   skirmisher closes in, strikes, falls back (exposed while it retreats)
--   ambusher   hidden (faint, no name) until an eligible target is close, then tells
--   hunter     a tracking line follows the target, locks, then the lunge
--   pack       one member attacks at a time (howl), the rest circle; separated
--              members bite weaker; any member's hunter is the pack's
--   fleer      (OB-E-29) runs from the nearest player, marks its next perch and
--              bolts there; a player on the marked catch area when it lands
--              catches it (the recovery window)
--
-- OB-E-29: the 32 inherited catalog enemies (H.E1..A.E8) keep their
-- Config/Guards type (stats) and run here too with flag Enemies047, through
-- their own binding (Enemies047.CatalogById[AuthoredEnemyId]): family, shaped
-- tell, counter. Pattern extras: tether posts (hittable ones break their
-- links: "Severed!"), a status on hit, a guardian plate shift (shield arc).
--
-- Out of combat: patrol three route anchors (2 s dwell) with the Navigator,
-- investigate noises, never chase past the leash; walking home is safe and
-- visible ("Leash"), and arriving home is a full reset (health, shield,
-- uncommitted contribution; settled claims are never touched).
-- Rare variants (Enemies047.Elites, only the enemy's listed ones) roll on spawn.
--
-- 0.49 F7 / F19 (tests/Enemies049.spec.luau): the walk home (and its full
-- reset) starts only after a target stayed out of reach for
-- EnemyBehavior.Commit.targetGrace (a target may stand leashMargin studs past
-- the leash); every movement goal stays inside the leash, so kiting, retreats
-- and lunges never carry it out; a hit from a prey player inside the leash
-- while it walks home turns it back into the fight. F14: the rare variant's
-- tell is a fact (EliteProfile) the client shows only while it attacks.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage.Shared
local Enemies047 = require(Shared.Config.Enemies047)
local MapTags = require(Shared.Util.MapTags)
local SpellPatterns = require(Shared.Util.SpellPatterns)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Rules = require(script.Parent.Parent.Util.EnemyFamilies)
local EnemyTactics = require(script.Parent.Parent.Util.EnemyTactics)
local Navigator = require(script.Parent.Navigator)

local EnemyTelegraph = Net.get("EnemyTelegraph")

export type Api = {
	isPrey: (guard: any, player: Player) -> boolean,
	targetRoot: (player: Player) -> (BasePart?, Humanoid?),
	canSee: (guard: any, player: Player, root: BasePart) -> boolean,
	setState: (guard: any, state: string) -> (),
	acquire: (guard: any, position: Vector3, range: number?) -> (),
	provoked: (guard: any, player: Player) -> boolean,
	observed: (player: Player, guard: any) -> (),
	combat: any,
	status: any, -- StatusService (pattern `status`)
}

export type Pack = { members: { any } }

export type Fam = {
	enemy: Enemies047.Enemy,
	family: Enemies047.Family,
	elite: string?,
	mods: Rules.Mods,
	walkSpeed: number,
	phase: Rules.Phase,
	phaseUntil: number,
	nextAttack: number,
	lastAttack: number,
	seq: number, -- bumps cancel pending strikes (interrupt, reset, death)
	route: { Vector3 },
	turn: number,
	patrol: Rules.PatrolState,
	nav: Navigator.Nav,
	navigating: boolean,
	shieldOpenUntil: number,
	nextPulse: number,
	pack: Pack?,
	retreatTo: Vector3?,
}

local Families = {}

local api: Api
local rng = Random.new()

function Families.init(a: Api)
	api = a
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function famOf(guard: any): Fam
	return guard.fam :: Fam
end

local function stopNav(fam: Fam)
	if fam.navigating then
		fam.navigating = false
		Navigator.stop(fam.nav)
	end
end

-- 0.49 F7: every goal stays inside the leash (drifting out walked it home
-- to a full reset mid-fight).
local function walk(guard: any, destination: Vector3)
	local fam = famOf(guard)
	stopNav(fam)
	guard.humanoid:MoveTo(EnemyTactics.clampToLeash(guard.post, destination, guard.leash))
end

-- Turn to face a point (its front arc / attack frame follow the target).
local function face(guard: any, at: Vector3)
	local position = guard.root.Position
	local look = flat(at - position)
	if look.Magnitude > 0.01 then
		guard.root.CFrame = CFrame.lookAt(position, position + look)
	end
end

local function travel(guard: any, destination: Vector3)
	local fam = famOf(guard)
	fam.navigating = true
	Navigator.go(fam.nav, destination)
end

-- Studio test hook: Workspace attribute Enemy047Elite = "GDE.Elite.<x>"
-- forces that rare variant (only where the enemy lists it). Never live.
local function forcedElite(): string?
	if not RunService:IsStudio() then
		return nil
	end
	local forced = workspace:GetAttribute("Enemy047Elite")
	return if typeof(forced) == "string" then forced else nil
end

---------------------------------------------------------------------------
-- Looks
---------------------------------------------------------------------------

local function setHidden(guard: any, hidden: boolean)
	for _, part in guard.model:GetDescendants() do
		if part:IsA("BasePart") and part ~= guard.root then
			part.Transparency = if hidden then 0.85 else 0
		elseif part:IsA("BillboardGui") or part:IsA("Highlight") then
			part.Enabled = not hidden
		end
	end
	-- 0.49 F14: the client's overhead stack hides itself on "Hidden" (Roblox's
	-- own name stays off: AIService:Spawn)
	guard.model:SetAttribute("Hidden", hidden)
end

-- The rare variant's visible telegraph: an outline in its color; Ancient
-- turns to aged stone. 0.49 F14: its tell + counter are no longer a second
-- always-on board; the client shows them in the enemy's one overhead stack
-- (from the EliteProfile attribute) while it attacks or stands exposed.
local function eliteLook(guard: any, elite: Enemies047.Elite)
	local highlight = Instance.new("Highlight")
	highlight.Name = "EliteTell"
	highlight.OutlineColor = elite.color
	highlight.FillColor = elite.color
	highlight.FillTransparency = if elite.key == "Warded" then 0.55 else 1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = guard.model
	if elite.key == "Ancient" then
		for _, part in guard.model:GetDescendants() do
			if part:IsA("BasePart") and part ~= guard.root then
				part.Material = Enum.Material.Slate
				part.Color = elite.color
			end
		end
	end
end

-- Warded: the fill shows while the shield is closed.
local function shieldLook(guard: any, open: boolean)
	local highlight = guard.model:FindFirstChild("EliteTell")
	if highlight and highlight:IsA("Highlight") then
		highlight.FillTransparency = if open then 1 else 0.55
	end
	guard.model:SetAttribute("Shielded", not open)
end

---------------------------------------------------------------------------
-- Spawn / reset
---------------------------------------------------------------------------

-- Turns a freshly spawned guard of a 047 type into a family enemy; with a
-- catalog binding (OB-E-29), a catalog enemy of its own Config/Guards type.
function Families.attach(guard: any, pack: Pack?, binding: Enemies047.Binding?)
	local enemy = if binding
		then Rules.catalogEnemy(binding, guard.def)
		else assert(Enemies047.ById[guard.typeName], "not a 047 enemy")
	local family = Enemies047.Families[enemy.family]
	local elite = Rules.rollElite(rng, enemy.rare, Enemies047.EliteChance, forcedElite())
	local mods = Rules.eliteMods(elite)
	local now = os.clock()
	local fam: Fam = {
		enemy = enemy,
		family = family,
		elite = elite,
		mods = mods,
		walkSpeed = (enemy.walkSpeed or family.walkSpeed) * mods.speed,
		phase = if family.hidden then "Hidden" else "Patrol",
		phaseUntil = 0,
		nextAttack = 0,
		lastAttack = -math.huge,
		seq = 0,
		turn = rng:NextNumber(0, 360),
		route = {},
		patrol = { index = 1 },
		nav = Navigator.new(guard.humanoid, guard.root),
		navigating = false,
		shieldOpenUntil = 0,
		nextPulse = now + Enemies047.ResonantPulse.every,
		pack = pack,
	}
	fam.route = Rules.route(guard.post, Enemies047.Patrol.radius, fam.turn)
	guard.fam = fam
	local humanoid = guard.humanoid :: Humanoid
	humanoid.MaxHealth = math.floor(enemy.stats.hp * mods.hp + 0.5)
	humanoid.Health = humanoid.MaxHealth
	humanoid.WalkSpeed = fam.walkSpeed
	guard.model:SetAttribute("Family", enemy.family)
	if binding then
		guard.model:SetAttribute("BehaviorBinding", binding.id)
	end
	if elite then
		local def = Enemies047.EliteById[elite]
		guard.model:SetAttribute("EliteProfile", elite)
		humanoid.DisplayName =
			Text.format("AI.Enemy047EliteName", { profile = Text.get(`AI.Enemy047Elite.{def.key}`), name = enemy.name })
		eliteLook(guard, def)
		if def.key == "Warded" then
			shieldLook(guard, false)
		end
	end
	if pack then
		for i = #pack.members, 1, -1 do
			local member = pack.members[i]
			if member.humanoid.Health <= 0 or not member.model.Parent then
				table.remove(pack.members, i) -- a fallen member's slot respawned
			end
		end
		table.insert(pack.members, guard)
	end
	if family.hidden then
		task.defer(setHidden, guard, true) -- after AIService added the tell board
	end
end

local function reset(guard: any)
	local fam = famOf(guard)
	fam.seq += 1
	Rules.reset(guard.ledger)
	guard.target = nil
	guard.lostSince = nil
	guard.inRange = false
	guard.provokers = nil
	guard.diversion = nil
	api.combat:Heal(guard.humanoid, guard.humanoid.MaxHealth)
	fam.shieldOpenUntil = 0
	if fam.elite and Enemies047.EliteById[fam.elite].key == "Warded" then
		shieldLook(guard, false)
	end
	if fam.family.hidden then
		-- an ambusher relocates to its next route anchor and hides again
		fam.patrol = { index = fam.patrol.index % #fam.route + 1 }
		fam.phase = "Hidden"
		setHidden(guard, true)
	else
		fam.phase = "Patrol"
	end
end

local function startReturn(guard: any)
	local fam = famOf(guard)
	fam.seq += 1
	fam.phase = "Return"
	guard.target = nil
	guard.lostSince = nil
	guard.inRange = false
	guard.humanoid.WalkSpeed = fam.walkSpeed
	api.setState(guard, "Leash")
end

---------------------------------------------------------------------------
-- Attacks
---------------------------------------------------------------------------

local function packMates(guard: any): { any }
	local fam = famOf(guard)
	local mates = {}
	if fam.pack then
		for _, other in fam.pack.members do
			if other ~= guard and other.humanoid.Health > 0 and other.model.Parent then
				table.insert(mates, other)
			end
		end
	end
	return mates
end

-- One strike: every prey player inside the shape (and seen, for sight
-- strikes) takes the damage, capped per attack.
local function strike(
	guard: any,
	frame: CFrame,
	shape: Enemies047.Strike,
	damage: number,
	sight: boolean?,
	dealt: { [Player]: number }
)
	local cap = guard.def.damage * Enemies047.AttackCap
	local status = famOf(guard).enemy.pattern.status
	for _, player in Players:GetPlayers() do
		if api.isPrey(guard, player) then
			local root, humanoid = api.targetRoot(player)
			if
				root
				and humanoid
				and SpellPatterns.contains(shape :: any, frame, root.Position)
				and (not sight or api.canSee(guard, player, root))
			then
				if status and api.status then
					api.status:Apply(humanoid, status.id, { duration = status.duration, magnitude = status.magnitude })
				end
				local already = dealt[player] or 0
				local amount = SpellPatterns.capped(damage, already, cap)
				if amount > 0 then
					dealt[player] = already + amount
					api.combat:ApplyDamage(humanoid, {
						amount = amount,
						provoked = api.provoked(guard, player),
						cause = guard.def.displayName,
					})
				end
			end
		end
	end
end

local function observe(guard: any)
	local at = guard.root.Position
	for _, player in Players:GetPlayers() do
		local root = api.targetRoot(player)
		if root and (root.Position - at).Magnitude <= Enemies047.ObserveRadius then
			api.observed(player, guard)
		end
	end
end

local function telegraph(guard: any, frame: CFrame, plan: Rules.Plan, windup: number, label: string?)
	local strikes = {}
	for _, s in plan.strikes do
		local copy = table.clone(s) :: any
		copy.at = windup + s.at
		table.insert(strikes, copy)
	end
	EnemyTelegraph:FireAllClients({
		kind = "Pattern",
		position = frame.Position,
		frame = frame,
		strikes = strikes,
		safe = plan.safe,
		decoys = plan.decoys,
		duration = windup + Rules.span(plan.strikes),
		label = label,
		model = guard.model,
	})
end

local function flash(at: Vector3, label: string)
	EnemyTelegraph:FireAllClients({ kind = "Combo", label = label, position = at, radius = 3, duration = 1.2 })
end

---------------------------------------------------------------------------
-- Tether posts (OB-E-29: pattern `tether`)
---------------------------------------------------------------------------

type MarkEntry = { guard: any, seq: number, links: { number }, severed: { [number]: boolean }, total: number }
local marks: { [Humanoid]: MarkEntry } = {}
local markFolder: Folder? = nil

-- One post at `at` for `seconds`. A post holding links is a hit box any
-- player may break (LegalHunt: never a crime); a plain post cannot be hit.
local function placeMark(at: Vector3, entry: MarkEntry?, seconds: number)
	local folder = markFolder
	if not folder or not folder.Parent then
		local made = Instance.new("Folder")
		made.Name = "EnemyTethers"
		made.Parent = workspace
		folder = made
		markFolder = made
	end
	local t = Enemies047.Tether
	local model = Instance.new("Model")
	model.Name = "TetherPost"
	local part = Instance.new("Part")
	part.Name = "HumanoidRootPart"
	part.Size = t.size
	part.CFrame = CFrame.new(at + Vector3.new(0, t.size.Y / 2 - 1, 0))
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Material = Enum.Material.Neon
	part.Color = t.color
	part.Parent = model
	model.PrimaryPart = part
	if entry then
		local humanoid = Instance.new("Humanoid")
		humanoid.MaxHealth = t.health
		humanoid.Health = t.health
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.Parent = model
		model:SetAttribute("LegalHunt", true)
		model:SetAttribute("TetherPost", true)
		marks[humanoid] = entry
		CollectionService:AddTag(model, MapTags.Npc) -- spells can hit it
		model.Destroying:Connect(function()
			marks[humanoid] = nil
		end)
	end
	model.Parent = folder
	task.delay(seconds, function()
		model:Destroy()
	end)
end

-- Moves the enemy along its attack (dash / leap) at a burst of speed.
local function lunge(guard: any, destination: Vector3)
	local fam = famOf(guard)
	local distance = (flat(destination) - flat(guard.root.Position)).Magnitude
	local speed = math.max(fam.walkSpeed * 3, 40)
	guard.humanoid.WalkSpeed = speed
	walk(guard, destination)
	task.delay(math.min(distance / speed + 0.1, 1.5), function()
		if guard.humanoid.Parent then
			guard.humanoid.WalkSpeed = fam.walkSpeed
		end
	end)
end

local function enterRecover(guard: any, player: Player?, seconds: number)
	local fam = famOf(guard)
	local now = os.clock()
	fam.phase = "Recover"
	fam.phaseUntil = now + seconds
	api.setState(guard, "Recover")
	local elite = fam.elite and Enemies047.EliteById[fam.elite]
	if elite and elite.key == "Warded" then
		fam.shieldOpenUntil = now + Enemies047.WardedOpen -- the shield opens after its attack
		shieldLook(guard, true)
		flash(guard.root.Position, Text.get("AI.Enemy047ShieldOpen"))
	elseif elite and elite.key == "Roving" then
		fam.turn += Enemies047.RovingTurn -- a new marked route after each attack
		fam.route = Rules.route(guard.post, Enemies047.Patrol.radius, fam.turn)
	end
	fam.retreatTo = nil
	local target = player and api.targetRoot(player)
	if fam.family.retreat and target then
		fam.retreatTo = Rules.retreatPoint(guard.root.Position, target.Position, fam.family.retreat)
	end
end

-- The attack itself: tell (the shaped marker for the windup), strikes, recovery.
local function attack(guard: any, player: Player, aim: Vector3, now: number)
	local fam = famOf(guard)
	local enemy = fam.enemy
	fam.nextAttack = now + enemy.stats.cooldown
	fam.lastAttack = now
	fam.seq += 1
	local seq = fam.seq
	local plan = Rules.resolve(enemy.pattern, rng)
	local position = guard.root.Position
	local facing = flat(aim - position)
	local frame = if plan.anchor == "Target"
		then SpellPatterns.frame(Vector3.new(aim.X, position.Y, aim.Z), facing)
		else SpellPatterns.frame(position, facing)
	local windup = enemy.stats.telegraph * fam.mods.windup
	local damage = enemy.stats.damage * fam.mods.damage
	local label = if plan.label then Text.get(`AI.Enemy047Symbol.{plan.label}`) else nil
	if enemy.family == "pack" then
		local mates = {}
		for _, mate in packMates(guard) do
			table.insert(mates, mate.root.Position)
		end
		if Rules.separated(position, mates, fam.family.separation or 0) then
			damage *= fam.family.alone or 1
			label = Text.get("AI.Enemy047Alone")
		else
			label = Text.get("AI.Enemy047Howl")
		end
	end
	fam.phase = "Tell"
	stopNav(fam)
	guard.humanoid:MoveTo(position)
	face(guard, aim)
	api.setState(guard, "Telegraph")
	telegraph(guard, frame, plan, windup, label)
	observe(guard)
	local dealt: { [Player]: number } = {}
	local move = if enemy.pattern.dash or enemy.pattern.leap
		then Rules.moveStrike(plan.strikes, enemy.pattern.leap == true)
		else nil
	if move then
		-- dash along its first Line / leap onto its first Circle as that strike lands
		local offset = move.offset or { 0, 0 }
		local start = Vector3.new(offset[1], 0, -offset[2])
		local destination = if move.shape == "Circle"
			then frame:PointToWorldSpace(start)
			else frame:PointToWorldSpace(
				start + Rules.turned(Vector3.new(0, 0, -1), move.angle or 0) * (move.length or 0)
			)
		task.delay(windup + move.at, function()
			if fam.seq == seq and guard.humanoid.Health > 0 then
				lunge(guard, destination)
			end
		end)
	end
	local severed: { [number]: boolean } = {}
	local life = windup + Rules.span(plan.strikes) + 0.1
	for _, mark in plan.marks do
		local at = frame:PointToWorldSpace(Vector3.new(mark.offset[1], 0, -mark.offset[2]))
		local entry: MarkEntry? = if #mark.links > 0
			then { guard = guard, seq = seq, links = mark.links, severed = severed, total = plan.links }
			else nil
		placeMark(at, entry, life)
	end
	for _, s in plan.strikes do
		task.delay(windup + s.at, function()
			if s.link and severed[s.link] then
				return -- its post was broken
			end
			if fam.seq == seq and guard.humanoid.Health > 0 and guard.model.Parent then
				strike(guard, frame, s, damage, enemy.pattern.sight, dealt)
			end
		end)
	end
	task.delay(windup + Rules.span(plan.strikes) + 0.05, function()
		if fam.seq == seq and guard.humanoid.Health > 0 and fam.phase == "Tell" then
			enterRecover(guard, player, (enemy.pattern.recover or fam.family.recover) * fam.mods.recover)
		end
	end)
end

-- Hunter: the line follows the target for `track` seconds (faint marker
-- updates), then locks into the real attack.
local function hunt(guard: any, player: Player, target: BasePart, now: number)
	local fam = famOf(guard)
	local track = fam.enemy.pattern.track or 0
	if track <= 0 then
		attack(guard, player, target.Position, now)
		return
	end
	fam.nextAttack = now + fam.enemy.stats.cooldown
	fam.seq += 1
	local seq = fam.seq
	fam.phase = "Tell"
	stopNav(fam)
	api.setState(guard, "Telegraph")
	guard.model:SetAttribute("Tracking", true)
	observe(guard)
	task.spawn(function()
		local step = fam.family.trackStep or 0.3
		local started = os.clock()
		local aim: Vector3? = nil
		while os.clock() - started < track do
			if fam.seq ~= seq or guard.humanoid.Health <= 0 then
				guard.model:SetAttribute("Tracking", nil)
				return
			end
			local root = api.targetRoot(player)
			if root then
				aim = root.Position
				local position = guard.root.Position
				guard.humanoid:MoveTo(position)
				local first = fam.enemy.pattern.strikes and fam.enemy.pattern.strikes[1]
				if first then
					local frame = SpellPatterns.frame(position, flat(root.Position - position))
					EnemyTelegraph:FireAllClients({
						kind = "Pattern",
						position = position,
						frame = frame,
						strikes = { { shape = first.shape, width = first.width, length = first.length, at = step } },
						duration = step,
						model = guard.model,
					})
				end
			end
			task.wait(step)
		end
		guard.model:SetAttribute("Tracking", nil)
		if fam.seq ~= seq or guard.humanoid.Health <= 0 or not aim then
			return
		end
		attack(guard, player, aim, os.clock())
	end)
end

-- Resonant: one warned pulse around itself every few seconds of a fight.
local function pulse(guard: any, now: number)
	local fam = famOf(guard)
	local p = Enemies047.ResonantPulse
	fam.nextPulse = now + p.every
	local frame = SpellPatterns.frame(guard.root.Position, guard.root.CFrame.LookVector)
	local ring: Enemies047.Strike = { shape = "Circle", radius = p.radius, at = 0 }
	telegraph(
		guard,
		frame,
		{ anchor = "Self", strikes = { ring }, safe = {}, decoys = {}, marks = {}, links = 0 },
		p.windup,
		Text.get("AI.Enemy047Pulse")
	)
	local dealt = {}
	task.delay(p.windup, function()
		if guard.humanoid.Health > 0 and guard.model.Parent then
			strike(guard, frame, ring, guard.def.damage * fam.mods.damage * p.damage, false, dealt)
		end
	end)
end

-- Fleer (OB-E-29): the tell marks its next perch (where it lands) and the
-- catch area; it bolts there; a player on the catch area as it lands catches
-- it (recovery = the counter window), else it keeps fleeing.
local function bolt(guard: any, threat: BasePart, now: number)
	local fam = famOf(guard)
	local enemy = fam.enemy
	local pattern = enemy.pattern
	fam.nextAttack = now + enemy.stats.cooldown
	fam.lastAttack = now
	fam.seq += 1
	local seq = fam.seq
	guard.side = -guard.side -- its turns alternate sides
	local position = guard.root.Position
	local frame =
		SpellPatterns.frame(position, Rules.perchFacing(position, threat.Position, pattern.turn or 0, guard.side))
	local plan = Rules.resolve(pattern, rng)
	local windup = enemy.stats.telegraph * fam.mods.windup
	fam.phase = "Tell"
	stopNav(fam)
	guard.humanoid:MoveTo(position)
	api.setState(guard, "Telegraph")
	telegraph(guard, frame, plan, windup, nil)
	observe(guard)
	local dealt: { [Player]: number } = {}
	task.delay(windup, function()
		if fam.seq == seq and guard.humanoid.Health > 0 then
			lunge(guard, frame:PointToWorldSpace(Vector3.new(0, 0, -(pattern.perch or 0))))
		end
	end)
	for _, s in plan.strikes do
		task.delay(windup + s.at, function()
			if fam.seq == seq and guard.humanoid.Health > 0 and guard.model.Parent then
				strike(guard, frame, s, enemy.stats.damage * fam.mods.damage, pattern.sight, dealt)
			end
		end)
	end
	task.delay(windup + math.max(Rules.span(plan.strikes), Enemies047.FleerFlight) + 0.05, function()
		if fam.seq ~= seq or guard.humanoid.Health <= 0 or fam.phase ~= "Tell" then
			return
		end
		local points: { Vector3 } = {}
		for _, player in Players:GetPlayers() do
			local root, humanoid = api.targetRoot(player)
			if root and humanoid and humanoid.Health > 0 then
				table.insert(points, root.Position)
			end
		end
		if pattern.catch and Rules.caught(plan.safe, frame, points) then
			flash(guard.root.Position, Text.get("AI.Enemy047Caught"))
			enterRecover(guard, nil, pattern.recover or fam.family.recover)
		else
			fam.phase = "Engage"
		end
	end)
end

---------------------------------------------------------------------------
-- Family handlers (each its own movement + when it attacks)
---------------------------------------------------------------------------

type Ctx = { guard: any, player: Player, root: BasePart, distance: number, now: number }

local function ready(fam: Fam, ctx: Ctx): boolean
	return ctx.now >= fam.nextAttack and ctx.distance <= fam.family.range
end

Families.Handlers = {
	caster = function(fam: Fam, ctx: Ctx)
		local guard, position = ctx.guard, ctx.guard.root.Position
		local move = EnemyTactics.rangedMove(ctx.distance, fam.family.range, true)
		if move == "Back" then
			walk(guard, Rules.retreatPoint(position, ctx.root.Position, 10))
		elseif move == "Forward" then
			walk(guard, ctx.root.Position)
		elseif move == "Strafe" then
			walk(guard, EnemyTactics.strafePoint(position, ctx.root.Position, guard.side, 8))
		end
		if ready(fam, ctx) and api.canSee(guard, ctx.player, ctx.root) then
			guard.side = -guard.side
			attack(guard, ctx.player, ctx.root.Position, ctx.now)
		end
	end,
	guardian = function(fam: Fam, ctx: Ctx)
		local guard = ctx.guard
		if ctx.distance > fam.family.range * 0.8 then
			walk(guard, Rules.guardPoint(guard.post, ctx.root.Position, fam.family.guardRadius or 0))
		else
			walk(guard, guard.root.Position)
			face(guard, ctx.root.Position) -- its shielded front toward the threat
		end
		if ready(fam, ctx) then
			attack(guard, ctx.player, ctx.root.Position, ctx.now)
		end
	end,
	skirmisher = function(fam: Fam, ctx: Ctx)
		local guard = ctx.guard
		walk(guard, if ctx.distance > fam.family.range * 0.7 then ctx.root.Position else guard.root.Position)
		if ready(fam, ctx) then
			attack(guard, ctx.player, ctx.root.Position, ctx.now)
		end
	end,
	ambusher = function(fam: Fam, ctx: Ctx)
		local guard = ctx.guard
		walk(guard, if ctx.distance > fam.family.range * 0.6 then ctx.root.Position else guard.root.Position)
		if ready(fam, ctx) then
			attack(guard, ctx.player, ctx.root.Position, ctx.now)
		end
	end,
	hunter = function(fam: Fam, ctx: Ctx)
		local guard = ctx.guard
		walk(guard, if ctx.distance > fam.family.range * 0.8 then ctx.root.Position else guard.root.Position)
		if ready(fam, ctx) then
			hunt(guard, ctx.player, ctx.root, ctx.now)
		end
	end,
	pack = function(fam: Fam, ctx: Ctx)
		local guard = ctx.guard
		-- same member order for every member, so they agree whose turn it is
		local members: { Rules.Member } = {}
		local busy = false -- a mate telegraphing or recovering holds the turn
		for _, member in (if fam.pack then fam.pack.members else { guard }) :: { any } do
			local memberFam = famOf(member)
			local alive = member.humanoid.Health > 0 and member.model.Parent ~= nil
			table.insert(members, { key = member, alive = alive, lastAttack = memberFam.lastAttack })
			if member ~= guard and alive then
				busy = busy or memberFam.phase == "Tell" or memberFam.phase == "Recover"
				if member.target == nil and memberFam.phase ~= "Return" then
					member.target = ctx.player -- the pack hunts together
				end
			end
		end
		if not busy and Rules.packToken(members) == guard then
			walk(guard, if ctx.distance > fam.family.range * 0.7 then ctx.root.Position else guard.root.Position)
			if ready(fam, ctx) then
				attack(guard, ctx.player, ctx.root.Position, ctx.now)
			end
		else
			-- wait your turn: circle the target at a distance
			local here = guard.root.Position
			local away = flat(here - ctx.root.Position)
			local ring = ctx.root.Position
				+ (if away.Magnitude > 0.01 then away.Unit else Vector3.xAxis) * (fam.family.circle or 10)
			walk(guard, EnemyTactics.strafePoint(ring, ctx.root.Position, guard.side, 6))
		end
	end,
	fleer = function(fam: Fam, ctx: Ctx)
		local guard = ctx.guard
		-- keep running from the nearest player; bolt to a marked perch when ready
		walk(guard, Rules.retreatPoint(guard.root.Position, ctx.root.Position, 20))
		if ready(fam, ctx) then
			bolt(guard, ctx.root, ctx.now)
		end
	end,
} :: { [string]: (Fam, Ctx) -> () }

---------------------------------------------------------------------------
-- The tick
---------------------------------------------------------------------------

function Families.think(guard: any, now: number)
	local fam = famOf(guard)
	local position = guard.root.Position
	if fam.phase == "Tell" then
		api.setState(guard, "Telegraph")
		return
	end
	if fam.phase == "Recover" then
		if now < fam.phaseUntil then
			api.setState(guard, "Recover")
			if fam.retreatTo then
				walk(guard, fam.retreatTo)
			else
				walk(guard, position)
			end
			return
		end
		fam.phase = "Engage"
	end
	if fam.shieldOpenUntil > 0 and now >= fam.shieldOpenUntil then
		fam.shieldOpenUntil = 0
		shieldLook(guard, false)
	end
	if fam.phase == "Return" then
		api.setState(guard, "Leash")
		travel(guard, guard.post)
		if (flat(position) - flat(guard.post)).Magnitude <= Enemies047.Patrol.arrive then
			reset(guard)
		end
		return
	end

	if fam.family.flees then
		-- a fleer runs from any player in sight (like the Config/Guards flees rule)
		local threat: Player? = nil
		local threatRoot: BasePart? = nil
		local best = guard.def.aggroRange
		for _, player in Players:GetPlayers() do
			local root, humanoid = api.targetRoot(player)
			if root and humanoid and humanoid.Health > 0 then
				local distance = (flat(root.Position) - flat(position)).Magnitude
				if distance < best then
					threat, threatRoot, best = player, root, distance
				end
			end
		end
		if threat and threatRoot then
			fam.phase = "Engage"
			api.setState(guard, "Flee")
			Families.Handlers.fleer(
				fam,
				{ guard = guard, player = threat, root = threatRoot, distance = best, now = now }
			)
			return
		end
	end

	-- the current target stays only while it is valid and inside the leash.
	-- 0.49 F7 / F19: death, hiding, leaving or the law drop it at once; out of
	-- reach (it past leash + slack, or the target past leash + leashMargin)
	-- starts the walk home only after Commit.targetGrace
	local target = guard.target
	if target then
		local root = api.targetRoot(target)
		if not root or target.Parent ~= Players or not api.isPrey(guard, target) then
			guard.target = nil
			guard.lostSince = nil
		else
			local outside = Rules.outOfLeash(guard.post, position, nil, guard.leash)
				or EnemyTactics.pastLeash(guard.post, root.Position, guard.leash)
			local keep, since = EnemyTactics.holdTarget(outside, guard.lostSince, now)
			guard.lostSince = since
			if not keep then
				startReturn(guard)
				return
			end
		end
	elseif Rules.outOfLeash(guard.post, position, nil, guard.leash) then
		startReturn(guard)
		return
	end
	if not guard.target then
		-- sight range, line of sight, leash, law rules (hidden: only its reveal range)
		api.acquire(guard, position, if fam.phase == "Hidden" then fam.family.aggro else nil)
	end

	if fam.phase == "Hidden" then
		local seen = guard.target and api.targetRoot(guard.target)
		if seen and (flat(seen.Position) - flat(position)).Magnitude > fam.family.aggro then
			guard.target = nil -- an ambusher reveals itself only up close (its family's range)
		end
		if not guard.target then
			api.setState(guard, "Idle")
			local spot = fam.route[math.clamp(fam.patrol.index, 1, #fam.route)]
			if (flat(position) - flat(spot)).Magnitude > Enemies047.Patrol.arrive then
				travel(guard, spot)
			end
			return
		end
		setHidden(guard, false) -- revealed by its tell
		fam.phase = "Engage"
		fam.nextAttack = 0
	end

	local player = guard.target
	if player then
		local root = api.targetRoot(player)
		if root then
			if fam.phase == "Patrol" then
				fam.phase = "Engage"
			end
			if fam.elite == "GDE.Elite.Resonant" and now >= fam.nextPulse then
				pulse(guard, now)
			end
			local distance = (flat(root.Position) - flat(position)).Magnitude
			-- 0.49 F19: "Fighting" holds until the target is rangeExit x away
			guard.inRange = EnemyTactics.inRange(guard.inRange == true, distance, fam.family.range)
			api.setState(guard, Rules.state({ phase = fam.phase, hasTarget = true, inRange = guard.inRange }))
			local handler = (Families.Handlers :: any)[fam.enemy.family]
			handler(fam, { guard = guard, player = player, root = root, distance = distance, now = now })
			return
		end
	end

	-- no target: investigate a noise, else patrol
	if fam.phase == "Engage" then
		fam.phase = "Patrol"
	end
	if guard.diversion and guard.diversionEndsAt and now < guard.diversionEndsAt then
		api.setState(guard, "Investigate")
		travel(guard, guard.diversion)
		return
	end
	local goal, nextPatrol =
		Rules.patrol(fam.patrol, position, fam.route, now, Enemies047.Patrol.dwell, Enemies047.Patrol.arrive)
	fam.patrol = nextPatrol
	api.setState(guard, "Patrol")
	if nextPatrol.dwellUntil then
		stopNav(fam)
	else
		travel(guard, goal)
	end
end

---------------------------------------------------------------------------
-- Hooks from AIService
---------------------------------------------------------------------------

-- Damage taken multiplier (CombatService incoming modifier).
function Families.damageFactor(guard: any, info: any): number
	local fam = famOf(guard)
	local elite = fam.elite and Enemies047.EliteById[fam.elite]
	local frontal = false
	local source = info.source
	-- OB-E-29 plate shift: during the tell and the recovery the guarded arc turns
	local arc = fam.enemy.pattern.shield
	if fam.family.frontal and typeof(source) == "Instance" and source:IsA("Player") then
		local root = api.targetRoot(source)
		if root then
			local look = guard.root.CFrame.LookVector
			if arc and (fam.phase == "Tell" or fam.phase == "Recover") then
				look = Rules.turned(look, arc)
			end
			frontal = Rules.frontal(guard.root.Position, look, root.Position)
		end
	end
	return Rules.damageFactor({
		phase = fam.phase,
		shielded = elite ~= nil and elite.key == "Warded" and os.clock() >= fam.shieldOpenUntil,
		frontal = frontal,
		frontalFactor = fam.family.frontal,
		holdShield = arc ~= nil,
	})
end

-- After damage landed: reveal a hidden ambusher, interrupt a tell; 0.49 F7:
-- a hit from a prey player inside the leash turns a homeward enemy back into
-- the fight (it no longer walks home to a full reset while being fought).
function Families.onDamaged(guard: any, info: any)
	local fam = famOf(guard)
	local source = info.source
	if fam.phase == "Return" then
		if typeof(source) == "Instance" and source:IsA("Player") and api.isPrey(guard, source) then
			local root = api.targetRoot(source)
			if root and (flat(root.Position) - flat(guard.post)).Magnitude <= guard.leash then
				fam.phase = "Engage"
				guard.target = source
				guard.lostSince = nil
				api.setState(guard, "Chase")
			end
		end
		return
	end
	if fam.phase == "Hidden" then
		setHidden(guard, false)
		fam.phase = "Engage"
		return
	end
	if
		fam.phase == "Tell"
		and fam.enemy.pattern.interruptible
		and Rules.interrupts(info.healthLost or 0, guard.humanoid.MaxHealth, fam.family.interruptPct)
	then
		fam.seq += 1 -- the pending strikes never land
		guard.model:SetAttribute("Tracking", nil)
		flash(guard.root.Position, Text.get("AI.Enemy047Interrupted"))
		enterRecover(guard, nil, fam.family.recover)
	end
end

-- OB-E-29: a hit on a tether post breaks it and the links it holds; with all
-- links broken the attack ends and the enemy stands exposed ("Severed!").
-- Returns true when `humanoid` is a tether post (AIService skips it then).
function Families.onMarkDamaged(humanoid: Humanoid): boolean
	local entry = marks[humanoid]
	if not entry then
		return false
	end
	marks[humanoid] = nil
	for _, link in entry.links do
		entry.severed[link] = true
	end
	local model = humanoid.Parent
	local at = if model and model:IsA("Model") and model.PrimaryPart then model.PrimaryPart.Position else nil
	if model then
		model:Destroy()
	end
	local broken = 0
	for _ in entry.severed do
		broken += 1
	end
	local guard = entry.guard
	local fam = guard.fam :: Fam?
	if fam and broken >= entry.total and fam.seq == entry.seq and fam.phase == "Tell" then
		fam.seq += 1 -- nothing left to strike: the attack ends here
		flash(guard.root.Position, Text.get("AI.Enemy047Severed"))
		enterRecover(guard, nil, fam.enemy.pattern.recover or fam.family.recover)
	elseif at then
		flash(at, Text.get("AI.Enemy047Severed"))
	end
	return true
end

-- A tether post never dies (no kill credit): AIService's death preventer asks.
function Families.isMark(humanoid: Humanoid): boolean
	return marks[humanoid] ~= nil
end

-- The post moved (AIService:SetPost): the three route anchors follow it.
function Families.moved(guard: any)
	local fam = famOf(guard)
	fam.route = Rules.route(guard.post, Enemies047.Patrol.radius, fam.turn)
	fam.patrol = { index = 1 }
end

function Families.onDied(guard: any)
	local fam = famOf(guard)
	fam.seq += 1
	stopNav(fam)
end

return Families
