--!strict
-- 0.47 D02: the physical side of the 180 new authored quests (Config/Quests047,
-- flag Quests047). QuestService owns every quest record; this service only
-- builds the sites in the region's map and turns what the server observes
-- into step proofs (QuestService:RecordQuest047). No remotes: every action is
-- a server-checked ProximityPrompt (Util/Prompts), a utility spell landing on
-- a fixture (FixtureService:OnUsed), a kill (CombatService:OnKilled) or a
-- position the server measures. Rules: Shared/Util/QuestRules047.
--
-- Site frame: a placed GDE.Site anchor (exploration lane, Util/ExploreWorld:
-- in front of the site's door, facing out) if one exists, else a ring
-- around the district's route anchor (QuestRules047.siteOffset, world
-- axes). Prop offsets are in that frame, so on an explored site they stand
-- on the site's own lane and the sealed archive lies further out, never
-- inside the site building.
-- Props are per player and per current step (others never see their prompts:
-- AuthoredQuestPrompt + QuestId/RequirementId, QuestController); the sealed
-- archive of a recover step is one shared building per quest, broken into
-- through the ordinary BreakInService crime path (CrimeConsentService, Red).
--
-- Step mechanics and their failures:
--   identify  examine (clue) / commit; a wrong commit fails the attempt,
--             cooldown QuestRules047.IDENTIFY_COOLDOWN, candidates reshuffle
--   fixture   the step's own MagicFixture parts; the protected decoy or a
--             wrong order resets the set
--   route     start marker, then the waypoints in order within ROUTE_SECONDS;
--             timeout or death resets
--   defeat    "confront" spawns the encounter (AIService, legal hunt); it
--             despawns after DEFEAT_SECONDS or when its owner dies or leaves.
--             0.47 E seams (OB-E-04): a boss branch (GDE.Boss.NN) spawns
--             nothing: it commits when the player is an eligible contributor
--             of a successful defeat of that permanent boss
--             (EncounterService:OnSucceeded).
--   recover   legal: records permit (never while Red) then the attested copy;
--             criminal: the concealed original inside the broken-open archive
--             while Red. Same permit item, same proof (branch law).
--   present   civic record: refused while Red; the finale must be done
-- A step that hands out a permit creates it into the bag first (a full bag
-- refuses the step, nothing changes).

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Rules = require(Shared.Util.QuestRules047)
local QuestText = require(Shared.Util.QuestText)
local Regions = require(Shared.Config.Regions)
local Fixtures = require(Shared.Config.Fixtures)
local Bosses047 = require(Shared.Config.Bosses047)
local Util = script.Parent.Parent.Parent.Util
local Build = require(Util.Build)
local Prompts = require(Util.Prompts)

local DistrictQuestService = {}

local QuestService: any
local InventoryService: any
local StateService: any
local BreakInService: any
local AIService: any
local CombatService: any
local FixtureService: any
local RaidService: any
local EncounterService: any

local Notify = Net.get("Notify")

type Entry = { questId: string, instanceId: string, step: any }
type PropSet = {
	entry: Entry,
	folder: Folder,
	-- per-mechanic state
	answer: number?,
	hits: { [string]: { hits: { [number]: boolean }, next: number } },
	route: { next: number, startedAt: number }?,
	waypoints: { BasePart },
	enemy: Model?,
	spawnedAt: number?,
	boss: { id: string, branchId: string }?, -- 0.47 E seams: a boss branch waits for its defeat
}

local regionId: string? = nil
local root: Folder? = nil
local anchorParts: { [string]: BasePart } = {}
local sets: { [Player]: { [string]: PropSet } } = {}
local cooldowns: { [Player]: { [string]: number } } = {}
local permits: { [Player]: { [string]: string } } = {} -- recover step -> records permit receipt (legal)
local rooms: { [string]: Model } = {} -- recover step -> its sealed archive (shared)
type FixtureMeta = { player: Player, stepId: string, branchId: string, index: number, decoy: boolean }
local fixtureMeta: { [BasePart]: FixtureMeta } = setmetatable({}, { __mode = "k" }) :: any
type EnemyMeta = { player: Player, stepId: string, branchId: string }
local enemyMeta: { [Model]: EnemyMeta } = setmetatable({}, { __mode = "k" }) :: any

