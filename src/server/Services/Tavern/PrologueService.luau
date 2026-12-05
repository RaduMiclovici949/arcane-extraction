--!strict
-- 0.48 WP01 protected Hollowmere opening (ED-0.48-03, PX01-01..18; flag
-- Prologue048, inert while off). The world side only: the saved stage, the
-- one intro bell and the receipt belong to TutorialService (:PrologueStage,
-- :AdvancePrologue, :BankIntroBell); rules in Shared/Util/PrologueRules, data
-- in Config/Prologue048, HUD PrologueController.
--
-- A protected COPY of the Town Hall forecourt (H.D02) is built per player far
-- from the Tavern hall (greybox through Util/Build; final art 0.5):
--   Fight   Holt's Training Sentry (H.E2) spars: real accepted casts and real
--           confirmed hits (SpellService / CombatService facts). Before each
--           sweep it raises its pennant and paints its authored cone
--           (Sector 12 x 90 deg, striped + labelled: colour-independent). It
--           yields on an eligible hit after enough hits and one full sweep.
--           A sweep never deals damage (no damage in the Tavern) and never
--           removes gear: a contact is a short reaction and a retry.
--   Recess  the lit salvage recess opens: Search the crate (server prompt),
--           Inspect the physical Flood Bell (card), Take it ("Take" request,
--           range-checked) -> Carry: a protected carry state, never an item,
--           so a full bag can't block it.
--   Carry   the Town Hall Arch: Extract starts the full 8 s channel
--           (Config/Expedition.ExtractionSeconds); leaving the ring cancels
--           ("You left the gate"), a retry starts at zero. On completion
--           TutorialService:BankIntroBell pays the one bell (receipt), and the
--           wizard is moved to the Tavern counter.
-- No run, no admission, no XP, no loot roll (decision 507). Measure points
-- through TutorialService:Milestone. Reconnect resumes at the durable stage
-- (a fight restarts; a carried bell stays carried; a channel restarts at 0).
--
-- Lesson replay (ED-0.48-08): RequestPrologue("Replay", "Forecourt") builds
-- the same scene in replay mode: memory only, the bell is a prop, nothing is
-- paid or saved. Ward / WandTrial replays go to PracticeLessonService.
-- Keepsake catch-up (ED-0.48-05): a prompt on the Tavern counter (shown only
-- to eligible players by PrologueController; the server re-checks).
--
-- Remote: RequestPrologue(action, arg?) -> PrologueEvent({ kind, ... }).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Prologue = require(Shared.Config.Prologue048)
local Tutorial = require(Shared.Config.Tutorial)
local Items = require(Shared.Config.Items)
local PrologueRules = require(Shared.Util.PrologueRules)
local ItemRules = require(Shared.Util.ItemRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Build = require(Util.Build)
local Prompts = require(Util.Prompts)
local MovementGuard = require(Util.MovementGuard)
local RateLimit = require(Util.RateLimit)

local PrologueService = {}
PrologueService.OptionalDependencies = { "PracticeLessonService" }

local DataService: any
local TutorialService: any
local SpellService: any
local CombatService: any
local StatusService: any
local PracticeLessonService: any

local Event = Net.get("PrologueEvent")
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.25)

local STONE = Color3.fromRGB(128, 120, 108)
local WOOD = Color3.fromRGB(120, 88, 56)
local BRONZE = Color3.fromRGB(176, 141, 87)
local MUD = Color3.fromRGB(92, 64, 40)
local PENNANT = Color3.fromRGB(200, 60, 50)
local WARD = Color3.fromRGB(120, 190, 255)
local SWEEP = Color3.fromRGB(255, 150, 60)

type Scene = {
	player: Player,
	slot: number,
	origin: CFrame,
	folder: Model,
	replay: boolean,
	stage: string,
	fight: PrologueRules.Fight,
	stageAt: number,
	progressAt: number,
	controlSent: boolean,
	post: Vector3,
	sentryAt: CFrame,
	parts: { [string]: BasePart },
	humanoid: Humanoid,
	pennantUp: boolean,
	pennantSinged: boolean,
	nextSweepAt: number,
	sweep: { endsAt: number, facing: Vector3, parts: { BasePart } }?,
	pending: { number }, -- accepted casts still waiting for a hit (miss check)
	opened: boolean,
	carryVisual: BasePart?,
	channel: number?, -- os.clock() the channel started
	leftGate: boolean,
	hint: string?,
	segments: { BasePart },
	prompts: { [string]: ProximityPrompt },
	firstCast: boolean,
	firstHit: boolean,
	dodgedOnce: boolean,
	missedOnce: boolean,
}

local scenes: { [Player]: Scene } = {}
local slots: { [number]: Player } = {}
local waiting: { [Player]: RBXScriptConnection } = {}

local function enabled(): boolean
	return FeatureFlags.isEnabled("Prologue048") and FeatureFlags.isEnabled("Onboarding")
end

local function send(player: Player, payload: { [string]: any })
	Event:FireClient(player, payload)
end

local function say(scene: Scene, key: string)
	send(scene.player, { kind = "Say", key = key })
end

local function milestone(scene: Scene, name: string, info: { [string]: any }?)
	local fact: { [string]: any } = if info then table.clone(info) else {}
	if scene.replay then
		fact.replay = true
	end
	TutorialService:Milestone(scene.player, name, fact)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function moveTo(player: Player, position: Vector3, look: Vector3?)
	local root = rootOf(player)
	if not root then
		return
	end
	MovementGuard.teleported(player, position)
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = if look then CFrame.lookAt(position, position + look) else CFrame.new(position)
end

