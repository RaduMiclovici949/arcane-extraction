--!strict
-- 0.47 E03: runs one district event or chain in the world (WorldService
-- starts it from the existing scheduler; rules in Shared/Util/DistrictEvents047).
--
-- Each phase stands at its bible site (the built anchor "<site>.entry" /
-- "<site>" of Util/ExploreWorld; no site built = the event does not start,
-- never a substitute: FA-0.47-02) and asks
-- for one verb, every target a server-checked prompt or kill:
--   rescue        pick up a stranded one on the ring, bring it to the safe point
--                 (the carrier dying puts it back)
--   containment   seal points, only while their window is open (telegraphed)
--   defense       hold vs EXISTING local hostiles: living legal-hunt enemies of
--                 the event's compatible type nearby are drawn to the site
--                 (AIService:SetPost) and must be defeated; missing ones are
--                 ward posts braced in the window. Nothing is spawned; nothing
--                 is drawn to a site near a waygate or spawn (protected space).
--   traversal     route markers reached in order (only the next one is live)
--   investigation inspect the right one of three (the true source has a tell);
--                 a wrong guess locks you out for a moment
--   restoration   take a part from the crate, repair a broken fixture with it
--   escort        an escort cart (Util/EscortControl, like EV2/EV9/EV13) that
--                 moves only with an eligible driver beside it
--   purification  two cleanse passes per node, a breath apart
-- Only players in a run, alive, count. Each committed target is tracked with
-- ActivityAwardService (one pending claim per player per instance); at the
-- end the committed contributors settle once (receipt "activity:<guid>",
-- family WorldEvent): on success each gets one district-pool roll
-- (Util/EventReward047), on failure nothing but the settlement itself.
-- Aftermath markers (route restored / hazard + safe detour) and workspace
-- attributes DistrictState_<R>_D<nn> last their bible time, then everything
-- this event built is removed.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Events047 = require(Shared.Config.Events047)
local Regions = require(Shared.Config.Regions)
local World = require(Shared.Config.World)
local MapTags = require(Shared.Util.MapTags)
local Text = require(Shared.Util.Text)
local Rules = require(Shared.Util.DistrictEvents047)
local Prompts = require(script.Parent.Prompts)
local Build = require(script.Parent.Build)
local MovementGuard = require(script.Parent.MovementGuard)
local EscortControl = require(script.Parent.EscortControl)
local EventReward = require(script.Parent.EventReward047)
local SpecialLoot = require(script.Parent.SpecialLoot047)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local AuthoredWorld = require(script.Parent.AuthoredWorld)
local Catalog = require(script.Parent.AuthoredCatalog)
local FieldEvents = require(script.Parent.AuthoredFieldEvents)

local Guards = require(Shared.Config.Guards)
local Tuning = World.DistrictEvents
local EscortTuning = require(Shared.Config.Events).Escort

export type Hooks = {
	emit: (eventId: string, instanceId: string, phase: number, state: string) -> (),
	finished: (def: Events047.Def, outcome: string, instanceId: string) -> (),
	release: (instanceId: string) -> (),
	-- 0.47 E seams (OB-E-10): a chain's per-phase predecessor outcomes
	origins: ((def: Events047.Def) -> { string }?)?,
}
type Run = {
	def: Events047.Def,
	inst: Rules.Instance,
	guid: string,
	folder: Folder,
	phaseFolder: Folder?,
	positions: { Vector3 },
	cleanups: { () -> () },
	marks: { Instance },
	gates: { (boolean) -> () },
	districts: { string },
	services: any,
	hooks: Hooks,
	rng: Random,
}

local Field = {}
local runs: { [string]: Run } = {}
local kills: { [Humanoid]: (Player) -> () } = {}

local COLORS = {
	fixture = Color3.fromRGB(105, 151, 154),
	live = Color3.fromRGB(120, 220, 255),
	done = Color3.fromRGB(72, 152, 85),
	hazard = Color3.fromRGB(214, 74, 60),
	restored = Color3.fromRGB(96, 200, 120),
}