local STONE = Color3.fromRGB(150, 140, 126)
local WALL = Color3.fromRGB(175, 171, 160)
local WOOD = Color3.fromRGB(123, 92, 63)
local GLOW = Color3.fromRGB(120, 190, 255)
local DESK = Color3.fromRGB(96, 122, 150)

local function tell(player: Player, key: string, values: { [string]: any }?, kind: string?)
	Notify:FireClient(player, if values then Text.format(key, values) else Text.get(key), kind or "info")
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local part = character and character:FindFirstChild("HumanoidRootPart")
	return if part and part:IsA("BasePart") then part else nil
end

local function alive(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function isRed(player: Player): boolean
	return StateService ~= nil and StateService:IsRed(player) == true
end

---------------------------------------------------------------------------
-- Positions
---------------------------------------------------------------------------

local function indexAnchor(instance: Instance)
	local id = instance:GetAttribute("Anchor")
	if instance:IsA("BasePart") and typeof(id) == "string" and instance:GetAttribute("Quest047Prop") == nil then
		anchorParts[id] = instance
	end
end

-- Ground under a point: the first collidable surface below (a roof above the
-- district floor falls back to the floor height).
local function grounded(at: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = {}
	if root then
		table.insert(exclude, root)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	params.RespectCanCollide = true
	local hit = workspace:Raycast(at + Vector3.new(0, 60, 0), Vector3.new(0, -140, 0), params)
	if hit and hit.Position.Y <= at.Y + 6 then
		return hit.Position
	end
	return at
end

local ARCHIVE_OFFSET = Vector3.new(0, 0, -24)

-- The site frame and where its sealed archive stands in it (an explored
-- site's anchor may move the archive beside the props: ArchiveOffset).
local function siteBase(siteId: string): (CFrame?, Vector3)
	local placed = anchorParts[siteId]
	if placed and placed:IsDescendantOf(workspace) then
		local archive = placed:GetAttribute("ArchiveOffset")
		return CFrame.new(grounded(placed.Position)) * placed.CFrame.Rotation,
			if typeof(archive) == "Vector3" then archive else ARCHIVE_OFFSET
	end
	local district = Rules.districtOfSite(siteId)
	local route = district and anchorParts[district .. ".route"]
	if not route or not route:IsDescendantOf(workspace) then
		return nil, ARCHIVE_OFFSET
	end
	return CFrame.new(grounded(route.Position + Rules.siteOffset(siteId))), ARCHIVE_OFFSET
end

-- A prop position `offset` studs from the site frame (x along the site, -z out).
local function off(base: CFrame, offset: Vector3): Vector3
	return base:PointToWorldSpace(offset)
end

---------------------------------------------------------------------------
-- Props
---------------------------------------------------------------------------

local function prop(set: PropSet, name: string, at: Vector3, size: Vector3, color: Color3, anchorId: string?): Part
	local part = Build.part(set.folder, name, size, CFrame.new(at + Vector3.new(0, size.Y / 2, 0)), color)
	part:SetAttribute("Quest047Prop", true)
	if anchorId then
		part:SetAttribute("Anchor", anchorId) -- the client's opt-in waypoint (QuestController)
		CollectionService:AddTag(part, MapTags.Anchor)
	end
	return part
end

local function questPrompt(
	part: BasePart,
	stepId: string,
	questId: string,
	action: string,
	object: string,
	hold: number,
	key: Enum.KeyCode?
): ProximityPrompt
	local prompt = Prompts.create(part, {
		actionText = action,
		objectText = object,
		holdDuration = hold,
		maxDistance = 9,
		keyCode = key,
	})
	prompt:SetAttribute("QuestId", questId)
	prompt:SetAttribute("RequirementId", stepId)
	CollectionService:AddTag(prompt, "AuthoredQuestPrompt")
	return prompt
end

local function despawn(player: Player, stepId: string)
	local mine = sets[player]
	local set = mine and mine[stepId]
	if not set or not mine then
		return
	end
	mine[stepId] = nil
	if set.enemy and set.enemy.Parent then
		set.enemy:Destroy()
	end
	set.folder:Destroy()
end

local function cool(player: Player, stepId: string, seconds: number)
	cooldowns[player] = cooldowns[player] or {}
	cooldowns[player][stepId] = os.clock() + seconds
	despawn(player, stepId)
end

-- Commits a step for `player`: permit first (when the step hands one out),
-- then the proof through the quest owner. Returns whether it counted.
local function commit(player: Player, entry: Entry, fields: { [string]: any }, branchId: string?): boolean
	local step = entry.step
	local permit: string? = nil
	if step.evidence then
		local item = InventoryService:CreateIntoBag(player, step.evidence)
		if not item then
			tell(player, "DistrictQuest.BagFull", nil, "bad")
			return false
		end
		permit = item.uid
	end
	fields.red = isRed(player)
	if step.converge then
		fields.convergenceId = step.converge
	end
	local ok = QuestService:RecordQuest047(player, entry.questId, {
		characterId = player.UserId,
		questInstanceId = entry.instanceId,
		stepId = step.id,
		receiptId = HttpService:GenerateGUID(false),
		at = os.time(),
		branchId = branchId,
		fields = fields,
	}, permit)
	if not ok then
		if permit then
			InventoryService:TakeFromBag(player, permit) -- nothing granted without the proof
		end
		return false
	end
	-- 0.49 (F8): say what to do next (the mechanic, QuestText), not the step's lore
	local def = Rules.def(entry.questId)
	local nextStep: any = nil
	for _, other in QuestService:Quest047Steps(player) do
		if other.questId == entry.questId then
			nextStep = other.step
		end
	end
	if def and nextStep then
		tell(player, "Quest049.StepDone", { action = QuestText.step047(def, nextStep) }, "good")
	elseif def then
		tell(player, "Quest049.AllDone", { giver = def.giverName, title = def.title }, "good")
	else
		tell(player, "DistrictQuest.StepDone", { label = step.label }, "good")
	end
	despawn(player, step.id)
	return true
end

-- The entry if this is still the player's current step of that quest.
local function stillCurrent(player: Player, stepId: string): Entry?
	for _, entry in QuestService:Quest047Steps(player) do
		if entry.step.id == stepId then
			return entry
		end
	end
	return nil
end

---------------------------------------------------------------------------
-- Mechanics
---------------------------------------------------------------------------

local function buildIdentify(player: Player, set: PropSet, base: CFrame, mechanic: any, branchId: string)
	local entry = set.entry
	local count = mechanic.count or 3
	set.answer = Rules.identifyAnswer(math.random(1, 1000000), count)
	for i = 1, count do
		local at = off(base, Vector3.new((i - (count + 1) / 2) * 6, 0, 0))
		local part = prop(
			set,
			"Candidate",
			at,
			Vector3.new(2.5, 3, 2.5),
			STONE,
			if i == 1 then `{entry.step.id}@{player.UserId}` else nil
		)
		Build.sign(part, Text.format("DistrictQuest.Candidate", { n = i }), Color3.new(1, 1, 1))
		local examine =
			questPrompt(part, entry.step.id, entry.questId, Text.get("DistrictQuest.Examine"), mechanic.label, 1)
		Prompts.onTriggered(examine, function(who)
			if who ~= player or not set.answer then
				return
			end
			if i == set.answer then
				tell(player, "DistrictQuest.ClueTrue", { label = mechanic.label })
			else
				tell(player, "DistrictQuest.ClueFalse")
			end
		end)
		local choose =
			questPrompt(part, entry.step.id, entry.questId, mechanic.verb, mechanic.label, 1.5, Enum.KeyCode.F)
		Prompts.onTriggered(choose, function(who)
			local current = if who == player then stillCurrent(player, entry.step.id) else nil
			if not current or not set.answer then
				return
			end
			if i == set.answer then
				commit(player, current, { identified = true, candidate = i }, if branchId ~= "" then branchId else nil)
			else
				tell(player, "DistrictQuest.WrongPick", { seconds = Rules.IDENTIFY_COOLDOWN }, "bad")
				cool(player, entry.step.id, Rules.IDENTIFY_COOLDOWN)
			end
		end)
	end
end

local function buildFixture(player: Player, set: PropSet, base: CFrame, mechanic: any, branchId: string)
	local entry = set.entry
	local kind = mechanic.fixture
	local count = mechanic.count or 1
	set.hits[branchId] = { hits = {}, next = 1 }
	local function fixturePart(index: number, at: Vector3, decoy: boolean): Part
		local part = prop(
			set,
			if decoy then "Protected" else "Fixture",
			at,
			Vector3.new(2.5, 3, 2.5),
			if decoy then Color3.fromRGB(170, 70, 70) else Color3.fromRGB(110, 100, 160),
			if index == 1 and not decoy then `{entry.step.id}@{player.UserId}` else nil
		)
		part:SetAttribute("Fixture", kind)
		part:SetAttribute("Access", "public")
		if kind == "Restore" then
			part:SetAttribute("RepairSteps", if count > 1 then 1 else 3)
			part:SetAttribute("Broken", true)
		elseif kind == "Ground" then
			part:SetAttribute("Steps", 1)
		elseif kind == "Detect" then
			part:SetAttribute("Clue", if decoy then "DistrictQuest.ClueFalse" else "DistrictQuest.DetectClue")
		end
		Build.sign(
			part,
			if decoy
				then Text.get("DistrictQuest.Protected")
				else Text.format("DistrictQuest.FixtureSign", {
					spell = Text.get(Fixtures.Kinds[kind].sign),
					n = index,
				}),
			Color3.new(1, 1, 1)
		)
		fixtureMeta[part] =
			{ player = player, stepId = entry.step.id, branchId = branchId, index = index, decoy = decoy }
		return part
	end
	if kind == "Levitate" then
		-- three sockets; the object starts on A and is solved on C
		local model = Instance.new("Model")
		model.Name = "LiftPuzzle"
		model:SetAttribute("Solution", "C")
		for i, name in { "A", "B", "C" } do
			local socket = Build.part(
				model,
				name,
				Vector3.new(4, 0.5, 4),
				CFrame.new(off(base, Vector3.new((i - 2) * 8, 0.25, 0))),
				if name == "C" then GLOW else STONE
			)
			socket:SetAttribute("Quest047Prop", true)
		end
		model.Parent = set.folder
		local object = fixturePart(1, off(base, Vector3.new(-8, 0.5, 0)), false)
		object.Size = Vector3.new(2, 2, 2)
		object:SetAttribute("Sockets", "A,B,C")
		object:SetAttribute("Socket", 1)
		object.Parent = model
	else
		for i = 1, count do
			fixturePart(i, off(base, Vector3.new((i - (count + 1) / 2) * 6, 0, 0)), false)
		end
		if mechanic.decoy then
			fixturePart(count + 1, off(base, Vector3.new(0, 0, 7)), true)
		end
	end
	for part, meta in fixtureMeta do
		if meta.player == player and meta.stepId == entry.step.id and part:IsDescendantOf(set.folder) then
			CollectionService:AddTag(part, MapTags.MagicFixture)
		end
	end
end

local function onFixtureUsed(player: Player, kind: string, part: BasePart)
	local meta = fixtureMeta[part]
	if not meta or meta.player ~= player then
		return
	end
	local set = sets[player] and sets[player][meta.stepId]
	local entry = stillCurrent(player, meta.stepId)
	local state = set and set.hits[meta.branchId]
	if not set or not entry or not state then
		return
	end
	-- the cast must have finished the fixture's own task
	if kind == "Restore" and part:GetAttribute("Broken") ~= false then
		return
	elseif kind == "Ground" and part:GetAttribute("Charged") == true then
		return
	elseif kind == "Levitate" then
		local model = part.Parent
		if not model or model:GetAttribute("Solved") ~= true then
			return
		end
	end
	local mechanic = entry.step
	if meta.branchId ~= "" then
		for _, branch in entry.step.branches do
			if branch.id == meta.branchId then
				mechanic = branch
			end
		end
	end
	local outcome = Rules.fixtureHit(mechanic, state, meta.index, meta.decoy)
	if outcome == "reset" then
		tell(player, "DistrictQuest.FixtureReset", { label = mechanic.label }, "bad")
		cool(player, meta.stepId, 3)
	elseif outcome == "done" then
		commit(
			player,
			entry,
			{ fixturesDone = true, fixture = kind },
			if meta.branchId ~= "" then meta.branchId else nil
		)
	else
		local done = 0
		for _ in state.hits do
			done += 1
		end
		tell(
			player,
			"DistrictQuest.FixtureProgress",
			{ label = mechanic.label, done = done, count = mechanic.count or 1 }
		)
	end
end

-- A waypoint pad reached (Touched, or the tick's distance backstop).
local routeReach: (Player, PropSet, number) -> ()

local function buildRoute(player: Player, set: PropSet, base: CFrame, mechanic: any, branchId: string)
	local entry = set.entry
	local count = mechanic.count or 3
	local start = prop(set, "RouteStart", base.Position, Vector3.new(3, 1, 3), GLOW, `{entry.step.id}@{player.UserId}`)
	Build.sign(start, mechanic.label, Color3.new(1, 1, 1))
	for i = 1, count do
		local angle = math.rad(i * 70)
		local at = grounded(off(base, Vector3.new(math.cos(angle) * (10 + i * 8), 0, math.sin(angle) * (10 + i * 8))))
		local marker = prop(set, "Waypoint", at, Vector3.new(4, 0.4, 4), GLOW)
		marker.Material = Enum.Material.Neon
		marker.CanCollide = false
		marker.Transparency = 0.4
		Build.sign(marker, Text.format("DistrictQuest.Waypoint", { n = i }), GLOW)
		table.insert(set.waypoints, marker)
		marker.Touched:Connect(function(hit: BasePart)
			local character = player.Character
			if character and hit:IsDescendantOf(character) then
				routeReach(player, set, i)
			end
		end)
	end
	local begin = questPrompt(start, entry.step.id, entry.questId, mechanic.verb, mechanic.label, 1)
	Prompts.onTriggered(begin, function(who)
		if who ~= player or not stillCurrent(player, entry.step.id) then
			return
		end
		set.route = { next = 1, startedAt = os.clock() }
		for _, marker in set.waypoints do
			marker.Transparency = 0.4
		end
		tell(
			player,
			"DistrictQuest.RouteStarted",
			{ label = mechanic.label, count = count, seconds = Rules.ROUTE_SECONDS }
		)
	end)
	set.folder:SetAttribute("RouteBranch", branchId)
end

routeReach = function(player: Player, set: PropSet, index: number)
	local state = set.route
	local target = set.waypoints[index]
	if not state or not target or index ~= state.next then
		return
	end
	local mechanic = set.entry.step
	local branchId = set.folder:GetAttribute("RouteBranch")
	if typeof(branchId) == "string" and branchId ~= "" then
		for _, branch in set.entry.step.branches do
			if branch.id == branchId then
				mechanic = branch
			end
		end
	end
	local outcome = Rules.routeReach(mechanic, state, index, os.clock())
	if outcome == "done" then
		set.route = nil
		local entry = stillCurrent(player, set.entry.step.id)
		if entry then
			commit(
				player,
				entry,
				{ routeDone = true },
				if typeof(branchId) == "string" and branchId ~= "" then branchId else nil
			)
		end
	elseif outcome == "progress" then
		target.Transparency = 0.85
		tell(player, "DistrictQuest.RouteProgress", { done = state.next - 1, count = mechanic.count or 3 })
	elseif outcome == "expired" then
		set.route = nil
		tell(player, "DistrictQuest.RouteFailed", nil, "bad")
	end
end

-- Timer, death and a distance backstop for the waypoint pads (Touched is the main signal).
local function routeTick(player: Player, set: PropSet)
	local state = set.route
	local body = rootOf(player)
	if not state or not body then
		return
	end
	if not alive(player) then
		set.route = nil
		tell(player, "DistrictQuest.RouteFailed", nil, "bad")
		return
	end
	if os.clock() - state.startedAt > Rules.ROUTE_SECONDS then
		set.route = nil
		tell(player, "DistrictQuest.RouteFailed", nil, "bad")
		return
	end
	local target = set.waypoints[state.next]
	if target then
		local flat = Vector3.new(target.Position.X - body.Position.X, 0, target.Position.Z - body.Position.Z)
		if flat.Magnitude <= Rules.WAYPOINT_RADIUS then
			routeReach(player, set, state.next)
		end
	end
end

local function buildDefeat(player: Player, set: PropSet, base: CFrame, mechanic: any, branchId: string)
	local entry = set.entry
	local boss = if mechanic.boss then Bosses047.ById[mechanic.enemyType] else nil
	if boss then
		-- 0.47 E seams (OB-E-04): the permanent boss itself, at its own arena
		local marker = prop(set, "BossBranch", base.Position, Vector3.new(3, 1, 3), Color3.fromRGB(150, 60, 160))
		Build.sign(marker, Text.format("DistrictQuest.BossBranch", { boss = boss.name }), Color3.new(1, 1, 1))
		set.boss = { id = boss.id, branchId = branchId }
		return
	end
	local altar = prop(
		set,
		"Manifestation",
		base.Position,
		Vector3.new(3, 1, 3),
		Color3.fromRGB(150, 60, 160),
		if branchId == "" then `{entry.step.id}@{player.UserId}` else nil
	)
	Build.sign(altar, mechanic.label, Color3.new(1, 1, 1))
	local confront = questPrompt(altar, entry.step.id, entry.questId, mechanic.verb, mechanic.label, 1.5)
	Prompts.onTriggered(confront, function(who)
		if who ~= player or set.enemy or not stillCurrent(player, entry.step.id) or not AIService then
			return
		end
		local model = AIService:Spawn(mechanic.enemyType, off(base, Vector3.new(0, 3, 8)))
		if not model then
			return
		end
		model:SetAttribute("Quest047Step", entry.step.id)
		enemyMeta[model] = { player = player, stepId = entry.step.id, branchId = branchId }
		set.enemy = model
		set.spawnedAt = os.clock()
		tell(player, "DistrictQuest.Confronted", { label = mechanic.label })
	end)
end

local function defeatTick(player: Player, set: PropSet)
	local enemy = set.enemy
	if not enemy then
		return
	end
	if not enemy.Parent then
		set.enemy = nil
		return
	end
	if not alive(player) or os.clock() - (set.spawnedAt or 0) > Rules.DEFEAT_SECONDS then
		enemy:Destroy()
		set.enemy = nil
		tell(player, "DistrictQuest.EncounterFled", nil, "bad")
	end
end

local function onKilled(humanoid: Humanoid, killer: Player?)
	local model = humanoid.Parent
	local meta = if model and model:IsA("Model") then enemyMeta[model] else nil
	if not meta or not killer then
		return
	end
	-- the owner, or a squadmate on the same step (the owner's quest owner shares credit)
	local entry = stillCurrent(killer, meta.stepId)
	if entry then
		commit(
			killer,
			entry,
			{ encounterKilled = true, enemyType = model and model:GetAttribute("EnemyType") },
			if meta.branchId ~= "" then meta.branchId else nil
		)
	end
end

-- recover: the shared sealed archive of one quest (Cottage rules: break-in
-- hold, reset timer, crime and Red through BreakInService).
local function ensureRoom(entry: Entry, base: CFrame, archive: Vector3): Model?
	local existing = rooms[entry.step.id]
	if existing and existing.Parent then
		return existing
	end
	-- the door (+z local) faces the props (default: the 0.47 D02 layout)
	local at = base:PointToWorldSpace(archive)
	local frame = CFrame.lookAt(at, at + (at - base.Position))
	local model = Instance.new("Model")
	model.Name = "Sealed archive"
	model:SetAttribute("BuildingType", "Cottage")
	model:SetAttribute("Quest047Archive", entry.step.id)
	local function wall(name: string, offset: Vector3, size: Vector3, color: Color3)
		local part = Build.part(model, name, size, frame * CFrame.new(offset), color)
		part:SetAttribute("Quest047Prop", true)
	end
	wall("Floor", Vector3.new(0, -0.25, 0), Vector3.new(18, 0.5, 16), STONE)
	wall("Roof", Vector3.new(0, 9.5, 0), Vector3.new(19, 1, 17), WOOD)
	for _, side in { -1, 1 } do
		wall("Wall", Vector3.new(side * 9, 4.5, 0), Vector3.new(1, 9, 16), WALL)
		wall("Front", Vector3.new(side * 6, 4.5, 8), Vector3.new(6, 9, 1), WALL)
	end
	wall("Back", Vector3.new(0, 4.5, -8), Vector3.new(18, 9, 1), WALL)
	wall("Door", Vector3.new(0, 4, 8), Vector3.new(6, 8, 1), WOOD)
	local cache = Build.part(model, "Concealed original", Vector3.new(2, 1.5, 2), frame * CFrame.new(0, 0.75, -4), WOOD)
	cache:SetAttribute("Quest047Prop", true)
	Build.sign(cache, Text.get("DistrictQuest.SealedArchive"), Color3.fromRGB(255, 210, 160))
	local take =
		questPrompt(cache, entry.step.id, entry.questId, Text.get("DistrictQuest.TakeOriginal"), entry.step.label, 2)
	Prompts.onTriggered(take, function(player)
		local current = stillCurrent(player, entry.step.id)
		if not current or not BreakInService then
			return
		end
		local building = BreakInService:GetBuildingOf(cache)
		local open = building ~= nil and BreakInService:IsOpen(building) == true
		if not open or not isRed(player) or RaidService:IsPolice(player) then
			tell(player, "DistrictQuest.SealedRefused", nil, "bad")
			return
		end
		commit(player, current, { buildingOpen = true, archive = entry.step.id }, "covert")
	end)
	model.Parent = root
	CollectionService:AddTag(model, MapTags.Building)
	rooms[entry.step.id] = model
	return model
end

local function buildRecover(player: Player, set: PropSet, base: CFrame, archive: Vector3)
	local entry = set.entry
	ensureRoom(entry, base, archive)
	local desk = prop(
		set,
		"RecordsDesk",
		off(base, Vector3.new(12, 0, 0)),
		Vector3.new(4, 3, 2),
		DESK,
		`{entry.step.id}@{player.UserId}`
	)
	Build.sign(desk, Text.get("DistrictQuest.RecordsDesk"), Color3.new(1, 1, 1))
	local request =
		questPrompt(desk, entry.step.id, entry.questId, Text.get("DistrictQuest.RequestPermit"), entry.step.label, 1.5)
	Prompts.onTriggered(request, function(who)
		if who ~= player or not stillCurrent(player, entry.step.id) then
			return
		end
		if isRed(player) then
			tell(player, "DistrictQuest.PermitRefusedRed", nil, "bad")
			return
		end
		permits[player] = permits[player] or {}
		permits[player][entry.step.id] = permits[player][entry.step.id] or HttpService:GenerateGUID(false)
		tell(player, "DistrictQuest.PermitGranted", nil, "good")
	end)
	local copy = prop(set, "AttestedCopy", off(base, Vector3.new(18, 0, 0)), Vector3.new(2, 1.5, 2), DESK)
	local collect =
		questPrompt(copy, entry.step.id, entry.questId, Text.get("DistrictQuest.CollectCopy"), entry.step.label, 3)
	Prompts.onTriggered(collect, function(who)
		local current = if who == player then stillCurrent(player, entry.step.id) else nil
		if not current then
			return
		end
		local receipt = permits[player] and permits[player][entry.step.id]
		if not receipt then
			tell(player, "DistrictQuest.NeedPermit", nil, "bad")
			return
		end
		if isRed(player) then
			tell(player, "DistrictQuest.PermitRefusedRed", nil, "bad")
			return
		end
		if commit(player, current, { authorizationReceiptId = receipt }, "permit") then
			permits[player][entry.step.id] = nil
		end
	end)
end

local function buildPresent(player: Player, set: PropSet, base: CFrame)
	local entry = set.entry
	local stone =
		prop(set, "ChronicleStone", base.Position, Vector3.new(3, 4, 1.5), STONE, `{entry.step.id}@{player.UserId}`)
	Build.sign(stone, Text.get("DistrictQuest.ChronicleStone"), Color3.new(1, 1, 1))
	local record = questPrompt(stone, entry.step.id, entry.questId, entry.step.verb, entry.step.label, 2)
	Prompts.onTriggered(record, function(who)
		local current = if who == player then stillCurrent(player, entry.step.id) else nil
		if not current then
			return
		end
		if isRed(player) then
			tell(player, "DistrictQuest.RecordRefusedRed", nil, "bad")
			return
		end
		if not QuestService:QuestDone(player, entry.step.record) then
			tell(player, "DistrictQuest.RecordMissing", nil, "bad")
			return
		end
		commit(player, current, { recordDone = true, record = entry.step.record })
	end)
end

local BUILDERS: { [string]: (Player, PropSet, CFrame, any, string) -> () } = {
	identify = buildIdentify,
	fixture = buildFixture,
	route = buildRoute,
	defeat = buildDefeat,
}

local function spawnSet(player: Player, entry: Entry): PropSet?
	local base, archive = siteBase(entry.step.site)
	if not base or not root then
		return nil
	end
	local folder = Instance.new("Folder")
	folder.Name = `{entry.step.id}@{player.UserId}`
	folder.Parent = root
	local set: PropSet = { entry = entry, folder = folder, hits = {}, waypoints = {} }
	local step = entry.step
	if step.kind == "recover" then
		buildRecover(player, set, base, archive)
	elseif step.kind == "present" then
		buildPresent(player, set, base)
	elseif step.kind == "branch" then
		local def = Rules.def(entry.questId)
		local options = Rules.branches(def, step, QuestService:Quest047Context(player))
		for i, branch in options do
			local builder = BUILDERS[branch.kind]
			if builder then
				builder(player, set, base * CFrame.new((i - 1) * 22 - 11, 0, 0), branch, branch.id)
			end
		end
	else
		local builder = BUILDERS[step.kind]
		if builder then
			builder(player, set, base, step, "")
		end
	end
	return set
end

---------------------------------------------------------------------------
-- Loop
---------------------------------------------------------------------------

local function tick()
	if not regionId then
		return
	end
	for _, player in Players:GetPlayers() do
		local wanted: { [string]: Entry } = {}
		for _, entry in QuestService:Quest047Steps(player) do
			local def = Rules.def(entry.questId)
			if def and def.region == regionId and entry.step.kind ~= "extract" then
				wanted[entry.step.id] = entry
			end
		end
		local mine: { [string]: PropSet } = sets[player] or {}
		sets[player] = mine
		local stale: { string } = {}
		for stepId in mine do
			if not wanted[stepId] then
				table.insert(stale, stepId)
			end
		end
		for _, stepId in stale do
			despawn(player, stepId)
		end
		local waits = cooldowns[player]
		for stepId, entry in wanted do
			local set = mine[stepId]
			if not set and not (waits and waits[stepId] and os.clock() < waits[stepId]) then
				local made = spawnSet(player, entry)
				if made then
					mine[stepId] = made
				end
			elseif set then
				routeTick(player, set)
				defeatTick(player, set)
			end
		end
	end
end

function DistrictQuestService:Init(registry)
	QuestService = registry.QuestService
	InventoryService = registry.InventoryService
	StateService = registry.StateService
	BreakInService = registry.BreakInService
	AIService = registry.AIService
	CombatService = registry.CombatService
	FixtureService = registry.FixtureService
	RaidService = registry.RaidService
	EncounterService = registry.EncounterService
end

-- 0.47 E seams (OB-E-04): a successful boss defeat credits each eligible
-- contributor whose current step offers that boss's branch.
local function onBossDefeated(userIds: { number }, encounterId: string)
	for _, userId in userIds do
		local player = Players:GetPlayerByUserId(userId)
		local mine: { [string]: PropSet } = (if player then sets[player] else nil) or {}
		for stepId, set in mine do
			local wait = set.boss
			local entry = if player and wait and wait.id == encounterId then stillCurrent(player, stepId) else nil
			if player and wait and entry then
				commit(
					player,
					entry,
					{ encounterKilled = true, enemyType = encounterId },
					if wait.branchId ~= "" then wait.branchId else nil
				)
			end
		end
	end
end

function DistrictQuestService:Start()
	local region = Regions.ByMapId[PlaceInfo.mapId() or ""]
	if
		not region
		or not FeatureFlags.isEnabled("Quests047")
		or not FeatureFlags.isEnabled("AuthoredWorld")
		or (region.flag ~= nil and not FeatureFlags.isEnabled(region.flag))
	then
		return
	end
	regionId = region.id
	local folder = Instance.new("Folder")
	folder.Name = "DistrictQuests047"
	folder.Parent = workspace
	root = folder
	CollectionService:GetInstanceAddedSignal(MapTags.Anchor):Connect(indexAnchor)
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		indexAnchor(part)
	end
	FixtureService:OnUsed(onFixtureUsed)
	CombatService:OnKilled(onKilled)
	if EncounterService then
		EncounterService:OnSucceeded(onBossDefeated)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		local stale: { string } = {}
		local mine: { [string]: PropSet } = sets[player] or {}
		for stepId in mine do
			table.insert(stale, stepId)
		end
		for _, stepId in stale do
			despawn(player, stepId)
		end
		sets[player] = nil
		cooldowns[player] = nil
		permits[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			tick()
		end
	end)
end

return DistrictQuestService