local function at(scene: Scene, x: number, y: number, z: number): CFrame
	return scene.origin * CFrame.new(x, y, z)
end

---------------------------------------------------------------------------
-- The forecourt (greybox, final art 0.5)

local function block(
	scene: Scene,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Build.part(scene.folder, name, size, cf, color, material)
	scene.parts[name] = p
	return p
end

local function decor(
	scene: Scene,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Build.part(scene.folder, name, size, cf, color, material)
	p.CanCollide = false
	p.CanQuery = false
	return p
end

local function cylinder(scene: Scene, name: string, diameter: number, height: number, cf: CFrame, color: Color3): Part
	local p = decor(scene, name, Vector3.new(height, diameter, diameter), cf * CFrame.Angles(0, 0, math.rad(90)), color)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- The sentry's parts follow scene.sentryAt (all anchored; posed each change).
local function poseSentry(scene: Scene)
	local base = scene.sentryAt
	local parts = scene.parts
	parts.SentryRoot.CFrame = base * CFrame.new(0, 3, 0)
	parts.SentryBody.CFrame = base * CFrame.new(0, 3, 0)
	parts.SentryHead.CFrame = base * CFrame.new(0, 6.6, 0)
	parts.SentryPole.CFrame = base * CFrame.new(2.2, 4.5, 0)
	local lift = if scene.pennantUp then 8.2 else 4.2
	local tilt = if scene.pennantSinged then CFrame.Angles(0, 0, math.rad(-12)) else CFrame.identity
	parts.SentryPennant.CFrame = base * CFrame.new(3.6, lift, 0) * tilt
end

local function buildSentry(scene: Scene)
	local model = Instance.new("Model")
	model.Name = Text.get("Prologue.Sign.Sentry")
	scene.sentryAt = CFrame.lookAt(scene.post, scene.post + (scene.origin.LookVector * -1))
	local function piece(name: string, size: Vector3, color: Color3, material: Enum.Material?): Part
		local p = Build.part(model, name, size, CFrame.identity, color, material)
		scene.parts[name] = p
		return p
	end
	local root = piece("SentryRoot", Vector3.new(2, 2, 1), WOOD)
	root.Name = "HumanoidRootPart"
	root.Transparency = 1
	scene.parts.SentryRoot = root
	piece("SentryBody", Vector3.new(3, 5, 2), WOOD, Enum.Material.Wood)
	piece("SentryHead", Vector3.new(2, 2, 2), STONE, Enum.Material.Slate)
	piece("SentryPole", Vector3.new(0.4, 9, 0.4), WOOD, Enum.Material.Wood)
	local pennant = piece("SentryPennant", Vector3.new(2.6, 1.6, 0.2), PENNANT, Enum.Material.Fabric)
	pennant.CanCollide = false
	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = 100000
	humanoid.Health = 100000
	humanoid.DisplayName = Text.get("Prologue.Sign.Sentry")
	humanoid.Parent = model
	humanoid.HealthChanged:Connect(function(health)
		if health < 50000 then
			humanoid.Health = humanoid.MaxHealth -- a sparring construct never breaks
		end
	end)
	model.PrimaryPart = root
	model:SetAttribute("PrologueSentry", true)
	CollectionService:AddTag(model, MapTags.Npc)
	model.Parent = scene.folder
	scene.humanoid = humanoid
	poseSentry(scene)
end

local function buildBell(scene: Scene, cf: CFrame)
	cylinder(scene, "BellBody", 1.3, 1.4, cf * CFrame.new(0, 0.9, 0), BRONZE).Material = Enum.Material.Metal
	cylinder(scene, "BellRim", 1.7, 0.25, cf * CFrame.new(0, 0.25, 0), BRONZE).Material = Enum.Material.Metal
	cylinder(scene, "BellMud", 1.36, 0.12, cf * CFrame.new(0, 0.7, 0), MUD)
	local clapper = decor(scene, "BellClapper", Vector3.new(0.4, 0.4, 0.4), cf * CFrame.new(0, 0.1, 0), MUD)
	clapper.Shape = Enum.PartType.Ball
	local handle = block(scene, "BellHandle", Vector3.new(0.5, 0.5, 0.5), cf * CFrame.new(0, 1.8, 0), BRONZE)
	handle.CanCollide = false
	handle.Material = Enum.Material.Metal
end

local function buildScene(scene: Scene)
	local floor =
		block(scene, "Floor", Vector3.new(72, 1, 112), at(scene, 0, -0.5, 0), STONE, Enum.Material.Cobblestone)
	floor:SetAttribute("Scorch", false)
	local function wall(name: string, size: Vector3, cf: CFrame)
		local p = block(scene, name, size, cf, STONE, Enum.Material.Brick)
		p:SetAttribute("Scorch", true)
	end
	wall("WallLeft", Vector3.new(2, 24, 112), at(scene, -37, 12, 0))
	wall("WallRight", Vector3.new(2, 24, 112), at(scene, 37, 12, 0))
	wall("WallBack", Vector3.new(76, 24, 2), at(scene, 0, 12, 57))
	wall("FacadeLeft", Vector3.new(30, 24, 2), at(scene, -22, 12, -57))
	wall("FacadeRight", Vector3.new(30, 24, 2), at(scene, 22, 12, -57))
	wall("Lintel", Vector3.new(14, 8, 2), at(scene, 0, 20, -57))
	decor(scene, "Gable", Vector3.new(40, 10, 4), at(scene, 0, 29, -58), STONE, Enum.Material.Brick)
	-- the arch is warded: light passes, wizards don't (the channel carries you)
	local ward = block(scene, "ArchWard", Vector3.new(14, 16, 1), at(scene, 0, 8, -57), WARD, Enum.Material.ForceField)
	ward.Transparency = 0.5
	Build.sign(ward, Text.get("Prologue.Sign.Arch"), Color3.fromRGB(200, 230, 255), { maxDistance = 140 })
	-- the eight channel segments on the ring's rim (FE08: anchored to the gate)
	local ring = decor(
		scene,
		"ArchRing",
		Vector3.new(0.2, Prologue.ArchRadius * 2, Prologue.ArchRadius * 2),
		at(scene, 0, 0.1, -49) * CFrame.Angles(0, 0, math.rad(90)),
		WARD,
		Enum.Material.Neon
	)
	ring.Shape = Enum.PartType.Cylinder
	ring.Transparency = 0.7
	for i = 1, Prologue.Segments do
		local angle = (i - 1) / Prologue.Segments * math.pi * 2
		local seg = decor(
			scene,
			`Segment{i}`,
			Vector3.new(1.6, 0.4, 1.6),
			at(scene, math.sin(angle) * Prologue.ArchRadius, 0.3, -49 + math.cos(angle) * Prologue.ArchRadius),
			Color3.fromRGB(70, 80, 100)
		)
		table.insert(scene.segments, seg)
	end
	local archPad = block(scene, "ArchPad", Vector3.new(4, 1, 4), at(scene, 0, 1, -50), WARD)
	archPad.Transparency = 1
	archPad.CanCollide = false
	-- the salvage recess (left of the sentry, lit on the yield)
	local alcove = { { -36, -26 }, { -36, -14 } }
	for i, wz in alcove do
		wall(`RecessSide{i}`, Vector3.new(8, 10, 1), at(scene, wz[1] + 4, 5, wz[2]))
	end
	wall("RecessRoof", Vector3.new(8, 1, 13), at(scene, -32, 10, -20))
	local lamp = decor(
		scene,
		"RecessLamp",
		Vector3.new(1, 1, 1),
		at(scene, -33, 8.5, -20),
		Color3.fromRGB(255, 200, 120),
		Enum.Material.Neon
	)
	local light = Instance.new("PointLight")
	light.Name = "RecessLight"
	light.Color = Color3.fromRGB(255, 190, 120)
	light.Range = 20
	light.Brightness = 3
	light.Enabled = false
	light.Parent = lamp
	local beam = decor(
		scene,
		"RecessBeam",
		Vector3.new(3, 9, 3),
		at(scene, -31, 4.5, -20),
		Color3.fromRGB(255, 220, 150),
		Enum.Material.Neon
	)
	beam.Transparency = 1
	scene.parts.RecessLamp = lamp
	scene.parts.RecessBeam = beam
	-- the salvage crate: an open box with a lid; the bell sits inside
	local crateAt = at(scene, -31, 0, -20)
	for i, offset in
		{ Vector3.new(0, 1.2, 1.6), Vector3.new(0, 1.2, -1.6), Vector3.new(1.6, 1.2, 0), Vector3.new(-1.6, 1.2, 0) }
	do
		local size = if offset.X == 0 then Vector3.new(3.4, 2.4, 0.3) else Vector3.new(0.3, 2.4, 3.4)
		decor(scene, `Crate{i}`, size, crateAt * CFrame.new(offset), WOOD, Enum.Material.WoodPlanks)
	end
	local crate = block(
		scene,
		"Crate",
		Vector3.new(3.4, 0.3, 3.4),
		crateAt * CFrame.new(0, 0.15, 0),
		WOOD,
		Enum.Material.WoodPlanks
	)
	crate.CanCollide = true
	local lid = decor(
		scene,
		"CrateLid",
		Vector3.new(3.6, 0.3, 3.6),
		crateAt * CFrame.new(0, 2.55, 0),
		WOOD,
		Enum.Material.WoodPlanks
	)
	scene.parts.CrateLid = lid
	buildBell(scene, crateAt * CFrame.new(0, 0.3, 0))
	Build.sign(crate, Text.get("Prologue.Sign.Recess"), Color3.fromRGB(255, 220, 160), { maxDistance = 60 })
	-- the wider fantasy (PX01-05): a distant spire and floating ring beyond
	-- the hall (an approved vista; no label, no store)
	decor(
		scene,
		"VistaSpire",
		Vector3.new(14, 150, 14),
		at(scene, 46, 75, -170),
		Color3.fromRGB(90, 95, 130),
		Enum.Material.Slate
	)
	local halo = decor(
		scene,
		"VistaRing",
		Vector3.new(1, 40, 40),
		at(scene, 46, 158, -170) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(170, 200, 255),
		Enum.Material.Neon
	)
	halo.Shape = Enum.PartType.Cylinder
	halo.Transparency = 0.4
	decor(
		scene,
		"VistaTower",
		Vector3.new(20, 90, 20),
		at(scene, -70, 45, -220),
		Color3.fromRGB(80, 85, 115),
		Enum.Material.Slate
	)
	buildSentry(scene)
end

---------------------------------------------------------------------------
-- Stage presentation

local function setPrompt(scene: Scene, name: string, on: boolean)
	local prompt = scene.prompts[name]
	if prompt then
		prompt.Enabled = on
	end
end

local function showRecess(scene: Scene, lit: boolean)
	local lamp = scene.parts.RecessLamp
	local light = lamp:FindFirstChild("RecessLight") :: PointLight?
	if light then
		light.Enabled = lit
	end
	scene.parts.RecessBeam.Transparency = if lit then 0.85 else 1
	setPrompt(scene, "Search", lit and not scene.opened)
end

local function setStage(scene: Scene, stage: string)
	scene.stage = stage
	scene.stageAt = os.clock()
	scene.progressAt = os.clock()
	scene.player:SetAttribute("Prologue", if scene.replay then "Replay" else stage)
	send(scene.player, { kind = "Stage", stage = stage, replay = scene.replay })
end

local function attachCarried(scene: Scene)
	local root = rootOf(scene.player)
	if not root or (scene.carryVisual and scene.carryVisual.Parent) then
		return
	end
	local visual = Build.attached(
		scene.folder,
		root,
		"CarriedBell",
		Vector3.new(0.8, 0.9, 0.8),
		CFrame.new(1.2, -0.6, 0.6),
		BRONZE,
		Enum.Material.Metal
	)
	visual.CanQuery = false
	scene.carryVisual = visual
end

local function removeCrateBell(scene: Scene)
	for _, name in { "BellBody", "BellRim", "BellMud", "BellClapper", "BellHandle" } do
		local part = scene.folder:FindFirstChild(name)
		if part then
			part:Destroy()
		end
	end
	setPrompt(scene, "Inspect", false)
end

local function yield(scene: Scene)
	scene.pennantUp = false
	-- the sentry lowers its flag and turns toward the lit recess
	local toward = (scene.origin * Vector3.new(-31, 0, -20)) - scene.sentryAt.Position
	scene.sentryAt =
		CFrame.lookAt(scene.sentryAt.Position, scene.sentryAt.Position + Vector3.new(toward.X, 0, toward.Z))
	poseSentry(scene)
	if scene.sweep then
		for _, part in scene.sweep.parts do
			part:Destroy()
		end
		scene.sweep = nil
	end
	if not scene.replay then
		TutorialService:AdvancePrologue(scene.player, "Yield")
	end
	setStage(scene, "Recess")
	showRecess(scene, true)
	milestone(scene, "Victory", { hits = scene.fight.hits, sweeps = scene.fight.sweeps })
	say(scene, "Prologue.Holt.Yield")
end

---------------------------------------------------------------------------
-- The sentry's sweep (H.E2 authored Sector) and the miss check

local function clearSweep(scene: Scene)
	local sweep = scene.sweep
	if sweep then
		for _, part in sweep.parts do
			part:Destroy()
		end
	end
	scene.sweep = nil
end

local function paintSweep(scene: Scene, facing: Vector3): { BasePart }
	local parts: { BasePart } = {}
	local radius, width = Prologue.Sentry.radius, Prologue.Sentry.width
	local slices = 7
	local apex = Vector3.new(scene.sentryAt.Position.X, scene.origin.Position.Y + 0.08, scene.sentryAt.Position.Z)
	local base = math.atan2(facing.X, facing.Z)
	for i = 1, slices do
		local angle = base + math.rad(-width / 2 + (i - 0.5) * width / slices)
		local dir = Vector3.new(math.sin(angle), 0, math.cos(angle))
		local mid = apex + dir * (radius / 2)
		local slice = Build.part(
			scene.folder,
			"SweepSlice",
			Vector3.new(radius * math.rad(width / slices), 0.12, radius),
			CFrame.lookAt(mid, mid + dir),
			SWEEP,
			Enum.Material.Neon
		)
		slice.CanCollide = false
		slice.CanQuery = false
		slice.Transparency = if i % 2 == 0 then 0.75 else 0.45 -- striped: readable without colour
		table.insert(parts, slice)
		if i == math.ceil(slices / 2) then
			Build.sign(slice, Text.get("Prologue.Sign.Sweep"), Color3.new(1, 1, 1), { maxDistance = 80 })
		end
	end
	return parts
end

local function startSweep(scene: Scene, now: number)
	local root = rootOf(scene.player)
	if not root then
		return
	end
	-- step toward the wizard, within the leash of its post
	local target = Vector3.new(root.Position.X, scene.post.Y, root.Position.Z)
	local offset = target - scene.post
	local reach = math.min(offset.Magnitude, Prologue.Sentry.leash + Prologue.Sentry.radius * 0.6)
	local stand = scene.post
	if offset.Magnitude > 1e-3 then
		stand = scene.post
			+ offset.Unit * math.max(0, math.min(Prologue.Sentry.leash, reach - Prologue.Sentry.radius * 0.6))
	end
	local facing = target - stand
	if facing.Magnitude < 1e-3 then
		facing = scene.sentryAt.LookVector
	end
	scene.sentryAt = CFrame.lookAt(stand, stand + Vector3.new(facing.X, 0, facing.Z))
	scene.pennantUp = true
	poseSentry(scene)
	scene.sweep = { endsAt = now + Prologue.Sentry.telegraph, facing = facing, parts = paintSweep(scene, facing) }
	send(scene.player, { kind = "Sweep", seconds = Prologue.Sentry.telegraph })
	if scene.fight.sweeps == 0 then
		say(scene, "Prologue.Holt.Sweep")
	end
end

local function landSweep(scene: Scene, now: number)
	local sweep = scene.sweep :: any
	clearSweep(scene)
	scene.pennantUp = false
	poseSentry(scene)
	scene.fight.sweeps += 1
	scene.nextSweepAt = now + Prologue.Sentry.sweepEvery
	local root = rootOf(scene.player)
	local character = scene.player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root then
		return
	end
	local dodging = humanoid ~= nil and StatusService ~= nil and StatusService:IsInvulnerable(humanoid)
	if not dodging and PrologueRules.inSweep(root.Position - scene.sentryAt.Position, sweep.facing) then
		scene.fight.sweepHits += 1
		send(scene.player, { kind = "SweepHit" })
		say(scene, "Prologue.Holt.SweepHit")
	elseif not scene.dodgedOnce then
		scene.dodgedOnce = true
		say(scene, "Prologue.Holt.Dodged")
	end
	scene.progressAt = os.clock()
end

-- First miss: a scorch where the wizard faced (an eligible wall), no reward.
local function scorch(scene: Scene)
	local root = rootOf(scene.player)
	if not root then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { scene.folder }
	local result = workspace:Raycast(root.Position, root.CFrame.LookVector * 120, params)
	local hit = result and result.Instance
	if result and hit and hit:GetAttribute("Scorch") == true then
		local mark = Build.part(
			scene.folder,
			"Scorch",
			Vector3.new(3, 3, 0.1),
			CFrame.lookAt(result.Position + result.Normal * 0.06, result.Position + result.Normal),
			Color3.fromRGB(30, 24, 20)
		)
		mark.CanCollide = false
		mark.CanQuery = false
		mark.Transparency = 0.3
	end
end

local function onMiss(scene: Scene)
	scene.fight.misses += 1
	if not scene.missedOnce then
		scene.missedOnce = true
		scorch(scene)
		say(scene, "Prologue.Holt.Miss")
	end
end

local function onSentryHit(scene: Scene)
	scene.fight.hits += 1
	scene.progressAt = os.clock()
	if #scene.pending > 0 then
		table.remove(scene.pending, 1)
	end
	if not scene.firstHit then
		scene.firstHit = true
		milestone(scene, "Hit")
		-- PX01-04 / PX-MOM-002: the harmless pennant reaction, once
		scene.pennantSinged = true
		local pennant = scene.parts.SentryPennant
		pennant.Color = Color3.fromRGB(120, 50, 40)
		poseSentry(scene)
		say(scene, "Prologue.Holt.Pennant")
	end
	if PrologueRules.concedes(scene.fight) then
		yield(scene)
	end
end

---------------------------------------------------------------------------
-- The arch channel

local function paintSegments(scene: Scene, filled: number)
	for i, seg in scene.segments do
		seg.Color = if i <= filled then Color3.fromRGB(150, 210, 255) else Color3.fromRGB(70, 80, 100)
		seg.Material = if i <= filled then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
end

local function inArch(scene: Scene): boolean
	local root = rootOf(scene.player)
	if not root then
		return false
	end
	local center = scene.origin * Vector3.new(0, 0, -49)
	local flat = Vector3.new(root.Position.X - center.X, 0, root.Position.Z - center.Z)
	return flat.Magnitude <= Prologue.ArchRadius and math.abs(root.Position.Y - center.Y) < 12
end

local function cancelChannel(scene: Scene, reason: string)
	if not scene.channel then
		return
	end
	scene.channel = nil
	paintSegments(scene, 0)
	send(scene.player, { kind = "Channel", active = false, reason = reason })
	if reason == "left" then
		scene.leftGate = true
		milestone(scene, "GateLeft")
		Notify:FireClient(scene.player, Text.get("Prologue.Gate.Left"), "info")
	end
end

local endScene: (Scene, string, string?) -> ()

local function completeChannel(scene: Scene)
	scene.channel = nil
	if scene.replay then
		milestone(scene, "GateComplete", { outcome = "replay" })
		endScene(scene, "replay")
		return
	end
	local outcome, where = TutorialService:BankIntroBell(scene.player)
	if outcome == "committed" or outcome == "duplicate" then
		milestone(scene, "GateComplete", { outcome = outcome, where = where })
		endScene(scene, "banked", where)
	else
		paintSegments(scene, 0)
		send(scene.player, { kind = "Channel", active = false, reason = "failed" })
		Notify:FireClient(scene.player, Text.get("Prologue.Bank.Failed"), "bad")
	end
end

---------------------------------------------------------------------------
-- Scene lifecycle

local function checkpoint(scene: Scene): (Vector3, Vector3)
	local look = scene.origin.LookVector
	if scene.stage == "Carry" then
		return scene.origin * Vector3.new(-24, 3, -20), look -- in front of the recess
	end
	return scene.origin * Vector3.new(0, 3, 44), look -- the forecourt entrance, facing sentry + arch
end

local function place(scene: Scene)
	local root = rootOf(scene.player)
	if not root then
		return
	end
	local position, look = checkpoint(scene)
	moveTo(scene.player, position, look)
	if scene.stage == "Carry" then
		attachCarried(scene)
	end
	if not scene.controlSent then
		scene.controlSent = true
		milestone(scene, "Control", { stage = scene.stage })
		say(scene, "Prologue.Holt.Arrive")
	end
end

local function freeSlot(): number?
	for i = 1, Prologue.MaxSlots do
		if not slots[i] then
			return i
		end
	end
	return nil
end

local function tavernFront(): (Vector3, Vector3)
	for _, part in CollectionService:GetTagged(MapTags.Station) do
		if part:IsA("BasePart") and part:GetAttribute("Station") == "Shop" and part:IsDescendantOf(workspace) then
			local front = part.Position + Vector3.new(0, 0, 8)
			return Vector3.new(front.X, part.Position.Y + 1, front.Z), Vector3.new(0, 0, -1)
		end
	end
	local spawn = workspace:FindFirstChild("TavernSpawn", true)
	local base = if spawn and spawn:IsA("BasePart") then spawn.Position else Vector3.new(0, 1, 14)
	return base + Vector3.new(0, 3, 0), Vector3.new(0, 0, -1)
end

endScene = function(scene: Scene, why: string, where: string?)
	if scenes[scene.player] ~= scene then
		return
	end
	scenes[scene.player] = nil
	slots[scene.slot] = nil
	scene.player:SetAttribute("Prologue", nil)
	scene.folder:Destroy()
	local position, look = tavernFront()
	moveTo(scene.player, position, look)
	local item = Items[Tutorial.FirstBank.item]
	send(scene.player, {
		kind = "Home",
		why = why,
		where = where,
		name = item and item.displayName,
		value = if item then ItemRules.sellPrice({ id = item.id, tier = item.tier } :: any) else nil,
	})
	if why == "banked" then
		Notify:FireClient(
			scene.player,
			Text.get(if where == "Recovery" then "Prologue.Tavern.WelcomeRecovery" else "Prologue.Tavern.Welcome"),
			"good"
		)
	elseif why == "skipped" then
		Notify:FireClient(scene.player, Text.get("Prologue.Tavern.Skipped"), "info")
	elseif why == "replay" then
		Notify:FireClient(scene.player, Text.get("Prologue.Replay.Done"), "good")
	elseif why == "left" then
		Notify:FireClient(scene.player, Text.get("Prologue.Replay.Ended"), "info")
	end
end

local function addPrompts(scene: Scene)
	local function prompt(
		name: string,
		part: BasePart,
		action: string,
		object: string,
		hold: number,
		handler: (Player) -> ()
	)
		local p = Prompts.create(part, {
			actionText = Text.get(action),
			objectText = Text.get(object),
			holdDuration = hold,
			maxDistance = Prologue.PromptRange,
		})
		p.Enabled = false
		scene.prompts[name] = p
		Prompts.onTriggered(p, function(player: Player)
			if player == scene.player and scenes[player] == scene then
				handler(player)
			end
		end)
	end
	prompt(
		"Search",
		scene.parts.Crate,
		"Prologue.Prompt.Search",
		"Prologue.Prompt.Crate",
		Prologue.SearchHold,
		function()
			if scene.stage ~= "Recess" or scene.opened then
				return
			end
			scene.opened = true
			scene.progressAt = os.clock()
			local lid = scene.parts.CrateLid
			lid.CFrame = lid.CFrame * CFrame.new(0, 0.4, 1.9) * CFrame.Angles(math.rad(-80), 0, 0)
			setPrompt(scene, "Search", false)
			setPrompt(scene, "Inspect", true)
		end
	)
	prompt(
		"Inspect",
		scene.parts.BellHandle,
		"Prologue.Prompt.Inspect",
		"Prologue.Prompt.Bell",
		0,
		function(player: Player)
			if scene.stage ~= "Recess" or not scene.opened then
				return
			end
			local item = Items[Tutorial.FirstBank.item]
			send(player, {
				kind = "Inspect",
				replay = scene.replay,
				name = item and item.displayName,
				value = if item then ItemRules.sellPrice({ id = item.id, tier = item.tier } :: any) else nil,
			})
		end
	)
	local archPad = scene.parts.ArchPad
	prompt("Extract", archPad, "Prologue.Prompt.Extract", "Prologue.Sign.Arch", 0, function(player: Player)
		if scene.channel then
			return
		end
		if scene.stage == "Fight" then
			say(scene, "Prologue.Holt.NotYet")
			return
		elseif scene.stage ~= "Carry" then
			say(scene, "Prologue.Holt.NoBell")
			return
		end
		if not inArch(scene) then
			return
		end
		scene.channel = os.clock()
		scene.leftGate = false
		scene.progressAt = os.clock()
		send(player, {
			kind = "Channel",
			active = true,
			endsAt = workspace:GetServerTimeNow() + Prologue.ChannelSeconds,
			duration = Prologue.ChannelSeconds,
		})
		milestone(scene, "GateStart")
		say(scene, "Prologue.Holt.GateStart")
	end)
	setPrompt(scene, "Extract", true)
end

local function startScene(player: Player, replay: boolean): boolean
	if scenes[player] then
		return false
	end
	local slot = freeSlot()
	if not slot then
		return false
	end
	local stage = if replay then "Fight" else TutorialService:PrologueStage(player)
	if not stage then
		return false
	end
	slots[slot] = player
	local origin = CFrame.new(Prologue.Origin + Vector3.new((slot - 1) * Prologue.SlotSpacing, 0, 0))
	local folder = Instance.new("Model")
	folder.Name = `Prologue_{player.UserId}`
	local scene: Scene = {
		player = player,
		slot = slot,
		origin = origin,
		folder = folder,
		replay = replay,
		stage = stage,
		fight = PrologueRules.newFight(),
		stageAt = os.clock(),
		progressAt = os.clock(),
		controlSent = false,
		post = (origin * CFrame.new(0, 0, 14)).Position,
		sentryAt = CFrame.identity,
		parts = {},
		humanoid = nil :: any,
		pennantUp = false,
		pennantSinged = false,
		nextSweepAt = os.clock() + Prologue.Sentry.firstSweepAfter,
		sweep = nil,
		pending = {},
		opened = false,
		carryVisual = nil,
		channel = nil,
		leftGate = false,
		hint = nil,
		segments = {},
		prompts = {},
		firstCast = false,
		firstHit = false,
		dodgedOnce = false,
		missedOnce = false,
	}
	buildScene(scene)
	folder.Parent = workspace
	addPrompts(scene)
	scenes[player] = scene
	setStage(scene, stage)
	if stage == "Recess" then
		scene.pennantUp = false
		showRecess(scene, true)
		local toward = (origin * Vector3.new(-31, 0, -20)) - scene.post
		scene.sentryAt = CFrame.lookAt(scene.post, scene.post + Vector3.new(toward.X, 0, toward.Z))
		poseSentry(scene)
	elseif stage == "Carry" then
		showRecess(scene, true)
		removeCrateBell(scene)
		send(player, { kind = "Carried", on = true })
	end
	if replay then
		Notify:FireClient(player, Text.get("Prologue.Replay.Started"), "info")
	end
	place(scene)
	return true
end

-- PrologueService is the only one that starts a scene: on load (tutorial in
-- its prologue) or as a lesson replay.
local function beginFor(player: Player)
	if not enabled() or scenes[player] or not TutorialService:PrologueStage(player) then
		return
	end
	if player.Character and rootOf(player) then
		startScene(player, false)
		return
	end
	if waiting[player] then
		return
	end
	waiting[player] = player.CharacterAdded:Connect(function()
		local connection = waiting[player]
		waiting[player] = nil
		if connection then
			connection:Disconnect()
		end
		task.defer(function()
			if not scenes[player] then
				startScene(player, false)
			end
		end)
	end)
end

---------------------------------------------------------------------------
-- Tick: sweeps, misses, hints, the channel, falling out

local function tick(scene: Scene)
	local now = os.clock()
	local fight = scene.fight
	if scene.stage == "Fight" then
		local sweep = scene.sweep
		if sweep then
			if now >= sweep.endsAt then
				landSweep(scene, now)
			end
		elseif
			now >= scene.nextSweepAt and (fight.casts > 0 or now - scene.stageAt >= Prologue.Sentry.firstSweepAfter)
		then
			startSweep(scene, now)
		end
		while #scene.pending > 0 and now - scene.pending[1] > Prologue.Sentry.missWindow do
			table.remove(scene.pending, 1)
			onMiss(scene)
		end
	end
	if scene.channel then
		if not inArch(scene) then
			cancelChannel(scene, "left")
		else
			local elapsed = now - scene.channel
			paintSegments(scene, PrologueRules.segments(elapsed, Prologue.ChannelSeconds))
			if elapsed >= Prologue.ChannelSeconds then
				completeChannel(scene)
				return
			end
		end
	end
	local hint = PrologueRules.hint({
		stage = scene.stage,
		seconds = now - scene.stageAt,
		idle = now - scene.progressAt,
		fight = fight,
		leftGate = scene.leftGate and scene.channel == nil,
	})
	if hint ~= scene.hint then
		scene.hint = hint
		send(scene.player, { kind = "Hint", key = if hint then `Prologue.Hint.{hint}` else nil })
	end
	local root = rootOf(scene.player)
	if root and root.Position.Y < scene.origin.Position.Y - 40 then
		place(scene) -- fell out: back to the checkpoint
	end
end

---------------------------------------------------------------------------
-- Remote: RequestPrologue(action, arg?)

local function onRequest(player: Player, action: unknown, arg: unknown)
	-- types -> range -> rate limit -> state -> rules
	if typeof(action) ~= "string" or (arg ~= nil and typeof(arg) ~= "string") then
		return
	end
	if #(action :: string) > 12 or (arg ~= nil and #(arg :: string) > 24) then
		return
	end
	if not canRequest(player) then
		return
	end
	if not enabled() or not DataService:GetData(player) then
		return
	end
	local scene = scenes[player]
	if action == "Take" then
		if not scene or scene.stage ~= "Recess" or not scene.opened then
			if scene and scene.stage == "Carry" then
				send(player, { kind = "Carried", on = true }) -- already carried
			end
			return
		end
		local handle = scene.parts.BellHandle
		if not handle.Parent or not MovementGuard.withinRange(player, handle.Position, Prologue.PromptRange + 4) then
			return
		end
		if not scene.replay and not TutorialService:AdvancePrologue(player, "Take") then
			return
		end
		removeCrateBell(scene)
		setStage(scene, "Carry")
		attachCarried(scene)
		send(player, { kind = "Carried", on = true, replay = scene.replay })
		milestone(scene, "BellTaken")
		say(scene, "Prologue.Holt.BellTaken")
	elseif action == "Leave" then
		if scene and scene.replay then
			endScene(scene, "left")
		elseif PracticeLessonService then
			PracticeLessonService:Stop(player, "left")
		end
	elseif action == "Lessons" then
		if PlaceInfo.kind() == "Tavern" then
			PrologueService:SendLessons(player)
		end
	elseif action == "Replay" and arg ~= nil then
		local lesson = Prologue.LessonById[arg :: string]
		local data = DataService:GetData(player)
		local allowed = PrologueRules.replayAllowed(arg :: string, {
			flagOn = enabled(),
			hub = PlaceInfo.kind() == "Tavern",
			inRun = data ~= nil and data.Run ~= nil,
			inPrologue = TutorialService:PrologueStage(player) ~= nil,
			busy = scene ~= nil or (PracticeLessonService ~= nil and PracticeLessonService:IsBusy(player)),
		})
		if not allowed or not lesson then
			Notify:FireClient(player, Text.get("Prologue.Replay.Busy"), "info")
			return
		end
		if lesson.kind == "Forecourt" then
			startScene(player, true)
		elseif PracticeLessonService then
			PracticeLessonService:Begin(player, lesson.kind, true)
		end
	elseif action == "Keepsake" then
		PrologueService:TryKeepsake(player)
	end
end

-- The replayable lessons (the training corner board, the Grimoire "Lessons"
-- section of WP03 sends RequestPrologue("Lessons")).
function PrologueService:SendLessons(player: Player)
	if not enabled() then
		return
	end
	local list = {}
	for _, lesson in Prologue.Lessons do
		table.insert(list, lesson.id)
	end
	send(player, { kind = "Lessons", list = list })
end

-- ED-0.48-05: the counter claim (server-checked; the prompt is shown only to
-- eligible players by PrologueController, and only near the counter).
function PrologueService:TryKeepsake(player: Player)
	if not enabled() then
		return
	end
	local outcome = TutorialService:ClaimKeepsake(player)
	if outcome ~= "committed" then
		Notify:FireClient(player, Text.get("Prologue.Keepsake.None"), "info")
	end
	send(player, { kind = "Offer", eligible = TutorialService:KeepsakeEligible(player) })
end

-- True while a forecourt scene (opening or replay) runs for this player.
function PrologueService:InScene(player: Player): boolean
	return scenes[player] ~= nil
end

local function buildKeepsakeLedger()
	for _, part in CollectionService:GetTagged(MapTags.Station) do
		if part:IsA("BasePart") and part:GetAttribute("Station") == "Shop" and part:IsDescendantOf(workspace) then
			local ledger = Build.part(
				workspace,
				"KeepsakeLedger",
				Vector3.new(1.6, 0.3, 1.2),
				part.CFrame * CFrame.new(-6, part.Size.Y / 2 + 0.4, 0),
				BRONZE,
				Enum.Material.Metal
			)
			ledger.CanCollide = false
			CollectionService:AddTag(ledger, Prologue.KeepsakeTag)
			local prompt = Prompts.create(ledger, {
				actionText = Text.get("Prologue.Prompt.Keepsake"),
				objectText = Text.get("Prologue.Prompt.Counter"),
				maxDistance = 10,
				keyCode = Enum.KeyCode.F,
			})
			Prompts.onTriggered(prompt, function(player: Player)
				PrologueService:TryKeepsake(player)
			end)
			return
		end
	end
end

function PrologueService:Init(registry)
	DataService = registry.DataService
	TutorialService = registry.TutorialService
	SpellService = registry.SpellService
	CombatService = registry.CombatService
	StatusService = registry.StatusService
	PracticeLessonService = registry.PracticeLessonService
end

function PrologueService:Start()
	Net.get("RequestPrologue").OnServerEvent:Connect(onRequest)
	if not enabled() then
		return -- Release: no forecourt, no ledger, no hooks
	end
	buildKeepsakeLedger()
	SpellService:OnCastAccepted(function(player: Player)
		local scene = scenes[player]
		if not scene or scene.stage ~= "Fight" then
			return
		end
		scene.fight.casts += 1
		scene.progressAt = os.clock()
		table.insert(scene.pending, os.clock())
		if not scene.firstCast then
			scene.firstCast = true
			milestone(scene, "CastAccepted")
		end
	end)
	CombatService:OnDamaged(function(humanoid: Humanoid, info: any)
		local source = info.source
		local scene = source and scenes[source]
		if
			scene
			and scene.stage == "Fight"
			and humanoid == scene.humanoid
			and (info.effective or info.amount or 0) > 0
		then
			onSentryHit(scene)
		end
	end)
	TutorialService:OnMilestone(function(player: Player, name: string)
		local scene = scenes[player]
		if name == "Skipped" and scene and not scene.replay then
			endScene(scene, "skipped")
		elseif name == "Join" and not scene then
			-- 0.48 Entry048: a tutorial that starts after character creation
			-- (not at load) opens its forecourt now; idempotent at load
			task.defer(beginFor, player)
		end
	end)
	DataService:OnLoaded(function(player: Player)
		-- after TutorialService's own load step (it creates the prologue state)
		task.defer(function()
			beginFor(player)
			send(player, { kind = "Offer", eligible = TutorialService:KeepsakeEligible(player) })
		end)
	end)
	Players.PlayerAdded:Connect(function(player: Player)
		player.CharacterAdded:Connect(function()
			task.defer(function()
				local scene = scenes[player]
				if scene then
					scene.carryVisual = nil
					place(scene)
				end
			end)
		end)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		local connection = waiting[player]
		waiting[player] = nil
		if connection then
			connection:Disconnect()
		end
		local scene = scenes[player]
		if scene then
			scenes[player] = nil
			slots[scene.slot] = nil
			scene.folder:Destroy()
		end
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acc += dt
		if acc < 0.1 then
			return
		end
		acc = 0
		for _, scene in scenes do
			tick(scene)
		end
	end)
end

return PrologueService
