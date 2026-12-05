--!strict
-- Owns Quests in the save (UPDATE_0.2 §7.3, v7): the active quests with
-- their progress, and when each was last finished (pool cooldown).
-- Quest list and task kinds: Config/Quests.
--
-- Progress comes from signals other services publish (kills, finds,
-- break-ins, fish, arrests, alarms, run end). Per-run progress (FindInRun,
-- ExtractFrom, GhostTour) lives in memory and resets when the run ends.
-- Quest givers are spawned at parts tagged "QuestGiver" (attribute Giver);
-- their body is a walk-up "Quests" station (QuestController).
--
-- Remotes: RequestQuestAccept(questId), RequestQuestAbandon(questId),
-- RequestQuestTurnIn(questId) -> QuestSnapshot.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MovementGuard = require(script.Parent.Parent.Parent.Util.MovementGuard)

local Shared = ReplicatedStorage.Shared
local Quests = require(Shared.Config.Quests)
local Text = require(Shared.Util.Text)
local Items = require(Shared.Config.Items)
local ItemRules = require(Shared.Util.ItemRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local ExtractionProof = require(Util.AuthoredExtractionProof)
local SecretRuntime = require(Util.AuthoredSecretRuntime)
local Field = require(Util.AuthoredFieldQuests)
local AuthoredQuestRuntime = require(Util.AuthoredQuestRuntime)
local Catalog = require(Util.AuthoredCatalog)
local AuthoredQuestEvidence = require(Util.AuthoredQuestEvidence)
local CoopCredit = require(Util.CoopCredit)
local Quests047Runtime = require(Util.Quests047Runtime)
local QuestRules047 = require(Shared.Util.QuestRules047)
local Quests047 = require(Shared.Config.Quests047)
local ExploreRules = require(Shared.Util.ExploreRules)
local FactionCredit = require(Util.FactionCredit)
local Regions = require(Shared.Config.Regions)
local ActionXp = require(Util.ActionXp)
local QuestCopy = require(Util.QuestCopy)
local QuestJournal = require(Util.QuestJournal)
local AuthoredJournal = require(Util.AuthoredJournal)
local QuestText = require(Shared.Util.QuestText)
local SquadPlay = require(ReplicatedStorage.Shared.Config.SquadPlay)
local Body = require(script.Parent.Parent.Parent.Enemies.Body)

local QuestService = {}
-- Place-specific services this one uses when they exist (nil elsewhere). Loader enforces it.
QuestService.OptionalDependencies =
	{ "BreakInService", "ConstableService", "LootService", "PoliceService", "ReservedDropService", "StateService" }

local DataService: any
local InventoryService: any
local ReservedDropService: any -- Map only (QA46-01)
local ProgressionService: any
local RaidService: any
local CombatService: any
local FishingService: any
local StateService: any -- Map
local LootService: any -- Map
local BreakInService: any -- Map
local PoliceService: any -- Map
local ConstableService: any -- Map
local ContractService: any
local SquadService: any
local fieldServices: any
local trainingDummy: Model?
local trainingKey = "TAVERN.goal.TUTORIAL.001.1"
local providerParts: { [string]: BasePart? } = {}
local providerActors: { [string]: Model } = {}
local authored: typeof(AuthoredQuestRuntime.new(nil))?
-- 0.47 D02 (Quests047 flag): the 180 new authored quests, same save records
local quests047: any = nil

local Notify = Net.get("Notify")
local QuestSnapshot = Net.get("QuestSnapshot")
local canRequest = RateLimit.new(0.3)
local canRefresh = RateLimit.new(0.5)

type RunProgress = {
	found: { [string]: number },
	uids: { [string]: string }, -- item uid -> quest id (ExtractFrom)
	visited: { [Instance]: boolean },
	wentRed: boolean,
	given: { [string]: boolean }, -- quest items handed out this run
}

local runs: { [Player]: RunProgress } = {}

local function runOf(player: Player): RunProgress
	local run = runs[player]
	if not run then
		run = { found = {}, uids = {}, visited = {}, wentRed = false, given = {} }
		runs[player] = run
	end
	return run
end

local function target(def: Quests.QuestDef): number
	return def.task.count or 1
end

local function activeEntry(data: any, questId: string): any?
	for _, entry in data.Quests.Active do
		if entry.Id == questId then
			return entry
		end
	end
	return nil
end

-- 0.46 GC.B.20: the remediation duty exists only while suspended.
local function offerable(def: Quests.QuestDef, data: any): boolean
	if FeatureFlags.retired(def) then
		return false
	end
	return not def.remediation or (type(data.Law) == "table" and data.Law.SuspendedUntilQuest == true)
end

-- 0.46 FD42.28.b: item template id -> authored (catalog) quests that need it
-- (objective, steps, branches) or give it (reward); static, built once.
type ItemQuest = { id: string, role: string }
local itemQuestIndex: { [string]: { ItemQuest } }? = nil
local function collectItems(value: any, found: { [string]: boolean }, depth: number)
	if depth > 8 then
		return
	end
	if type(value) == "string" then
		if Items[value] then
			found[value] = true
		end
	elseif type(value) == "table" then
		for _, child in value do
			collectItems(child, found, depth + 1)
		end
	end
end
function QuestService.itemQuests(): { [string]: { ItemQuest } }
	if itemQuestIndex then
		return itemQuestIndex
	end
	local index: { [string]: { ItemQuest } } = {}
	for id, def in Catalog.Quests do
		local needs: { [string]: boolean } = {}
		collectItems(def.objective, needs, 0)
		collectItems(def.steps, needs, 0)
		collectItems(def.branches, needs, 0)
		local gives: { [string]: boolean } = {}
		collectItems(def.reward, gives, 0)
		for itemId in needs do
			index[itemId] = index[itemId] or {}
			table.insert(index[itemId], { id = id, role = "needs" })
		end
		for itemId in gives do
			if not needs[itemId] then
				index[itemId] = index[itemId] or {}
				table.insert(index[itemId], { id = id, role = "reward" })
			end
		end
	end
	for _, def in Quests047.List do
		for _, step in def.steps do
			if step.evidence then
				index[step.evidence] = index[step.evidence] or {}
				table.insert(index[step.evidence], { id = def.id, role = "needs" })
			end
		end
	end
	for _, rows in index do
		table.sort(rows, function(a, b)
			return a.id < b.id
		end)
	end
	itemQuestIndex = index
	return index
end

-- Per item: the authored quests that use it, with this player's state.
local function itemRelevance(data: any): { [string]: { { title: string, state: string, role: string } } }
	local result: { [string]: { { title: string, state: string, role: string } } } = {}
	local authoredState = data.Quests.Authored or {}
	local doneState = data.Quests.Done or {}
	for itemId, entries in QuestService.itemQuests() do
		local rows = {}
		for _, entry in entries do
			local id = entry.id
			local def = Catalog.Quests[id] or Quests047.ById[id]
			table.insert(rows, {
				title = if def and type(def.title) == "string" then def.title else id,
				state = if authoredState[id] then "active" elseif doneState[id] then "done" else "open",
				role = entry.role,
			})
		end
		result[itemId] = rows
	end
	return result
end

-- 0.47 D02: what the new quests' rules need to know about this character.
local function context047(player: Player, data: any): any
	local identity = data.Identity
	return {
		pathId = if identity and identity.Path ~= "" then identity.Path else nil,
		pathLevel = if identity then ActionXp.pathLevel(identity.PathXP or 0) else 0,
		police = RaidService:IsPolice(player),
		bosses047 = FeatureFlags.isEnabled("Bosses047"), -- 0.47 E seams: boss finale branches
		-- 0.47 D seams: the exploration lane's discovery record, read through the
		-- one shared predicate (FD46-03 once per account; no copy kept here)
		secretRevealed = function(secretId: string): boolean
			return ExploreRules.discovered(data, secretId)
		end,
	}
end

-- 0.47 D seams: a new quest is offered and settled by its bible giver (a
-- roster NPC, NpcRoster047 on, in this map and not resting) and, only
-- when that NPC is absent or the roster is off, at its district's public
-- intake desk (QuestRules047.giverMode).
local function giver047(def: any): (string, Model?)
	local actor: Model? = providerActors[def.giver]
	local onDuty = false
	if actor and actor:IsDescendantOf(workspace) and actor.PrimaryPart then
		onDuty = actor:GetAttribute("Activity") ~= "rest"
	end
	local mode: string = QuestRules047.giverMode(FeatureFlags.isEnabled("NpcRoster047"), onDuty)
	return mode, if mode == "npc" then actor else nil
end

local function near047(player: Player, def: any): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	local _, actor = giver047(def)
	if actor then
		local root = actor.PrimaryPart
		return root ~= nil and MovementGuard.withinRange(player, root.Position, Quests.GiverRange)
	end
	local desk = providerParts[QuestRules047.deskAnchor(def)]
	return desk ~= nil
		and desk:IsDescendantOf(workspace)
		and MovementGuard.withinRange(player, desk.Position, Quests.GiverRange)
end

-- Where a finished quest is handed in (journal waypoint): the giver NPC
-- (QuestController resolves an NpcId) or the intake desk anchor.
local function turnInAnchor047(def: any): string?
	local _, actor = giver047(def)
	if actor then
		return def.giver
	end
	local desk = providerParts[QuestRules047.deskAnchor(def)]
	return if desk and desk:IsDescendantOf(workspace) then QuestRules047.deskAnchor(def) else nil
end

local function refuse047(player: Player, def: any)
	local mode = giver047(def)
	local key = if mode == "npc" then "Quest.Quest047GiverOnDuty" else "Quest.Quest047TalkToGiver"
	Notify:FireClient(player, Text.format(key, { name = def.giverName }), "bad")
end

-- The board quests this player may accept now (the snapshot's `available`).
local function availableIds(data: any, now: number): { string }
	local available = {}
	for _, def in Quests.List do
		local done = data.Quests.Done[def.id]
		if
			not activeEntry(data, def.id)
			and offerable(def, data)
			and (not done or def.remediation or now - done >= Quests.CooldownHours * 3600)
		then
			table.insert(available, def.id)
		end
	end
	return available
end

-- 0.48 WP02 (Adventure Guide, read only): the counts the guide ranks on and
-- the first active quest's title. Never a quest the player can't see.
local changedCallbacks: { (Player) -> () } = {}
function QuestService:GuideSummary(player: Player): any?
	local data = DataService:GetData(player)
	if not data then
		return nil
	end
	local title: string? = nil
	local active = 0
	for _, entry in data.Quests.Active do
		local def = Quests.ById[entry.Id]
		if def then
			active += 1
			title = title or def.displayName
		end
	end
	local active047 = 0
	for id, state in (data.Quests.Authored or {}) :: { [string]: any } do
		if state and Quests047.ById[id] and not data.Quests.Done[id] then
			active047 += 1
		end
	end
	return {
		active = active,
		title = title,
		available = #availableIds(data, os.time()),
		slots = math.max(0, Quests.MaxActive - #data.Quests.Active),
		active047 = active047,
	}
end

-- 0.48 WP02: called after every quest snapshot (accept, progress, turn-in, abandon).
function QuestService:OnChanged(callback: (Player) -> ())
	table.insert(changedCallbacks, callback)
end

-- 0.48 WP03 (Discovery048): plain-language copy (Util/QuestCopy) for the
-- quests in this snapshot, each id sent once per session (the client keeps it).
local copySent: { [Player]: { [string]: boolean } } = {}
local function copyFor(player: Player, ids: { string }): { [string]: QuestCopy.Copy }?
	if not FeatureFlags.isEnabled("Discovery048") then
		return nil
	end
	local sent = copySent[player] or {}
	copySent[player] = sent
	local out: { [string]: QuestCopy.Copy } = {}
	for _, id in ids do
		local copy = if sent[id] then nil else QuestCopy.of(id)
		if copy then
			sent[id] = true
			out[id] = copy
		end
	end
	return out
end

-- 0.49 (F11): the region whose open quests the journal lists even away from
-- their giver: the map's region, or Hollowmere (the first region) in a hub.
local function journalRegion(): string?
	if PlaceInfo.kind() == "Map" then
		local region = Regions.ByMapId[PlaceInfo.mapId() or ""]
		return region and region.id
	end
	return Regions.List[1] and Regions.List[1].id
end

-- 0.49 (F8): a catalogue anchor id -> the district's name ("H.D05.goal..." ->
-- the district name; Tavern anchors read as the Tavern on the client).
local function anchorPlace(anchorId: any): string?
	local district = if typeof(anchorId) == "string" then string.match(anchorId, "^(%u%.D%d+)") else nil
	return if district then AuthoredJournal.Sites[district] else nil
end

-- 0.49 (F11): who offers a catalogue quest in THIS place (an NPC on the
-- server, or its intake desk), for the journal's pointer; nil = not here.
local rawIntake: { [string]: (Player, any) -> boolean } = {}
local function catalogProviderHere(data: any, def: any): string?
	local service = def.service or {}
	local issuingInTavern = service.tavernActivationNpc ~= nil
	local npcId = if issuingInTavern then service.tavernActivationNpc else service.primary
	local actor = npcId and providerActors[npcId]
	if actor and actor:IsDescendantOf(workspace) and actor.PrimaryPart then
		return npcId
	end
	local fallback = if issuingInTavern then "TAVERN.public-intake" else service.fallback
	local provider = fallback and Catalog.ProvidersByAnchor[fallback]
	if provider and provider.kind == "restricted" and not data.Quests.Done["HAND.001"] then
		return nil
	end
	local anchor = fallback and providerParts[fallback]
	return if anchor and anchor:IsDescendantOf(workspace) then fallback else nil
end

-- 0.49 (F8 / F11): catalogue rows carry the evidence source of the next
-- requirement (QuestText picks the verb) and its place; open quests whose
-- giver works in this place are listed too (`here` = can be accepted now).
local function enrichCatalog(player: Player, data: any, rows: { any })
	local listed: { [string]: boolean } = {}
	for _, row in rows do
		listed[row.id] = true
		local def = Catalog.Quests[row.id]
		if def then
			for _, requirement in def.objective.requirements do
				if requirement.anchorId == row.nextAnchor and requirement.label == row.nextLabel then
					row.nextSource = requirement.source
					break
				end
			end
			row.stepPlace = anchorPlace(row.nextAnchor)
			if not row.active then
				row.here = true
				row.startAnchor = catalogProviderHere(data, def)
			end
		end
	end
	local authoredState = data.Quests.Authored or {}
	for id, intake in rawIntake do
		local def = Catalog.Quests[id]
		if
			def
			and not listed[id]
			and not authoredState[id]
			and AuthoredQuestEvidence.available(
				def,
				data.Quests.Done,
				data.Level or 1,
				(data.Ascension and data.Ascension.Rank) or 0
			)
			and intake(player, data)
		then
			local start = catalogProviderHere(data, def)
			if start then
				local requirement = def.objective.requirements[1]
				local giverName, where = QuestJournal.giverOf(def)
				table.insert(rows, {
					id = id,
					title = def.title,
					category = def.category,
					giver = giverName,
					where = where,
					detail = def.playerText,
					remaining = {},
					nextLabel = requirement and requirement.label,
					nextSource = requirement and requirement.source,
					stepPlace = requirement and anchorPlace(requirement.anchorId),
					prerequisites = {},
					hint = def.hint,
					active = false,
					progress = 0,
					required = #def.objective.requirements,
					here = false,
					startAnchor = start,
				})
			end
		end
	end
end

local function sendSnapshot(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local now = os.time()
	local active = {}
	for _, entry in data.Quests.Active do
		local def = Quests.ById[entry.Id]
		if def then
			table.insert(active, { id = entry.Id, progress = entry.Progress, count = target(def) })
		end
	end
	local available = availableIds(data, now)
	for _, callback in changedCallbacks do
		task.defer(callback, player)
	end
	local authoredRows = if authored then authored.list(player, data) else nil
	if authoredRows then
		enrichCatalog(player, data, authoredRows)
	end
	if authoredRows and quests047 then
		for _, row in
			quests047.list(player, data, context047(player, data), function(def)
				return near047(player, def)
			end, turnInAnchor047, journalRegion())
		do
			table.insert(authoredRows, row)
		end
	end
	local shown: { string } = table.clone(available)
	for _, entry in active do
		table.insert(shown, entry.id)
	end
	for _, row in (authoredRows or {}) :: { any } do
		table.insert(shown, row.id)
	end
	QuestSnapshot:FireClient(player, {
		active = active,
		available = available,
		max = Quests.MaxActive,
		authored = authoredRows,
		itemQuests = itemRelevance(data), -- FD42.28.b
		copy = copyFor(player, shown), -- 0.48 WP03 (nil with Discovery048 off)
	})
end

local function complete(player: Player, data: any, questId: string)
	local def = Quests.ById[questId]
	for i, entry in data.Quests.Active do
		if entry.Id == questId then
			table.remove(data.Quests.Active, i)
			break
		end
	end
	data.Quests.Done[questId] = os.time()
	if def.remediation and type(data.Law) == "table" then
		data.Law.SuspendedUntilQuest = nil -- 0.46 GC.B.20: Watch qualification restored
	end
	if def.task.kind == "ExtractItem" and def.task.item then
		InventoryService:TakeFromStashByTemplate(player, { { templateId = def.task.item, count = 1 } })
	end
	local reward = def.reward
	local parts: { string } = { `{reward.xp} XP` }
	if reward.gold then
		DataService:AddGold(player, reward.gold)
		table.insert(parts, 1, `{reward.gold} gold`)
	end
	for _, templateId in (reward.items or {}) :: { string } do
		local item = InventoryService:CreateItem(templateId)
		if item then
			InventoryService:AddToStash(player, item, true)
			table.insert(parts, Items[templateId].displayName)
		end
	end
	ProgressionService:AddXP(player, reward.xp, "Quest")
	Notify:FireClient(
		player,
		Text.format("Quest.QuestComplete", { displayName = def.displayName, concat = table.concat(parts, ", ") }),
		"good"
	)
	sendSnapshot(player)
end

-- Adds progress to every active quest of `kind` that `match` accepts.
local function progress(player: Player, kind: string, amount: number, match: ((Quests.QuestTask) -> boolean)?)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local changed = false
	for _, entry: any in table.clone(data.Quests.Active) do
		local def = Quests.ById[entry.Id]
		if def and def.task.kind == kind and (not match or match(def.task)) then
			entry.Progress = math.min(target(def), entry.Progress + amount)
			changed = true
			if entry.Progress >= target(def) then
				complete(player, data, def.id)
			end
		end
	end
	if changed then
		sendSnapshot(player)
	end
end

local function nearGiver(player: Player, giver: string): boolean
	if PlaceInfo.kind() == "Tavern" then
		return true -- the quest board offers everything
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	for _, part in CollectionService:GetTagged(MapTags.Station) do
		if
			part:IsA("BasePart")
			and part:GetAttribute("Station") == "Quests"
			and part:GetAttribute("Giver") == giver
			and MovementGuard.withinRange(player, part.Position, Quests.GiverRange)
		then
			return true
		end
	end
	return false
end

local function quests47Issue(player: Player, data: any, questId: string): boolean
	return quests047.issue(player, data, questId, HttpService:GenerateGUID(false), context047(player, data))
end

local function activeCount(data: any): number
	local count = #data.Quests.Active
	for _ in data.Quests.Authored or {} do
		count += 1
	end
	return count
end

-- 0.47 D02: a quest permit (bible GDE.Key.*) is still held: bag, packed or stash.
local function holds047(player: Player, uid: string): boolean
	if InventoryService:FindInBag(player, uid) then
		return true
	end
	local data = DataService:GetData(player)
	for _, item in (data and data.Packed) or {} do
		if item.uid == uid then
			return true
		end
	end
	for _, item in InventoryService:GetStash(player) do
		if item.uid == uid then
			return true
		end
	end
	return false
end

local function removePermit047(player: Player, uid: string)
	if not InventoryService:TakeFromBag(player, uid) then
		InventoryService:Unpack(player, uid)
		InventoryService:TakeFromStash(player, uid)
	end
end

-- 0.47 D02 remotes for the new quests (same remotes, same validation order).
local function accept047(player: Player, data: any, questId: string)
	local def = Quests047.ById[questId]
	if activeCount(data) >= Quests.MaxActive then
		Notify:FireClient(player, Text.format("Quest.YouCanOnlyHave", { MaxActive = Quests.MaxActive }), "bad")
		return
	end
	if not near047(player, def) then
		refuse047(player, def)
		return
	end
	if quests47Issue(player, data, questId) then
		-- 0.49 (F8): the first thing to do, not the giver's whole speech (kept in Details)
		Notify:FireClient(
			player,
			Text.format("Quest049.Accepted", { title = def.title, action = QuestText.step047(def, def.steps[1]) }),
			"good"
		)
		sendSnapshot(player)
	end
end

local function turnIn047(player: Player, data: any, questId: string)
	local def = Quests047.ById[questId]
	if not near047(player, def) then
		refuse047(player, def)
		return
	end
	local result = quests047.turnIn(player, data, questId)
	if result == "committed" then
		Notify:FireClient(
			player,
			Text.format("Quest.Quest047Complete", {
				title = def.title,
				turnIn = def.turnIn,
				gold = def.reward.gold,
				xp = def.reward.xp,
			}),
			"good"
		)
	elseif result == "missing" then
		Notify:FireClient(player, Text.format("Quest.Quest047PermitMissing", { title = def.title }), "bad")
	end
	sendSnapshot(player)
end

-- Validation order: types -> rate limit -> loaded -> game rules
local function onAccept(player: Player, questId: unknown)
	if typeof(questId) ~= "string" or not canRequest(player) then
		return
	end
	local def = Quests.ById[questId]
	local data = DataService:GetData(player)
	if quests047 and data and QuestRules047.isQuest(questId) then
		accept047(player, data, questId)
		return
	end
	if authored and data and not def then
		if
			activeCount(data) < Quests.MaxActive
			and authored.issue(player, data, questId, HttpService:GenerateGUID(false))
		then
			if questId == "WATCH.006" then
				data.Quests.Authored[questId].warrant = Catalog.Quests[questId].objective.requirements[1].anchorId
			end
			if questId == "TUTORIAL.002" then
				local active = data.Quests.Authored[questId]
				for _, item in data.Packed do
					if item.id == "Quest_PracticeBundle" then
						InventoryService:Unpack(player, item.uid)
						break
					end
				end
				for _, item in InventoryService:GetStash(player) do
					if item.id == "Quest_PracticeBundle" then
						active.trainingBundle = item.uid
						break
					end
				end
				if not active.trainingBundle then
					local bundle = InventoryService:CreateItem("Quest_PracticeBundle", true)
					if bundle and InventoryService:AddToStash(player, bundle, true) then
						active.trainingBundle = bundle.uid
					end
				end
			end
			if questId == "SIDE.079" then
				data.Quests.EclipseClue = data.Quests.EclipseClue or os.time()
			end
			sendSnapshot(player)
		end
		return
	end
	if not def or not data or not offerable(def, data) then
		return
	end
	local done = data.Quests.Done[questId]
	if
		activeEntry(data, questId)
		or (done and not def.remediation and os.time() - done < Quests.CooldownHours * 3600)
	then
		return
	end
	if activeCount(data) >= Quests.MaxActive then
		Notify:FireClient(player, Text.format("Quest.YouCanOnlyHave", { MaxActive = Quests.MaxActive }), "bad")
		return
	end
	if not nearGiver(player, def.giver) then
		Notify:FireClient(
			player,
			Text.format("Quest.TalkToToTake", { value = Quests.Givers[def.giver].displayName }),
			"bad"
		)
		return
	end
	table.insert(data.Quests.Active, { Id = questId, Progress = 0 })
	Notify:FireClient(player, Text.format("Quest.NewQuest", { displayName = def.displayName }), "good")
	sendSnapshot(player)
end

local function onAbandon(player: Player, questId: unknown)
	if typeof(questId) ~= "string" or not canRequest(player) then
		return
	end
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local permits = if quests047 then quests047.abandon(data, questId) else nil
	if permits then
		for _, uid in permits do
			removePermit047(player, uid)
		end
		sendSnapshot(player)
		return
	end
	if authored and authored.abandon(data, questId) then
		if questId == "TUTORIAL.005" then
			player:SetAttribute("QuestExitMarker", nil)
		end
		sendSnapshot(player)
		ContractService:Refresh(player)
		return
	end
	for i, entry in data.Quests.Active do
		if entry.Id == questId then
			table.remove(data.Quests.Active, i)
			sendSnapshot(player)
			return
		end
	end
end

local function onTurnIn(player: Player, questId: unknown)
	if typeof(questId) ~= "string" or not canRequest(player) then
		return
	end
	local def = Quests.ById[questId]
	local data = DataService:GetData(player)
	if quests047 and data and QuestRules047.isQuest(questId) then
		turnIn047(player, data, questId)
		return
	end
	if authored and data and not def then
		if authored.turnIn(player, data, questId) then
			-- 0.46: a completion notice; tutorial rewards are labeled as such (FB.11)
			local quest = Catalog.Quests[questId]
			local amount = Field.reward(quest)
			local what = if amount.reputation
				then `+{amount.gold} gold, +{amount.points} {quest.reward.progress}`
				else `+{amount.gold} gold, +{amount.xp} XP`
			Notify:FireClient(
				player,
				if quest.category == "tutorial"
					then Text.format("Quest.TutorialRewardOneTime", { title = quest.title, what = what })
					else Text.format("Quest.QuestComplete2", { title = quest.title, what = what }),
				"good"
			)
			sendSnapshot(player)
			ContractService:Refresh(player)
		end
		return
	end
	if not def or not data or def.task.kind ~= "TurnIn" or not activeEntry(data, questId) then
		return
	end
	if data.Run then
		Notify:FireClient(player, Text.get("Quest.HandItInFrom"), "bad")
		return
	end
	if not nearGiver(player, def.giver) then
		Notify:FireClient(
			player,
			Text.format("Quest.BringItTo", { value = Quests.Givers[def.giver].displayName }),
			"bad"
		)
		return
	end
	local item = def.task.item :: string
	if not InventoryService:TakeFromStashByTemplate(player, { { templateId = item, count = target(def) } }) then
		Notify:FireClient(
			player,
			Text.format("Quest.YouNeedInYour", { target = target(def), value = Items[item].displayName }),
			"bad"
		)
		return
	end
	complete(player, data, questId)
end

local function onRunEnded(player: Player, summary: any)
	local run = runs[player]
	runs[player] = nil
	local data = DataService:GetData(player)
	if not data or summary.outcome ~= "Extracted" then
		return
	end
	for _, entry: any in table.clone(data.Quests.Active) do
		local def = Quests.ById[entry.Id]
		local quest = def and def.task
		if quest then
			local done = false
			if quest.kind == "ExtractItem" then
				for _, item in summary.items do
					done = done or item.id == quest.item
				end
			elseif quest.kind == "ExtractCondition" then
				for _, item in summary.items do
					done = done
						or (
							Items[item.id]
							and Items[item.id].kind == "Valuable"
							and item.c ~= nil
							and ItemRules.conditionOf(item) == quest.condition
						)
				end
			elseif quest.kind == "ExtractFrom" and run then
				local count = 0
				for _, item in summary.items do
					if item.uid and run.uids[item.uid] == def.id then
						count += 1
					end
				end
				done = count >= target(def)
			elseif quest.kind == "GhostTour" and run then
				local visited = 0
				for _ in run.visited do
					visited += 1
				end
				done = visited >= target(def) and not run.wentRed
			end
			if done then
				complete(player, data, def.id)
			end
		end
	end
end

local function onFound(player: Player, found: { any }, part: BasePart)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local run = runOf(player)
	local containerType = part:GetAttribute("ContainerType")
	for _, entry in data.Quests.Active do
		local def = Quests.ById[entry.Id]
		local quest = def and def.task
		if quest and quest.kind == "ExtractItem" and quest.lootIn == containerType and not run.given[def.id] then
			if InventoryService:CreateIntoBag(player, quest.item) then
				run.given[def.id] = true
				Notify:FireClient(
					player,
					Text.format("Quest.YouFoundThe", { value = Items[quest.item :: string].displayName }),
					"good"
				)
			elseif
				ReservedDropService
				and ReservedDropService:Drop(player, quest.item :: string, nil, part.Position, "quest:" .. def.id)
			then
				-- QA46-01: the quest item waits on the ground, reserved for this player
				run.given[def.id] = true
			end
		elseif quest and quest.kind == "ExtractFrom" and quest.container == containerType then
			for _, item in found do
				if item.uid then
					run.uids[item.uid] = def.id
				end
			end
		elseif quest and quest.kind == "FindInRun" then
			local count = 0
			for _, item in found do
				local template = Items[item.id]
				if template and template.dropPool == quest.pool then
					count += 1
				end
			end
			if count > 0 then
				run.found[def.id] = (run.found[def.id] or 0) + count
				entry.Progress = math.min(target(def), math.max(entry.Progress, run.found[def.id]))
				if run.found[def.id] >= target(def) then
					complete(player, data, def.id)
					return
				end
				sendSnapshot(player)
			end
		end
	end
end

local function landmarks(): { BasePart }
	local list: { BasePart } = {}
	for _, part in CollectionService:GetTagged(MapTags.Landmark) do
		if part:IsA("BasePart") then
			table.insert(list, part)
		end
	end
	return list
end

-- GhostTour: count landmarks visited by Ghosts who have the quest.
local function tourTick()
	local sights = landmarks()
	if #sights == 0 then
		return
	end
	for _, player in Players:GetPlayers() do
		local data = DataService:GetData(player)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if data and root and data.Run and StateService:IsGhost(player) then
			for _, entry in data.Quests.Active do
				local def = Quests.ById[entry.Id]
				if def and def.task.kind == "GhostTour" then
					local run = runOf(player)
					for _, sight in sights do
						if not run.visited[sight] and MovementGuard.withinRange(player, sight.Position, 20) then
							run.visited[sight] = true
							local visited = 0
							for _ in run.visited do
								visited += 1
							end
							entry.Progress = math.min(target(def), visited)
							Notify:FireClient(
								player,
								Text.format(
									"Quest.Landmark",
									{ value = sight:GetAttribute("LandmarkName") or sight.Name }
								),
								"info"
							)
							sendSnapshot(player)
						end
					end
				end
			end
		end
	end
end

local function spawnGivers()
	local function place(part: Instance)
		local giver = part:GetAttribute("Giver")
		local info = if typeof(giver) == "string" then Quests.Givers[giver] else nil
		if not part:IsA("BasePart") or not info then
			return
		end
		local model, _, root = Body.build(
			{ name = info.displayName, color = info.color, health = 100, walkSpeed = 0, showHealth = false },
			part.Position
		)
		root.Anchored = true
		root:SetAttribute("Station", "Quests")
		root:SetAttribute("Giver", giver)
		CollectionService:AddTag(root, MapTags.Station)
		model.Parent = workspace
	end
	CollectionService:GetInstanceAddedSignal(MapTags.QuestGiver):Connect(place)
	for _, part in CollectionService:GetTagged(MapTags.QuestGiver) do
		place(part)
	end
end

-- For server domain owners. A binding is admitted only after the owner has
-- resolved the authored intake, evidence and reward contracts.
local function nearAuthoredProvider(player: Player, def: any): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	local issuingInTavern = def.service.tavernActivationNpc and not QuestService:AuthoredInstanceId(player, def.id)
	local actor = providerActors[if issuingInTavern then def.service.tavernActivationNpc else def.service.primary]
	if
		actor
		and actor:IsDescendantOf(workspace)
		and actor.PrimaryPart
		and actor:GetAttribute("Activity") == "work"
		and MovementGuard.withinRange(player, actor.PrimaryPart.Position, Quests.GiverRange)
	then
		return true
	end
	local fallback = if issuingInTavern then "TAVERN.public-intake" else def.service.fallback
	local provider = Catalog.ProvidersByAnchor[fallback]
	if provider and provider.kind == "restricted" then
		local data = DataService:GetData(player)
		if not data or not data.Quests.Done["HAND.001"] then
			return false
		end
	end
	local anchor = providerParts[fallback]
	return anchor ~= nil
		and anchor:IsDescendantOf(workspace)
		and MovementGuard.withinRange(player, anchor.Position, Quests.GiverRange)
end

function QuestService:BindAuthored(id: string, binding: AuthoredQuestRuntime.Binding)
	if authored then
		local def = assert(Catalog.Quests[id], "Unknown authored quest")
		rawIntake[id] = binding.intake -- 0.49: listed where its giver works, even from afar
		authored.bind(id, {
			intake = function(player, data)
				return nearAuthoredProvider(player, def) and binding.intake(player, data)
			end,
			grant = binding.grant,
			offer = binding.offer,
		})
	end
end

function QuestService:TrainingNearby(player: Player): boolean
	local dummy = trainingDummy
	return dummy ~= nil
		and dummy.PrimaryPart ~= nil
		and self:AuthoredInstanceId(player, "TUTORIAL.001") ~= nil
		and MovementGuard.withinRange(player, dummy.PrimaryPart.Position, 35)
end

function QuestService:PackedPracticeBundle(player: Player, uid: string)
	local id = "TUTORIAL.002"
	local data = DataService:GetData(player)
	local active = data and data.Quests.Authored and data.Quests.Authored[id]
	if not active or active.trainingBundle ~= uid then
		return
	end
	local req = Catalog.Quests[id].objective.requirements[1]
	self:RecordAuthored(player, id, {
		characterId = player.UserId,
		questInstanceId = active.id,
		targetId = req.bindings.targetId,
		receiptId = uid,
		source = req.source,
		at = os.time(),
		verifiedConstraints = { item = true, from = true, to = true },
		fields = { itemUid = uid, fromContainer = "stash", toContainer = "equipped bag" },
	})
end

function QuestService:RefreshAuthored(player: Player)
	sendSnapshot(player)
end

function QuestService:SupportsOffer(id: string, player: Player): boolean
	local data = DataService:GetData(player)
	return authored ~= nil and data ~= nil and authored.supportsOffer(id, player, data)
end
function QuestService:IssueOffer(player: Player, offer: any): boolean
	local data = DataService:GetData(player)
	if not authored or not data or not authored.issueOffer(player, data, offer) then
		return false
	end
	sendSnapshot(player)
	return true
end

function QuestService:AuthoredInstanceId(player: Player, id: string): string?
	local data = DataService:GetData(player)
	return if authored and data then authored.instanceId(data, id) else nil
end

-- 0.46 FD42.23 / WS.41 / CAT.q.4: squadmates in this server who share
-- cooperative credit (Util/CoopCredit), measured at the event time.
local function coopMates(player: Player, id: string): { CoopCredit.Mate }
	local mates: { CoopCredit.Mate } = {}
	if not SquadService then
		return mates
	end
	local others = SquadService:GetSquadmatesHere(player)
	if #others == 0 then
		for _, member in SquadService:GetMembers(player) or {} do
			if member ~= player and member.Parent == Players then
				table.insert(others, member)
			end
		end
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	for _, mate in others do
		local data = DataService:GetData(mate)
		local active = data and data.Quests.Authored and data.Quests.Authored[id]
		local mateRoot = mate.Character and mate.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = mate.Character and mate.Character:FindFirstChildOfClass("Humanoid")
		table.insert(mates, {
			userId = mate.UserId,
			alive = humanoid ~= nil and humanoid.Health > 0 and mate:GetAttribute("Downed") ~= true,
			distance = if root and mateRoot then (root.Position - mateRoot.Position).Magnitude else nil,
			instance = if active
				then { id = active.id, characterId = active.characterId, acceptedAt = active.acceptedAt }
				else nil,
		})
	end
	return mates
end

-- 0.47 G seams (OB-G-43..45): OnAuthoredRecorded(fn(player, questId, proof))
-- after an authored step proof of `player` was accepted (authored.record:
-- active, matching, verified, no duplicate receipt). Squad shares do not fire.
local authoredCallbacks: { (Player, string, any) -> () } = {}
function QuestService:OnAuthoredRecorded(callback: (Player, string, any) -> ())
	table.insert(authoredCallbacks, callback)
end

function QuestService:RecordAuthored(player: Player, id: string, proof: AuthoredQuestEvidence.Evidence): boolean
	local data = DataService:GetData(player)
	if not authored or not data or proof.characterId ~= player.UserId or not authored.record(data, id, proof) then
		return false
	end
	for _, callback in authoredCallbacks do
		task.spawn(callback, player, id, proof)
	end
	sendSnapshot(player)
	-- Cooperative quests: eligible present squadmates who accepted the same
	-- quest are credited too, each against their own instance (rechecked by
	-- authored.record: active, not expired, matching, no duplicate receipt).
	local def = Catalog.Quests[id]
	if CoopCredit.isCooperative(def) then
		for _, mate in CoopCredit.eligible(player.UserId, proof.at, coopMates(player, id), SquadPlay.CoopRange) do
			local matePlayer = Players:GetPlayerByUserId(mate.userId)
			local mateData = matePlayer and DataService:GetData(matePlayer)
			local shared = CoopCredit.share(proof, mate)
			if matePlayer and mateData and shared and authored.record(mateData, id, shared) then
				sendSnapshot(matePlayer)
				Notify:FireClient(
					matePlayer,
					Text.format("Quest.SquadCredit", { title = def.title, DisplayName = player.DisplayName }),
					"good"
				)
			end
		end
	end
	return true
end

-- 0.47 D02 API for DistrictQuestService (the evidence producer).
-- The current step of every active new quest of `player` (read-only copies).
function QuestService:Quest047Steps(player: Player): { { questId: string, instanceId: string, step: any } }
	local out = {}
	local data = DataService:GetData(player)
	if not quests047 or not data then
		return out
	end
	for id, active in data.Quests.Authored or {} do
		local def = active.q047 and QuestRules047.def(id)
		if def then
			local _, step = QuestRules047.current(def, active)
			if step then
				table.insert(out, { questId = id, instanceId = active.id, step = step })
			end
		end
	end
	return out
end

-- Has this character completed quest `id` (catalog, Config/Quests047 or Config/Quests)?
function QuestService:QuestDone(player: Player, id: string): boolean
	local data = DataService:GetData(player)
	return data ~= nil and data.Quests.Done[id] ~= nil
end

function QuestService:Quest047Context(player: Player): any?
	local data = DataService:GetData(player)
	return if data then context047(player, data) else nil
end

-- Commits a step proof; cooperative quests share it with present squadmates
-- who accepted the same quest (Util/CoopCredit, each against their own
-- instance). `permit`: the item uid this step handed out (QuestRules047).
function QuestService:RecordQuest047(player: Player, id: string, proof: any, permit: string?): boolean
	local data = DataService:GetData(player)
	if not quests047 or not data or proof.characterId ~= player.UserId then
		return false
	end
	if not quests047.record(data, id, proof, context047(player, data)) then
		return false
	end
	if permit then
		quests047.holdEvidence(data, id, proof.stepId, permit)
	end
	sendSnapshot(player)
	local def = Quests047.ById[id]
	if def.cooperative then
		for _, mate in CoopCredit.eligible(player.UserId, proof.at, coopMates(player, id), SquadPlay.CoopRange) do
			local matePlayer = Players:GetPlayerByUserId(mate.userId)
			local mateData = matePlayer and DataService:GetData(matePlayer)
			local shared = CoopCredit.share(proof, mate)
			if
				matePlayer
				and mateData
				and shared
				and quests047.record(mateData, id, shared, context047(matePlayer, mateData))
			then
				sendSnapshot(matePlayer)
				Notify:FireClient(
					matePlayer,
					Text.format("Quest.SquadCredit", { title = def.title, DisplayName = player.DisplayName }),
					"good"
				)
			end
		end
	end
	return true
end

-- Permits lost with a death: their steps open again (after the loss callback).
local function reconcile047(player: Player)
	local data = DataService:GetData(player)
	if not quests047 or not data then
		return
	end
	local reopened = false
	for id, active in data.Quests.Authored or {} do
		local def = active.q047 and QuestRules047.def(id)
		if def then
			for _, stepId in
				QuestRules047.missing(def, active, function(uid)
					return holds047(player, uid)
				end)
			do
				active.evidence[stepId] = nil
				active.matched[stepId] = nil
				reopened = true
				Notify:FireClient(player, Text.format("Quest.Quest047PermitMissing", { title = def.title }), "bad")
			end
		end
	end
	if reopened then
		sendSnapshot(player)
	end
end

function QuestService:Init(registry)
	if FeatureFlags.isEnabled("AuthoredWorld") then
		authored = AuthoredQuestRuntime.new(registry.ReceiptService)
		fieldServices = {
			QuestService = QuestService,
			CraftingService = registry.CraftingService,
			GearService = registry.GearService,
			ReceiptService = registry.ReceiptService,
			AchievementService = registry.AchievementService,
			secretsEnabled = FeatureFlags.isEnabled("Achievements"),
			encountersEnabled = FeatureFlags.isEnabled("Encounters"),
			contractsEnabled = FeatureFlags.isEnabled("Contracts"),
			eventsEnabled = FeatureFlags.isEnabled("LivingWorld"),
			occupancyEnabled = FeatureFlags.isEnabled("LivingNpcs"),
			BreakInService = registry.BreakInService,
			StateService = registry.StateService,
			InventoryService = registry.InventoryService,
			DataService = registry.DataService,
			ProgressionService = registry.ProgressionService,
			RaidService = registry.RaidService,
			ProgressExtrasService = registry.ProgressExtrasService,
			reputationEnabled = FeatureFlags.isEnabled("ProgressExtras"),
			Notify = Notify,
		}
	end
	if FeatureFlags.isEnabled("AuthoredWorld") and FeatureFlags.isEnabled("Quests047") then
		quests047 = Quests047Runtime.new(registry.ReceiptService, {
			holds = holds047,
			grant = function(player: Player, _save: any, def: any, permits: { string })
				for _, uid in permits do
					removePermit047(player, uid)
				end
				assert(DataService:AddGold(player, def.reward.gold), "Quest gold refused")
				ProgressionService:AddXP(player, def.reward.xp, "AuthoredQuest")
				-- 0.47 D seams: regional / Scholar / Explorer standing in the same
				-- claim (Factions047 only; a refusal rolls the whole claim back)
				FactionCredit.applyQuest(registry.ProgressExtrasService, player, def)
			end,
		})
	end
	ContractService = registry.ContractService
	SquadService = registry.SquadService
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	ReservedDropService = registry.ReservedDropService
	ProgressionService = registry.ProgressionService
	RaidService = registry.RaidService
	CombatService = registry.CombatService
	FishingService = registry.FishingService
	StateService = registry.StateService
	LootService = registry.LootService
	BreakInService = registry.BreakInService
	PoliceService = registry.PoliceService
	ConstableService = registry.ConstableService
end

function QuestService:Start()
	if fieldServices then
		local function index(instance: Instance)
			local id = instance:GetAttribute("Anchor")
			if
				id == trainingKey
				and instance:IsA("BasePart")
				and instance:IsDescendantOf(workspace)
				and not trainingDummy
			then
				local model, humanoid, root = Body.build(
					{ name = "Training Dummy", color = Color3.fromRGB(142, 115, 74), health = 1000000, walkSpeed = 0 },
					instance.Position
				)
				root.Anchored = true
				-- 0.48 FA-0.48-02 (B02 bench): the quest training dummy is a practice
				-- target for assisted aim, like the Practice Yard dummies
				-- (Util/TrainingDummy). Flag off: unchanged (untagged).
				if FeatureFlags.isEnabled("Targeting048") then
					model:SetAttribute("TrainingDummy", true)
					CollectionService:AddTag(model, MapTags.Npc)
				end
				model.Parent = workspace
				trainingDummy = model
				humanoid.HealthChanged:Connect(function(health)
					if health < 950000 then
						humanoid.Health = humanoid.MaxHealth
					end
				end)
			end
			if instance:IsA("BasePart") and typeof(id) == "string" and Catalog.ProvidersByAnchor[id] then
				providerParts[id] = instance
			elseif instance:IsA("Model") then
				local npc = instance:GetAttribute("NpcId")
				if typeof(npc) == "string" then
					providerActors[npc] = instance
				end
			end
		end
		for _, tag in { MapTags.Anchor, MapTags.Npc } do
			CollectionService:GetInstanceAddedSignal(tag):Connect(index)
			for _, instance in CollectionService:GetTagged(tag) do
				index(instance)
			end
		end
		Field.start(fieldServices)
		CombatService:OnDamaged(function(h: Humanoid, info: any)
			local player = info.source
			if
				not trainingDummy
				or h.Parent ~= trainingDummy
				or not player
				or not info.spellId
				or (info.effective or 0) <= 0
			then
				return
			end
			local id = "TUTORIAL.001"
			local active = QuestService:AuthoredInstanceId(player, id)
			if not active or not table.find(InventoryService:GetEquippedSpellIds(player), info.spellId) then
				return
			end
			QuestService:RecordAuthored(player, id, {
				characterId = player.UserId,
				questInstanceId = active,
				targetId = trainingKey,
				receiptId = HttpService:GenerateGUID(false),
				source = "onboarding.dummy_hit",
				at = os.time(),
				verifiedConstraints = { target = true, completion = true },
				fields = { trainingInstanceId = active, dummyId = trainingKey, equippedSpellId = info.spellId },
			})
		end)
		if fieldServices.secretsEnabled then
			SecretRuntime.start(fieldServices)
		end
	end
	Net.get("RequestQuestSnapshot").OnServerEvent:Connect(function(player: Player)
		if canRefresh(player) then
			sendSnapshot(player)
		end
	end)
	Net.get("RequestQuestAccept").OnServerEvent:Connect(onAccept)
	Net.get("RequestQuestAbandon").OnServerEvent:Connect(onAbandon)
	Net.get("RequestQuestTurnIn").OnServerEvent:Connect(onTurnIn)
	DataService:OnLoaded(function(player)
		sendSnapshot(player)
	end)
	if quests047 then
		-- the loss callback must not change the save: reconcile right after it
		InventoryService:OnRunItemsLost(function(player: Player)
			task.defer(reconcile047, player)
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		runs[player] = nil
		copySent[player] = nil
	end)
	spawnGivers()
	-- Required settlement step (0.25 WP4)
	RaidService:OnSettle("Quests", function(player: Player, _data: any, summary: any)
		if authored then
			ExtractionProof.settled(authored, player.UserId, _data, summary)
		end
		-- 0.47 D02: "extract" steps of the new quests (a real extraction in the quest's region)
		local region = Regions.ByMapId[summary.mapId or ""]
		if quests047 and summary.outcome == "Extracted" and region then
			for id, active in _data.Quests.Authored or {} do
				local def = active.q047 and QuestRules047.def(id)
				local step: any = if def then select(2, QuestRules047.current(def, active)) else nil
				if step and step.kind == "extract" then
					quests047.record(_data, id, {
						characterId = player.UserId,
						questInstanceId = active.id,
						stepId = step.id,
						receiptId = HttpService:GenerateGUID(false),
						at = os.time(),
						fields = {
							extracted = true,
							regionId = region.id,
							runId = summary.runId,
							red = RaidService:IsRed(player), -- legal-only trials need a lawful run
						},
					}, context047(player, _data))
				end
			end
		end
		onRunEnded(player, summary)
	end, sendSnapshot)
	CombatService:OnKilled(function(humanoid: Humanoid, killer: Player?)
		local enemy = humanoid.Parent and humanoid.Parent:GetAttribute("EnemyType")
		local authoredEnemy = humanoid.Parent and humanoid.Parent:GetAttribute("AuthoredEnemyId")
		if authored and killer and typeof(authoredEnemy) == "string" then
			local data = DataService:GetData(killer)
			for id, active in (data and data.Quests.Authored) or {} do
				local def = Catalog.Quests[id]
				for _, req in (if def then def.objective.requirements else {}) :: { any } do
					if req.encounterId == authoredEnemy then
						local guid = HttpService:GenerateGUID(false)
						QuestService:RecordAuthored(killer, id, {
							characterId = killer.UserId,
							questInstanceId = active.id,
							targetId = req.bindings.targetId,
							source = req.source,
							receiptId = guid,
							at = os.time(),
							fields = { encounterId = authoredEnemy, instanceId = guid, eligibleContribution = true },
						})
					end
				end
			end
		end
		if killer and typeof(enemy) == "string" then
			progress(killer, "Kill", 1, function(quest)
				return quest.enemy == enemy
			end)
		end
	end)
	if FishingService then
		FishingService:OnCaught(function(player: Player)
			if PlaceInfo.kind() == "Map" then
				progress(player, "Fish", 1)
			end
		end)
	end
	if LootService then
		LootService:OnFound(onFound)
	end
	if BreakInService then
		BreakInService:OnOpened(function(player: Player, building: Model)
			local buildingType = building:GetAttribute("BuildingType")
			local data = DataService:GetData(player)
			for _, entry in if data then data.Quests.Active else {} do
				local def = Quests.ById[entry.Id]
				if def and def.task.kind == "Survive" and def.task.building == buildingType then
					local run = data.Run
					task.delay(def.task.seconds or 60, function()
						local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
						if
							DataService:GetData(player) == data -- still this server's live profile
							and data.Run == run
							and humanoid
							and humanoid.Health > 0
							and activeEntry(data, def.id)
						then
							complete(player, data, def.id)
						end
					end)
					Notify:FireClient(
						player,
						Text.format("Quest.SurviveSeconds", { value = def.task.seconds or 60 }),
						"info"
					)
				end
			end
		end)
	end
	if StateService then
		StateService:OnTurnedRed(function(player: Player)
			runOf(player).wentRed = true
		end)
		task.spawn(function()
			while true do
				task.wait(1)
				tourTick()
			end
		end)
	end
	if PoliceService then
		PoliceService:OnArrest(function(officer: Player)
			progress(officer, "Arrest", 1)
		end)
	end
	if ConstableService then
		ConstableService:OnAlarmAnswered(function(officer: Player)
			progress(officer, "Alarm", 1)
		end)
	end
end

return QuestService