local function anchorAt(id: string): Vector3?
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) and part:GetAttribute("Anchor") == id then
			return part.Position
		end
	end
	return nil
end

local function ground(point: Vector3): Vector3?
	local hit = workspace:Raycast(point + Vector3.new(0, 60, 0), Vector3.new(0, -200, 0))
	return if hit then hit.Position else nil
end

-- The anchor ids of a phase site, best first: outside its door, then its
-- quest frame. Only the authored site (FA-0.47-02, OB-E-07): no planned
-- position and no ring around the district route.
function Field.siteAnchorIds(siteId: string): { string }
	return { siteId .. ".entry", siteId }
end

-- Where a phase site stands in this place (nil = its site is not built
-- here: the phase does not start).
function Field.sitePosition(siteId: string): Vector3?
	for _, id in Field.siteAnchorIds(siteId) do
		local placed = anchorAt(id)
		if placed then
			return placed
		end
	end
	return nil
end

local function ring(center: Vector3, i: number, n: number, radius: number): Vector3
	local angle = (i - 1) / math.max(1, n) * math.pi * 2
	return center + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

local function alive(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function inRunCount(services: any): number
	local count = 0
	for _, player in Players:GetPlayers() do
		if services.raid:IsInRun(player) then
			count += 1
		end
	end
	return count
end

local function fixture(
	parent: Instance,
	name: string,
	at: Vector3,
	color: Color3,
	action: string,
	object: string,
	hold: number,
	fn: (Player, BasePart) -> ()
): (BasePart, ProximityPrompt)
	local part = Build.part(parent, name, Vector3.new(3, 2, 3), CFrame.new(at + Vector3.new(0, 1, 0)), color)
	local prompt =
		Prompts.create(part, { actionText = action, objectText = object, holdDuration = hold, maxDistance = 8 })
	Prompts.onTriggered(prompt, function(player: Player)
		if part.Parent ~= nil then
			fn(player, part)
		end
	end)
	return part, prompt
end

local function notify(run: Run, player: Player, text: string)
	run.services.notify:FireClient(player, text, "info")
end

local function live(run: Run, index: number): boolean
	return runs[run.guid] == run and run.inst.state == "Active" and run.inst.phase == index
end

local function eligible(run: Run, player: Player): boolean
	return run.inst.state == "Active" and run.services.raid:IsInRun(player) and alive(player)
end

local buildPhase: (Run) -> ()
local conclude: (Run) -> ()

local function afterCommit(run: Run, player: Player, transition: string?)
	local inst = run.inst
	run.services.awards:Track(player, run.guid, 1, run.def.id)
	local mine = inst.contributions[player.UserId] or 0
	run.folder:SetAttribute("Contributions_" .. player.UserId, mine)
	run.services.notify:FireClient(
		player,
		Text.format("DistrictEvent.Credit", { name = run.def.name, count = mine }),
		"good"
	)
	if transition == "phase" then
		run.hooks.emit(run.def.id, run.guid, inst.phase, "phase")
		buildPhase(run)
	elseif transition == "success" then
		conclude(run)
	end
end

-- One verified target of phase `index` by `player`.
local function credit(run: Run, player: Player, index: number, target: string): boolean
	if not live(run, index) or not eligible(run, player) then
		return false
	end
	local ok, transition = Rules.commit(run.inst, player.UserId, index, target, os.time())
	if ok then
		afterCommit(run, player, transition)
	end
	return ok
end

-- Kills from CombatService:OnKilled (WorldService forwards them).
function Field.killed(humanoid: Humanoid, killer: Player?)
	local handler = kills[humanoid]
	if handler and killer then
		kills[humanoid] = nil
		handler(killer)
	end
end

local function guardTypeFor(def: Events047.Def, index: number): string?
	local encounter = def.encounter
	if def.chain and def.predecessors then
		local predecessor = Events047.ById[def.predecessors[index] or def.predecessors[1]]
		encounter = predecessor and predecessor.encounter
	end
	if encounter and Guards[encounter.enemy] then
		return encounter.enemy -- 0.47 E seams (OB-E-08): the named GDE.Enemy type itself
	end
	local enemy = encounter and Catalog.Enemies[encounter.enemy]
	return enemy and AuthoredWorld.enemyTypes[enemy.mechanic]
end

local function protectedAt(center: Vector3): boolean
	for _, part in CollectionService:GetTagged(MapTags.Channel) do
		if part:IsA("BasePart") and (part.Position - center).Magnitude <= Tuning.ProtectedRadius then
			return true
		end
	end
	for _, item in workspace:GetDescendants() do
		if item:IsA("SpawnLocation") and (item.Position - center).Magnitude <= Tuning.ProtectedRadius then
			return true
		end
	end
	return false
end

-- Window-gated fixtures (seal points, ward posts): telegraphed by glowing.
local function windowed(run: Run, index: number, parts: { BasePart })
	task.spawn(function()
		while live(run, index) do
			local open = Rules.windowOpen(run.inst.startsAt, os.time())
			for _, part in parts do
				if part.Parent then
					part.Material = if open then Enum.Material.Neon else Enum.Material.SmoothPlastic
					part.Color = if open then COLORS.live else COLORS.fixture
				end
			end
			task.wait(0.5)
		end
	end)
end

local verbs: { [string]: (Run, number, Vector3, Folder) -> () } = {}

verbs.rescue = function(run, index, center, parent)
	local n = run.inst.required
	local carrying: { [Player]: number } = {}
	local stranded: { [number]: { part: BasePart, prompt: ProximityPrompt } } = {}
	local function putBack(i: number)
		local entry = stranded[i]
		if entry and entry.part.Parent then
			entry.prompt.Enabled = true
			entry.part.Transparency = 0
		end
	end
	for i = 1, n do
		local part: BasePart, prompt: ProximityPrompt
		part, prompt = fixture(
			parent,
			"Stranded",
			ring(center, i, n, Tuning.FixtureRing),
			COLORS.live,
			Text.get("DistrictEvent.Prompt.PickUp"),
			Text.get("DistrictEvent.Object.Stranded"),
			1,
			function(player)
				if not live(run, index) or not eligible(run, player) or not prompt.Enabled then
					return
				end
				if carrying[player] then
					notify(run, player, Text.get("DistrictEvent.CarryingAlready"))
					return
				end
				carrying[player] = i
				prompt.Enabled = false
				part.Transparency = 0.7
			end
		)
		stranded[i] = { part = part, prompt = prompt }
	end
	-- a carrier who dies, leaves the run or the server puts it back
	task.spawn(function()
		while live(run, index) do
			for player, i in table.clone(carrying) do
				if player.Parent == nil or not eligible(run, player) then
					carrying[player] = nil
					putBack(i)
				end
			end
			task.wait(1)
		end
	end)
	fixture(
		parent,
		"SafePoint",
		center + Vector3.new(0, 0, Tuning.FixtureRing * 1.6),
		COLORS.done,
		Text.get("DistrictEvent.Prompt.BringToSafety"),
		Text.get("DistrictEvent.Object.SafePoint"),
		1,
		function(player)
			local i = carrying[player]
			if not i then
				notify(run, player, Text.get("DistrictEvent.NothingToBring"))
				return
			end
			if credit(run, player, index, `rescue:{i}`) then
				carrying[player] = nil
				local entry = stranded[i]
				if entry and entry.part.Parent then
					entry.part:Destroy()
				end
			end
		end
	)
end

verbs.restoration = function(run, index, center, parent)
	local n = run.inst.required
	local holding: { [number]: boolean } = {}
	fixture(
		parent,
		"Parts",
		center,
		COLORS.fixture,
		Text.get("DistrictEvent.Prompt.TakePart"),
		Text.get("DistrictEvent.Object.Parts"),
		1,
		function(player)
			if not live(run, index) or not eligible(run, player) then
				return
			end
			if holding[player.UserId] then
				notify(run, player, Text.get("DistrictEvent.CarryingAlready"))
				return
			end
			holding[player.UserId] = true
		end
	)
	for i = 1, n do
		fixture(
			parent,
			"Broken",
			ring(center, i, n, Tuning.FixtureRing),
			COLORS.hazard,
			Text.get("DistrictEvent.Prompt.Repair"),
			Text.get("DistrictEvent.Object.Broken"),
			3,
			function(player, part)
				if not holding[player.UserId] then
					notify(run, player, Text.get("DistrictEvent.NothingToBring"))
					return
				end
				if credit(run, player, index, `repair:{i}`) then
					holding[player.UserId] = nil
					part:Destroy()
				end
			end
		)
	end
end

-- Window-gated points: seal points (containment) or ward posts (defense).
-- keys are this phase's unique target keys, one point each.
local function sealPoints(run: Run, index: number, center: Vector3, parent: Folder, keys: { string }, ward: boolean)
	local parts: { BasePart } = {}
	for _, key in keys do
		local slot = tonumber(string.match(key, "(%d+)$")) or 1
		local point = fixture(
			parent,
			if ward then "Ward" else "Seal",
			ring(center, slot, if ward then 6 else #keys, Tuning.FixtureRing * (if ward then 1.3 else 1)),
			COLORS.fixture,
			if ward then Text.get("DistrictEvent.Prompt.Brace") else Text.get("DistrictEvent.Prompt.Seal"),
			if ward then Text.get("DistrictEvent.Object.Ward") else Text.get("DistrictEvent.Object.SealPoint"),
			if ward then 3 else 2,
			function(player, part)
				if not live(run, index) or not eligible(run, player) then
					return
				end
				if not Rules.windowOpen(run.inst.startsAt, os.time()) then
					notify(run, player, Text.get("DistrictEvent.WaitWindow"))
					return
				end
				if credit(run, player, index, key) then
					part:Destroy()
				end
			end
		)
		table.insert(parts, point)
	end
	windowed(run, index, parts)
end

local function keyList(prefix: string, from: number, count: number): { string }
	local out: { string } = {}
	for i = from, from + count - 1 do
		table.insert(out, `{prefix}:{i}`)
	end
	return out
end

verbs.containment = function(run, index, center, parent)
	sealPoints(run, index, center, parent, keyList("seal", 1, run.inst.required), false)
end

verbs.defense = function(run, index, center, parent)
	local need = run.inst.required
	local guardType = guardTypeFor(run.def, index)
	local drawn: { { model: Model, home: Vector3 } } = {}
	if guardType and not protectedAt(center) then
		for _, model in CollectionService:GetTagged(MapTags.Guard) do
			if #drawn >= need then
				break
			end
			local humanoid = model:IsA("Model") and model:FindFirstChildOfClass("Humanoid")
			if
				humanoid
				and humanoid.Health > 0
				and model:IsDescendantOf(workspace)
				and model:GetAttribute("EnemyType") == guardType
				and model:GetAttribute("LegalHunt") == true
				and model:GetAttribute("Event047Drawn") == nil
				and (model:GetPivot().Position - center).Magnitude <= Tuning.DrawRadius
			then
				table.insert(drawn, { model = model :: Model, home = model:GetPivot().Position })
			end
		end
	end
	local wards = 0
	local function addWards(count: number)
		if count > 0 and live(run, index) then
			sealPoints(run, index, center, parent, keyList("ward", wards + 1, count), true)
			wards += count
		end
	end
	for i, entry in drawn do
		local model = entry.model
		local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
		model:SetAttribute("Event047Drawn", run.guid)
		run.services.ai:SetPost(model, ring(center, i, #drawn, Tuning.FixtureRing * 0.6))
		kills[humanoid] = function(player: Player)
			if not credit(run, player, index, `hostile:{i}`) then
				addWards(1) -- a kill that cannot count still leaves the phase finishable
			end
		end
		humanoid.Died:Once(function()
			task.delay(0.5, function()
				if kills[humanoid] then -- died without a reported killer
					kills[humanoid] = nil
					addWards(1)
				end
			end)
		end)
	end
	addWards(need - #drawn)
	table.insert(run.cleanups, function()
		for _, entry in drawn do
			local model = entry.model
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if humanoid then
				kills[humanoid] = nil
			end
			if model.Parent and model:GetAttribute("Event047Drawn") == run.guid then
				model:SetAttribute("Event047Drawn", nil)
				run.services.ai:SetPost(model, entry.home)
			end
		end
	end)
end

verbs.traversal = function(run, index, center, parent)
	local n = run.inst.required
	local prompts: { ProximityPrompt } = {}
	local parts: { BasePart } = {}
	local heading = run.rng:NextNumber(0, math.pi * 2)
	for i = 1, n do
		local step = Vector3.new(math.cos(heading), 0, math.sin(heading)) * (i * 11)
		local side = Vector3.new(-math.sin(heading), 0, math.cos(heading)) * (if i % 2 == 0 then 5 else -5)
		local at = center + step + side
		local marker, prompt = fixture(
			parent,
			"Marker",
			ground(at) or at,
			COLORS.fixture,
			Text.get("DistrictEvent.Prompt.Reach"),
			Text.get("DistrictEvent.Object.Marker"),
			0.3,
			function(player, part)
				if credit(run, player, index, `marker:{i}`) then
					part.Color = COLORS.done
					prompts[i].Enabled = false
					if prompts[i + 1] then
						prompts[i + 1].Enabled = true
						parts[i + 1].Material = Enum.Material.Neon
						parts[i + 1].Color = COLORS.live
					end
				end
			end
		)
		prompt.Enabled = i == 1
		if i == 1 then
			marker.Material = Enum.Material.Neon
			marker.Color = COLORS.live
		end
		prompts[i] = prompt
		parts[i] = marker
	end
end

verbs.investigation = function(run, index, center, parent)
	local right = run.rng:NextInteger(1, 3)
	for i = 1, 3 do
		local part = fixture(
			parent,
			"Clue",
			ring(center, i, 3, Tuning.FixtureRing),
			COLORS.fixture,
			Text.get("DistrictEvent.Prompt.Inspect"),
			Text.get("DistrictEvent.Object.Clue"),
			1.5,
			function(player)
				if not live(run, index) or not eligible(run, player) then
					return
				end
				local now = os.time()
				if Rules.lockedOut(run.inst, player.UserId, now) then
					notify(run, player, Text.get("DistrictEvent.LockedOut"))
				elseif i ~= right then
					Rules.wrong(run.inst, player.UserId, now)
					notify(run, player, Text.get("DistrictEvent.WrongTarget"))
				else
					for k = 1, run.inst.required do
						credit(run, player, index, `true:{k}`)
					end
				end
			end
		)
		if i == right then
			-- the tell: a faint glint above the true source [DEFAULT]
			local glint = Build.part(
				parent,
				"Tell",
				Vector3.new(0.6, 0.6, 0.6),
				part.CFrame + Vector3.new(0, 2.2, 0),
				COLORS.live,
				Enum.Material.Neon
			)
			glint.Shape = Enum.PartType.Ball
			glint.CanCollide, glint.CanQuery, glint.CanTouch = false, false, false
			glint.Transparency = 0.35
		end
	end
end

verbs.purification = function(run, index, center, parent)
	local n = run.inst.required
	for i = 1, n do
		fixture(
			parent,
			"Node",
			ring(center, i, n, Tuning.FixtureRing),
			Color3.fromRGB(120, 60, 150),
			Text.get("DistrictEvent.Prompt.Cleanse"),
			Text.get("DistrictEvent.Object.Node"),
			2,
			function(player, part)
				if not live(run, index) or not eligible(run, player) then
					return
				end
				local ok, transition, stage = Rules.purifyPass(run.inst, player.UserId, index, `node:{i}`, os.time())
				if not ok then
					return
				end
				if stage == "first" then
					part.Color = Color3.fromRGB(190, 170, 220)
					notify(run, player, Text.get("DistrictEvent.FirstPass"))
				elseif part.Parent then
					part:Destroy()
				end
				afterCommit(run, player, transition)
			end
		)
	end
end

verbs.escort = function(run, index, center, parent)
	local control = EscortControl.new()
	local config = { inactiveSeconds = EscortTuning.InactiveSeconds }
	local heading = run.rng:NextNumber(0, math.pi * 2)
	local goalAt = center + Vector3.new(math.cos(heading), 0, math.sin(heading)) * Tuning.EscortDistance
	local goal = (ground(goalAt) or goalAt) + Vector3.new(0, 1, 0)
	local moving = false
	local arrivals = 0
	local function candidate(player: Player, cart: BasePart): EscortControl.Candidate
		local ok = eligible(run, player)
		return {
			eligible = ok,
			ready = ok,
			near = ok and MovementGuard.withinRange(player, cart.Position, EscortTuning.ControlRange),
			inArea = ok and MovementGuard.withinRange(player, cart.Position, EscortTuning.AreaRadius),
		}
	end
	local function resolve(cart: BasePart): Player?
		local candidates: { [number]: EscortControl.Candidate } = {}
		for _, player in Players:GetPlayers() do
			candidates[player.UserId] = candidate(player, cart)
		end
		local before = control.driver
		local driver, released = EscortControl.update(control, candidates, os.clock(), config)
		if released and before then
			local old = Players:GetPlayerByUserId(before)
			if old then
				notify(run, old, Text.get("DistrictEvent.EscortLost"))
			end
		end
		return if driver then Players:GetPlayerByUserId(driver) else nil
	end
	local marker = Build.part(parent, "Destination", Vector3.new(6, 0.4, 6), CFrame.new(goal), COLORS.done)
	marker.CanCollide = false
	fixture(
		parent,
		"Cart",
		center,
		COLORS.live,
		Text.get("DistrictEvent.Prompt.Escort"),
		Text.get("DistrictEvent.Object.Cart"),
		1,
		function(player, cart)
			if not live(run, index) then
				return
			end
			if not EscortControl.claim(control, player.UserId, candidate(player, cart), os.clock()) then
				if control.driver and control.driver ~= player.UserId then
					notify(run, player, Text.get("DistrictEvent.EscortTaken"))
				end
				return
			end
			notify(run, player, Text.get("DistrictEvent.EscortYou"))
			if moving then
				return
			end
			moving = true
			task.spawn(function()
				local from = cart.Position
				local steps = math.max(1, math.ceil((goal - from).Magnitude / 4))
				for step = 1, steps do
					local driver = resolve(cart)
					while
						live(run, index)
						and not (driver and MovementGuard.withinRange(driver, cart.Position, EscortTuning.ControlRange))
					do
						task.wait(0.25)
						driver = resolve(cart)
					end
					if not live(run, index) or not cart.Parent then
						return
					end
					cart.Position = from:Lerp(goal, step / steps)
					task.wait(0.6)
				end
				local driver = resolve(cart)
				if driver and MovementGuard.withinRange(driver, cart.Position, EscortTuning.ControlRange) then
					arrivals += 1
					credit(run, driver, index, `escort:{arrivals}`)
				end
				if cart.Parent then
					cart.Position = from -- another arrival when the phase needs more than one
				end
				control.driver = nil
				moving = false
			end)
		end
	)
end

local function clearPhase(run: Run)
	for _, cleanup in run.cleanups do
		cleanup()
	end
	table.clear(run.cleanups)
	if run.phaseFolder then
		run.phaseFolder:Destroy()
		run.phaseFolder = nil
	end
end

buildPhase = function(run: Run)
	clearPhase(run)
	local index = run.inst.phase
	local phase = run.def.phases[index]
	local folder = Instance.new("Folder")
	folder.Name = `Phase{index}`
	folder.Parent = run.folder
	run.phaseFolder = folder
	run.folder:SetAttribute("Phase", index)
	run.folder:SetAttribute("Verb", phase.verb)
	run.folder:SetAttribute("VariantAction", phase.objective)
	run.folder:SetAttribute("Required", run.inst.required)
	verbs[phase.verb](run, index, run.positions[index], folder)
	if index > 1 then
		run.services.announce(
			Text.format(
				"DistrictEvent.Phase",
				{ name = run.def.name, phase = index, phases = #run.def.phases, objective = phase.objective }
			),
			"info"
		)
	end
end

local function attributeName(district: string): string
	return "DistrictState_" .. string.gsub(district, "%.", "_")
end

-- The district's extraction gate windows (catalog gateSignals of variants in it).
local function gateVariant(def: Events047.Def, district: string): any
	local signals: { any } = {}
	for _, event in Catalog.Events do
		for _, variant in event.variants or {} do
			if variant.district == district then
				for _, signal in variant.gateSignals or {} do
					table.insert(signals, signal)
				end
			end
		end
	end
	return { region = def.region, district = district, gateSignals = signals }
end

local function aftermath(run: Run)
	local now = os.time()
	for _, effect in Rules.aftermath(run.inst) do
		local at = Field.sitePosition(effect.site)
		workspace:SetAttribute(attributeName(effect.district), effect.state)
		table.insert(run.districts, effect.district)
		if not at then
			continue
		end
		if effect.state == "Restored" then
			local strip =
				Build.part(run.folder, "RouteRestored", Vector3.new(4, 0.3, 24), CFrame.new(at), COLORS.restored)
			strip.Material = Enum.Material.Neon
			strip.CanCollide = false
			Build.sign(strip, Text.get("DistrictEvent.Sign.Restored"), COLORS.restored)
			table.insert(run.marks, strip)
			local gate = run.services.extraction:EventWindow(
				gateVariant(run.def, effect.district),
				run.guid,
				now + effect.seconds
			)
			gate(true)
			table.insert(run.gates, gate)
		else
			local zone = Build.part(
				run.folder,
				"HazardZone",
				Vector3.new(0.4, 20, 20),
				CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2),
				COLORS.hazard,
				Enum.Material.Neon
			)
			zone.Shape = Enum.PartType.Cylinder
			zone.Transparency = 0.6
			zone.CanCollide, zone.CanQuery, zone.CanTouch = false, false, false
			Build.sign(zone, Text.get("DistrictEvent.Sign.Hazard"), COLORS.hazard)
			local detour = Build.part(
				run.folder,
				"SafeDetour",
				Vector3.new(1, 4, 1),
				CFrame.new(at + Vector3.new(16, 2, 0)),
				COLORS.restored
			)
			detour.CanCollide = false
			Build.sign(detour, Text.get("DistrictEvent.Sign.Detour"), COLORS.restored)
			table.insert(run.marks, zone)
			table.insert(run.marks, detour)
		end
	end
end

conclude = function(run: Run)
	if run.folder:GetAttribute("Concluded") then
		return
	end
	run.folder:SetAttribute("Concluded", true)
	clearPhase(run)
	local inst, def = run.inst, run.def
	local outcome = if inst.state == "Succeeded" then "success" else "failure"
	run.folder:SetAttribute("Outcome", outcome)
	-- settle only committed contributions, once (receipt activity:<guid>)
	local ids, rewarded = Rules.settle(inst)
	local region = Regions.ById[def.region]
	local bonus = if rewarded
		then EventReward.forAll(def.rewardPool, ids, run.rng, if region then region.tier else 1)
		else nil
	-- 0.47 E special loot (FA-0.47-05): a named relic of this event (the
	-- Hourglass of Eternity at GDE.Event.M.D05) is one exceptional roll per
	-- eligible contributor; a winner gets it instead of the district item
	if bonus and FeatureFlags.isEnabled("SpecialLoot047") then
		for userId, id in SpecialLoot.eventRelics(def.id, ids, run.rng) do
			bonus[userId] = id
		end
	end
	run.services.awards:Close(run.guid, 1, def.id, "WorldEvent", ids, nil, 0, bonus)
	aftermath(run)
	run.hooks.finished(def, outcome, run.guid)
	run.hooks.emit(def.id, run.guid, inst.phase, outcome)
	local district = FieldEvents.districtName(def.district)
	local fields = { name = def.name, district = district }
	local message = if outcome == "success"
		then Text.format("DistrictEvent.Succeeded", fields)
		elseif inst.reason == "empty" or inst.reason == "closed" then Text.format(
			"DistrictEvent.Abandoned",
			fields
		)
		else Text.format("DistrictEvent.Failed", fields)
	run.services.announce(message, "info")
end

local function finish(run: Run)
	runs[run.guid] = nil
	clearPhase(run)
	for _, gate in run.gates do
		gate(false)
	end
	for _, district in run.districts do
		local name = attributeName(district)
		if workspace:GetAttribute(name) ~= nil then
			workspace:SetAttribute(name, nil)
		end
	end
	local hadAftermath = #run.marks > 0
	run.folder:Destroy()
	run.hooks.emit(run.def.id, run.guid, run.inst.phase, "ended")
	run.hooks.release(run.guid)
	if hadAftermath then
		run.services.announce(
			Text.format(
				"DistrictEvent.Ended",
				{ name = run.def.name, district = FieldEvents.districtName(run.def.district) }
			),
			"info"
		)
	end
end

-- Starts `def` now until `endsAt`. Returns the event instance id (the
-- receipt guid) or nil when a phase site has no position in this place.
function Field.start(def: Events047.Def, endsAt: number, services: any, hooks: Hooks): string?
	local now = os.time()
	if now >= endsAt then
		return nil
	end
	local positions: { Vector3 } = {}
	for i, phase in def.phases do
		local at = Field.sitePosition(phase.site)
		if not at then
			return nil
		end
		positions[i] = at
	end
	local guid = HttpService:GenerateGUID(false)
	local root = workspace:FindFirstChild("AuthoredEvents")
	if not root then
		local created = Instance.new("Folder")
		created.Name = "AuthoredEvents"
		created.Parent = workspace
		root = created
	end
	local folder = Instance.new("Folder")
	folder.Name = def.name
	folder:SetAttribute("ActivityId", def.id)
	folder:SetAttribute("ActivityGuid", guid)
	folder:SetAttribute("District", def.district)
	folder:SetAttribute("Kind", def.kind)
	folder:SetAttribute("Objective", def.phases[1].objective)
	folder:SetAttribute("EndsAt", endsAt)
	folder:SetAttribute("Phases", #def.phases)
	local origins = if hooks.origins then hooks.origins(def) else nil
	if origins then
		folder:SetAttribute("Origins", table.concat(origins, ",")) -- chain state per phase
	end
	folder.Parent = root
	local run: Run = {
		def = def,
		inst = Rules.start(def, guid, now, endsAt, inRunCount(services), origins),
		guid = guid,
		folder = folder,
		phaseFolder = nil,
		positions = positions,
		cleanups = {},
		marks = {},
		gates = {},
		districts = {},
		services = services,
		hooks = hooks,
		rng = Random.new(now + #def.id),
	}
	runs[guid] = run
	hooks.emit(def.id, guid, 1, "started")
	services.announce(
		Text.format(
			"DistrictEvent.Started",
			{ name = def.name, district = FieldEvents.districtName(def.district), objective = def.phases[1].objective }
		),
		"info"
	)
	buildPhase(run)
	task.spawn(function()
		while runs[guid] == run do
			local transition = Rules.tick(run.inst, os.time(), inRunCount(services))
			if transition == "failure" then
				conclude(run)
			elseif transition == "ended" then
				finish(run)
				break
			end
			task.wait(1)
		end
	end)
	return guid
end

-- Server closing: stop every active event and settle committed contributions.
function Field.closeAll()
	for _, run in table.clone(runs) do
		if Rules.close(run.inst, os.time()) then
			conclude(run)
		end
	end
end

-- Studio / tests: the running instances (guid -> event id, state, phase).
function Field.snapshot(): { [string]: { eventId: string, state: string, phase: number, required: number, done: number } }
	local out = {}
	for guid, run in runs do
		out[guid] = {
			eventId = run.def.id,
			state = run.inst.state,
			phase = run.inst.phase,
			required = run.inst.required,
			done = run.inst.done,
		}
	end
	return out
end

return table.freeze(Field)
