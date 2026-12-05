--!strict
-- Quests (display + intent only, UPDATE_0.2 §7.3). The "Quests" station is
-- the Tavern quest board (every quest) or a quest giver's body (attribute
-- Giver: only their quests). A small tracker shows active quests.
-- Server: QuestService (QuestSnapshot).
-- 0.46: hints are optional (a "Hint" button shows them, FD42.21.d); quests
-- list their explicit prerequisites (QOL.37); with the opt-in "Quest
-- waypoints" setting (LocalPlayer attribute QuestWaypoints, menu Settings)
-- the first tracked quest's next authored anchor gets an on-screen marker
-- (FD42.38).
-- 0.46 WP16 (FD42.21.b): active quests can be pinned (saved, up to 3,
-- SettingsService); with pins the tracker shows only the pinned quests and
-- the waypoint follows the first pinned one. The "Quest tracker" HUD
-- setting hides the tracker.
-- 0.48 WP03 (Discovery048; PX02-27..38): with the server's quest copy
-- (QuestSnapshot.copy, server Util/QuestCopy) each row leads with a plain
-- action summary and a "Details" button opens the rest: relevance tier and
-- place, requirements, missing prerequisites and how to get them, steps,
-- the claim step, what happens on failure, the giver's line for this state
-- and the full story. With no pins the tracker shows ONE primary quest
-- (Shared/Util/QuestTracker) plus "+N more", and only its waypoint shows.
-- With the flag off no copy arrives and everything is as in 0.47.
-- 0.49 quest comprehension (FA-0.49-02 F8 / F10 / F11 / F17; Ui048 on):
--   * every objective line is the CURRENT step only, from the mechanic the
--     player meets, verb first, with its place (Shared/Util/QuestText);
--   * the Journal › Quests page is drawn here (Util/MenuPages "Quests"):
--     under way (one line + a step bar each), "start here" (Accept), "start
--     elsewhere" (who and where), the deep expedition of this run (a paused
--     route has a calm Resume card), the deep routes that start in this map;
--   * "Show the way" puts the shared pointer (Util/QuestPointer) on the
--     step's site, the giver, the quest board, the container, building,
--     creature or landmark the task names; a newly taken quest points once.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Quests = require(Shared.Config.Quests)
local DeepExpeditions = require(Shared.Config.DeepExpeditions)
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local QuestText = require(Shared.Util.QuestText)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local ItemUi = require(Util.ItemUi)
local Stations = require(Util.Stations)
local DiscoveryState = require(Util.DiscoveryState)
local MenuPages = require(Util.MenuPages)
local MenuKit = require(Util.MenuKit)
local Nav = require(Util.Nav)
local QuestPointer = require(Util.QuestPointer)
local QuestTracker = require(Shared.Util.QuestTracker)

local LocalPlayer = Players.LocalPlayer

local QuestController = {}
QuestController.OptionalDependencies = { "DeepExpeditionController" }
local SettingsController: any
local DeepExpeditionController: any

local function rewardText(def: Quests.QuestDef): string
	local parts: { string } = {}
	if def.reward.gold then
		table.insert(parts, `{def.reward.gold}g`)
	end
	table.insert(parts, `{def.reward.xp} XP`)
	if def.reward.items then
		table.insert(parts, `{#def.reward.items} item(s)`)
	end
	return table.concat(parts, " + ")
end

function QuestController:Init(registry)
	SettingsController = registry.SettingsController
	DeepExpeditionController = registry.DeepExpeditionController
end

local function pinned(id: string): boolean
	return table.find(SettingsController:Pins(), id) ~= nil
end

---------------------------------------------------------------------------
-- 0.49: where a quest's next step is, in this place (nil = not here)
---------------------------------------------------------------------------

local function anchorPart(anchorId: string): BasePart?
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		if part:IsA("BasePart") and part:GetAttribute("Anchor") == anchorId then
			return part
		end
	end
	-- 0.47 D seams: a finished quest points at its giver NPC (NpcId)
	for _, model in CollectionService:GetTagged(MapTags.Npc) do
		if model:IsA("Model") and model:GetAttribute("NpcId") == anchorId and model.PrimaryPart then
			return model.PrimaryPart
		end
	end
	return nil
end

local function myPosition(): Vector3?
	local character = LocalPlayer.Character
	return if character then character:GetPivot().Position else nil
end

-- The nearest tagged instance that `match` accepts (a part or a model's pivot).
local function nearest(tag: string, match: (Instance) -> boolean): (() -> Vector3?)?
	local me = myPosition()
	local best: Instance? = nil
	local bestDistance = math.huge
	for _, instance in CollectionService:GetTagged(tag) do
		if match(instance) then
			local at = if instance:IsA("BasePart")
				then instance.Position
				elseif instance:IsA("Model") then instance:GetPivot().Position
				else nil
			local distance = if at and me then (at - me).Magnitude elseif at then 0 else math.huge
			if distance < bestDistance then
				best, bestDistance = instance, distance
			end
		end
	end
	local found = best
	if not found then
		return nil
	end
	return function(): Vector3?
		if not found.Parent then
			return nil
		elseif found:IsA("BasePart") then
			return found.Position
		elseif found:IsA("Model") then
			return found:GetPivot().Position
		end
		return nil
	end
end

-- The quest board / giver body that serves `giver` (Tavern: the board).
local function giverStation(giver: string): (() -> Vector3?)?
	local exact = nearest(MapTags.Station, function(part)
		return part:GetAttribute("Station") == "Quests" and part:GetAttribute("Giver") == giver
	end)
	if exact then
		return exact
	end
	if PlaceInfo.kind() == "Tavern" then
		return nearest(MapTags.Station, function(part)
			return part:GetAttribute("Station") == "Quests" and part:GetAttribute("Giver") == nil
		end)
	end
	return nil
end

local function resolve(target: QuestText.Target?): (() -> Vector3?)?
	if not target then
		return nil
	end
	local id = target.id
	if target.kind == "anchor" then
		local part = anchorPart(id)
		return if part
			then function(): Vector3?
				return if part.Parent then part.Position else nil
			end
			else nil
	elseif target.kind == "station" then
		return giverStation(id)
	elseif target.kind == "container" then
		return nearest(MapTags.Container, function(part)
			return part:GetAttribute("ContainerType") == id
		end)
	elseif target.kind == "building" then
		return nearest(MapTags.Building, function(model)
			return model:GetAttribute("BuildingType") == id
		end)
	elseif target.kind == "enemy" then
		return nearest(MapTags.EnemySpawn, function(part)
			return part:GetAttribute("EnemyType") == id
		end) or nearest(MapTags.Guard, function(model)
			return model:GetAttribute("EnemyType") == id
		end)
	elseif target.kind == "landmark" then
		return nearest(MapTags.Landmark, function()
			return true
		end)
	end
	return nil
end

-- Can a board quest be taken where the player stands? (Tavern: the board
-- offers everything; a map: within reach of that giver.)
local function boardHere(giver: string): boolean
	if PlaceInfo.kind() == "Tavern" then
		return true
	end
	local at = giverStation(giver)
	local me = myPosition()
	local spot = at and at()
	return spot ~= nil and me ~= nil and (spot - me).Magnitude <= Quests.GiverRange
end

local function pointLabel(info: QuestText.Info): string
	if info.active and not info.ready then
		return info.place or info.title
	end
	return info.giver or info.title
end

-- Points the shared pointer at the quest's next place; false = not in this place.
local function showWay(info: QuestText.Info): boolean
	local getter = resolve(info.target)
	if not getter then
		return false
	end
	QuestPointer.point(`quest:{info.id}`, getter, pointLabel(info))
	return true
end

function QuestController:Start()
	local gui = Ui.screen("Quests", 6)
	QuestPointer.attach(gui) -- 0.49: the shared pointer draws in this screen
	local stations = Stations.new(gui)
	local body = stations:window("Quests", "Quests", Vector2.new(600, 440))
	local list = Ui.list(body, UDim2.fromScale(1, 1), UDim2.new())
	local frame = body.Parent :: Frame

	local tracker = Ui.label(gui, "", UDim2.fromOffset(300, 90), UDim2.new(1, -310, 0, 120), 13)
	tracker.TextYAlignment = Enum.TextYAlignment.Top
	tracker.TextWrapped = true
	tracker.TextStrokeTransparency = 0.5

	local snapshot: any = nil
	local remaining: { [string]: any } = {}
	local shownHints: { [string]: boolean } = {}
	local expanded: { [string]: boolean } = {} -- 0.48 WP03 detail rows
	local more: { [string]: boolean } = {} -- 0.49 Journal cards opened with "More"
	local seenSteps: { [string]: string }? = nil -- 0.49 auto-point: quest id -> step
	local openShown = 12
	-- 0.48 WP03: the primary quest (nil = no copy / flag off / pins rule)
	local function focusId(): string?
		if not snapshot or #SettingsController:Pins() > 0 then
			return nil
		end
		local active: { QuestTracker.Active } = {}
		local any = false
		for _, entry in snapshot.active or {} do
			local copy = DiscoveryState.questCopy(entry.id)
			any = any or copy ~= nil
			table.insert(active, {
				id = entry.id,
				progress = entry.progress,
				required = entry.count,
				tier = copy and copy.tier,
			})
		end
		for _, entry in snapshot.authored or {} do
			if entry.active then
				local copy = DiscoveryState.questCopy(entry.id)
				any = any or copy ~= nil
				table.insert(active, {
					id = entry.id,
					progress = entry.progress,
					required = entry.required,
					tier = copy and copy.tier,
				})
			end
		end
		return if any then QuestTracker.primary(active, {}) else nil
	end
	local marker = Instance.new("BillboardGui")
	marker.Name = "QuestWaypoint"
	marker.Size = UDim2.fromOffset(180, 40)
	marker.AlwaysOnTop = true
	marker.StudsOffset = Vector3.new(0, 6, 0)
	local markerLabel = Ui.label(marker, "", UDim2.fromScale(1, 1), UDim2.new(), 14, Ui.Colors.Gold)
	markerLabel.TextStrokeTransparency = 0.3
	local function updateWaypoint()
		local target: BasePart? = nil
		local label = ""
		if snapshot and LocalPlayer:GetAttribute("QuestWaypoints") == true then
			local anyPinned = #SettingsController:Pins() > 0
			local focus = focusId()
			for _, entry in snapshot.authored or {} do
				if
					entry.active
					and entry.nextAnchor
					and (not anyPinned or pinned(entry.id))
					and (focus == nil or focus == entry.id)
				then
					target = anchorPart(entry.nextAnchor)
					if target then
						label = `{entry.title}: {QuestText.authored(entry).objective}`
						break
					end
				end
			end
		end
		markerLabel.Text = Text.format("Ui.Quest.Quest", { label = label })
		marker.Adornee = target :: any
		marker.Parent = if target then gui else nil
	end
	LocalPlayer:GetAttributeChangedSignal("QuestWaypoints"):Connect(updateWaypoint)
	local function showObjective(instance: Instance)
		if instance:IsA("ProximityPrompt") then
			local id, req = instance:GetAttribute("QuestId"), instance:GetAttribute("RequirementId")
			local steps = if typeof(id) == "string" then remaining[id] else nil
			instance.Enabled = typeof(req) == "string" and steps ~= nil and steps[req] ~= nil
		end
	end
	CollectionService:GetInstanceAddedSignal("AuthoredQuestPrompt"):Connect(showObjective)
	for _, prompt in CollectionService:GetTagged("AuthoredQuestPrompt") do
		showObjective(prompt)
	end

	-- 0.49: every quest in the snapshot as player text (active first)
	local function infos(): { QuestText.Info }
		local out = QuestText.list(snapshot)
		for _, info in out do
			if info.board and not info.active then
				local def = Quests.ById[info.id]
				info.here = def ~= nil and boardHere(def.giver)
			end
		end
		return out
	end

	-- 0.49 (F17): a quest just taken, or a step just done, points the way once
	local function autoPoint(rows: { QuestText.Info })
		local now: { [string]: string } = {}
		for _, info in rows do
			if info.active then
				now[info.id] = info.objective
			end
		end
		local before = seenSteps
		seenSteps = now
		if not before then
			return -- the first snapshot of the session: nothing changed yet
		end
		for _, info in rows do
			if info.active and before[info.id] ~= info.objective then
				if showWay(info) then
					return
				end
			end
		end
	end

	local refresh: () -> ()
	-- 0.49 Journal › Quests (Ui048): one action per card, the place, a pointer
	local function drawPage(kit: MenuKit.Kit)
		if not snapshot then
			kit.empty(Text.get("Ui.Quests.Loading"))
			return
		end
		local all = infos()
		local pins = SettingsController:Pins()
		local function cardActions(info: QuestText.Info): { MenuKit.CardAction }
			local actions: { MenuKit.CardAction } = {}
			if not info.active and info.here then
				table.insert(actions, {
					text = Text.get("Guide049.Accept"),
					onClick = function()
						Net.get("RequestQuestAccept"):FireServer(info.id)
					end,
				})
			end
			if info.active and info.ready then
				table.insert(actions, {
					text = Text.get("Guide049.HandIn"),
					onClick = function()
						Net.get("RequestQuestTurnIn"):FireServer(info.id)
					end,
				})
			end
			if resolve(info.target) then
				table.insert(actions, {
					text = Text.get("Guide049.ShowWay"),
					onClick = function()
						if showWay(info) then
							Nav.close() -- the pointer is in the world: let the player see it
						end
					end,
				})
			end
			if info.active then
				local on = table.find(pins, info.id) ~= nil
				table.insert(actions, {
					text = Text.get(if on then "Guide049.Unpin" else "Guide049.Pin"),
					onClick = function()
						SettingsController:SetPin(info.id, not on)
						MenuPages.changed("Quests")
					end,
				})
			end
			table.insert(actions, {
				text = Text.get(if more[info.id] then "Guide049.Less" else "Guide049.More"),
				onClick = function()
					more[info.id] = not more[info.id]
					MenuPages.changed("Quests")
				end,
			})
			return actions
		end
		local function card(info: QuestText.Info)
			local lines: { string } = {}
			if info.active or info.here then
				table.insert(lines, QuestText.line(info))
			else
				-- not here yet: who to talk to and where; the first step on "More"
				table.insert(
					lines,
					if info.board
						then Text.format("Quest049.Talk", { giver = info.giver or info.where })
						else Text.format(
							"Quest049.TalkAt",
							{ giver = info.giver or info.where, place = info.place or info.where }
						)
				)
			end
			if info.active and info.needs then
				table.insert(lines, info.needs)
			end
			if more[info.id] then
				if not info.active and not info.here then
					table.insert(lines, QuestText.line(info))
				end
				if info.story then
					table.insert(lines, Text.format("Guide049.Story", { text = info.story }))
				end
				if info.progress then
					table.insert(lines, info.progress)
				end
				table.insert(lines, Text.format("Ui.Quests.Where", { where = info.where }))
				if info.reward then
					table.insert(lines, Text.format("Ui.Contracts.Reward", { reward = info.reward }))
				end
				if info.context then
					table.insert(lines, info.context)
				end
			end
			local actions = cardActions(info)
			if info.active and more[info.id] then
				table.insert(actions, {
					text = Text.get("Guide049.Abandon"),
					onClick = function()
						Net.get("RequestQuestAbandon"):FireServer(info.id)
					end,
				})
			end
			local on = table.find(pins, info.id) ~= nil
			kit.card({
				title = info.title,
				subtitle = if info.ready then Text.get("Ui.Quests.Ready") else nil,
				lines = lines,
				progress = if info.active
						and info.have
						and info.need
					then {
						have = info.have,
						need = info.need,
						label = Text.format(
							"Quest049.StepOf",
							{ n = math.min(info.have + 1, info.need), total = info.need }
						),
					}
					else nil,
				accent = if info.ready then Ui.Colors.Good elseif on then Ui.Colors.Gold else nil,
				actions = actions,
			})
		end
		-- the deep expedition of this run (0.49 F9 / F10)
		local deep = DeepExpeditionController and DeepExpeditionController:Current()
		if deep then
			local lines: { string } = {}
			if deep.status == "Stopped" then
				table.insert(
					lines,
					Text.format("DeepRoute049.JournalPaused", { stage = deep.stage, stages = deep.stages })
				)
			elseif deep.status == "Done" then
				table.insert(lines, Text.get("DeepRoute049.JournalDone"))
			elseif type(deep.action) == "string" then
				table.insert(lines, Text.format("Quest049.Line", { action = deep.action, place = deep.place or "" }))
			end
			table.insert(lines, Text.format("DeepRoute049.Secured", { count = deep.cleared }))
			local actions: { MenuKit.CardAction } = {}
			if deep.status == "Stopped" then
				table.insert(actions, {
					text = Text.get("DeepRoute049.Resume"),
					onClick = function()
						DeepExpeditionController:Resume()
					end,
				})
			end
			kit.card({
				title = Text.format("DeepRoute049.JournalTitle", { name = deep.name }),
				lines = lines,
				progress = { have = deep.cleared, need = deep.stages },
				accent = Ui.Colors.Info,
				actions = actions,
			})
		end
		local active: { QuestText.Info }, hereOpen: { QuestText.Info }, away: { QuestText.Info } = {}, {}, {}
		for _, info in all do
			table.insert(if info.active then active elseif info.here then hereOpen else away, info)
		end
		kit.heading(Text.format("Guide049.NowActive", { n = #active, max = snapshot.max or Quests.MaxActive }))
		if #active == 0 then
			kit.text(Text.get("Guide049.NoneActive"), true)
		elseif #active >= (snapshot.max or Quests.MaxActive) then
			kit.text(Text.format("Guide049.Full", { max = snapshot.max or Quests.MaxActive }), true)
		end
		for _, info in active do
			card(info)
		end
		if #hereOpen > 0 then
			kit.heading(Text.format("Guide049.CanStartHere", { n = #hereOpen }))
			for _, info in hereOpen do
				card(info)
			end
		end
		if #away > 0 then
			kit.heading(Text.format("Guide049.CanStartElsewhere", { n = #away }))
			for index, info in away do
				if index > openShown then
					kit.row(
						Text.format("Ui.Quests.More", { n = #away - openShown }),
						Text.get("Ui.Quests.ShowMore"),
						function()
							openShown += 12
							MenuPages.changed("Quests")
						end
					)
					break
				end
				card(info)
			end
		end
		if #hereOpen == 0 and #away == 0 then
			-- an empty page always says where quests come from, with a way there
			if PlaceInfo.kind() == "Tavern" then
				kit.text(Text.get("Guide049.EmptyTavern"), true)
				local board = giverStation("")
				if board then
					kit.row(Text.get("Guide049.BoardTarget"), Text.get("Guide049.ShowWay"), function()
						QuestPointer.point("quest:board", board, Text.get("Guide049.BoardTarget"))
						Nav.close()
					end)
				end
			else
				kit.empty(Text.get("Guide049.EmptyMap"))
			end
		end
		-- deep routes that start in this map (only before one is taken)
		if DeepExpeditionController and not deep then
			local starts = DeepExpeditionController:Starts()
			if #starts > 0 then
				kit.heading(Text.get("DeepRoute049.Here"))
				for _, start in starts do
					local route = DeepExpeditions.ById[start.routeId]
					if route then
						local part = start.part
						kit.row(route.name, Text.get("Guide049.ShowWay"), function()
							QuestPointer.point(`deep:{route.id}`, function(): Vector3?
								return if part.Parent then part.Position else nil
							end, route.name)
							Nav.close()
						end)
					end
				end
			end
		end
	end

	refresh = function()
		if not snapshot then
			return
		end
		DiscoveryState.absorbQuestSnapshot(snapshot)
		local all = infos()
		autoPoint(all)
		local byId: { [string]: QuestText.Info } = {}
		for _, info in all do
			byId[info.id] = info
		end
		local lines: { string } = {}
		local lineIds: { string } = {}
		local anyPinned = #SettingsController:Pins() > 0
		-- 0.49 (F8): the tracker names the quest and ONLY its current step, with the place
		local function trackLine(id: string, fallback: string): string
			local info = byId[id]
			if not info then
				return fallback
			end
			local step = QuestText.line(info)
			if info.have and info.need then
				step ..= `  ({info.have}/{info.need})`
			end
			return Text.format("Guide049.Tracker", { title = info.title, line = step })
		end
		for _, entry in snapshot.active do
			local def = Quests.ById[entry.id]
			if def and (not anyPinned or pinned(entry.id)) then
				table.insert(lines, trackLine(entry.id, `• {def.displayName}: {entry.progress}/{entry.count}`))
				table.insert(lineIds, entry.id)
			end
		end
		table.clear(remaining)
		local activeTotal = #snapshot.active
		for _, entry in snapshot.authored or {} do
			if entry.active then
				activeTotal += 1
				remaining[entry.id] = entry.remaining
				if anyPinned and not pinned(entry.id) then
					continue
				end
				table.insert(lines, trackLine(entry.id, entry.title))
				table.insert(lineIds, entry.id)
			end
		end
		-- 0.48 WP03 (PX02-30): one primary quest in the tracker, the rest one tap away
		local focus = focusId()
		local focusAt = focus and table.find(lineIds, focus)
		if focusAt and #lines > 1 then
			lines = { lines[focusAt], Text.format("Guide049.TrackerMore", { n = #lines - 1 }) }
		end
		for _, prompt in CollectionService:GetTagged("AuthoredQuestPrompt") do
			showObjective(prompt)
		end
		tracker.Text = if #lines > 0
			then (if anyPinned then Text.get("Ui.Quest.PINNEDQUESTS") else Text.get("Ui.Quest.QUESTS")) .. table.concat(
				lines,
				"\n"
			)
			else ""
		tracker.Size = UDim2.fromOffset(300, 36 + 34 * #lines)
		tracker.Visible = SettingsController:Get("Hud_Quests") ~= false
		updateWaypoint()
		MenuPages.changed("Quests")

		if not frame.Visible then
			return
		end
		local station = (stations.handlers.Quests.window :: Stations.Window).station
		local giver = station and station:GetAttribute("Giver")
		Ui.clearRows(list)
		local order = 0
		local function header(text: string)
			order += 1
			Ui.label(list, text, UDim2.new(1, -8, 0, 22), nil, 14, Ui.Colors.Gold).LayoutOrder = order
		end
		-- 0.48 WP03 quest copy rows ------------------------------------------
		local function note(text: string)
			order += 1
			local height = 18 + 15 * math.floor(#text / 90)
			local label = Ui.label(list, text, UDim2.new(1, -8, 0, height), nil, 12, Ui.Colors.Muted)
			label.LayoutOrder = order
		end
		-- 0.49: the row leads with what to do now and where (QuestText)
		local function summaryOf(id: string, fallback: string): string
			local info = byId[id]
			if info then
				return QuestText.line(info)
			end
			local copy = DiscoveryState.questCopy(id)
			return if copy then copy.summary else fallback
		end
		local function detailsAction(actions: { ItemUi.Action }, id: string)
			if DiscoveryState.questCopy(id) then
				table.insert(actions, {
					text = Text.get(if expanded[id] then "Ui.QuestCopy.Hide" else "Ui.QuestCopy.Details"),
					onClick = function()
						expanded[id] = not expanded[id]
						refresh()
					end,
				})
			end
		end
		local function wayAction(actions: { ItemUi.Action }, id: string)
			local info = byId[id]
			if info and resolve(info.target) then
				table.insert(actions, {
					text = Text.get("Guide049.ShowWay"),
					onClick = function()
						showWay(info)
					end,
				})
			end
		end
		local function details(id: string, active: boolean, progress: number?, required: number?)
			local copy = DiscoveryState.questCopy(id)
			if not copy or not expanded[id] then
				return
			end
			note(Text.format("Ui.QuestCopy.TierWhere", {
				tier = Text.get(`Ui.QuestCopy.Tier.{copy.tier}`),
				where = copy.where,
			}))
			for _, text in copy.requirements do
				note(Text.format("Ui.QuestCopy.Needs", { text = text }))
			end
			for _, after in copy.after do
				note(Text.format("Ui.QuestCopy.After", { text = after.how }))
			end
			for index, step in copy.steps do
				note(Text.format("Ui.QuestCopy.Step", { n = index, text = step }))
			end
			note(Text.format("Ui.QuestCopy.Finish", { text = copy.finish }))
			note(Text.format("Ui.QuestCopy.Failure", { text = copy.failure }))
			if copy.auto then
				note(Text.format("Ui.QuestCopy.Auto", { text = copy.auto }))
			end
			if copy.clue and shownHints[id] then
				note(Text.format("Ui.QuestCopy.Clue", { text = copy.clue }))
			end
			local state = QuestTracker.state(active, progress, required)
			local line = if state == "ready"
				then copy.lines.ready
				elseif state == "active" then Text.format("QuestCopy.Line.ProgressOf", {
					done = progress or 0,
					total = required or #copy.steps,
					next = copy.steps[math.min(#copy.steps, (progress or 0) + 1)] or copy.summary,
				})
				else copy.lines.offer
			note(Text.format("Ui.QuestCopy.Says", { text = line }))
			local story = copy.story or {}
			for _, text in { story.offer, story.turnIn, story.lore } do
				if type(text) == "string" and text ~= "" then
					note(Text.format("Ui.QuestCopy.Story", { text = text }))
				end
			end
		end
		header(Text.format("Ui.Quest.Active", { activeTotal = activeTotal, max = snapshot.max }))
		for _, entry in snapshot.active do
			local def = Quests.ById[entry.id]
			if def then
				order += 1
				local actions: { ItemUi.Action } = {
					{
						text = Text.get("Guide049.Abandon"),
						onClick = function()
							Net.get("RequestQuestAbandon"):FireServer(def.id)
						end,
					},
					{
						text = Text.get(if pinned(def.id) then "Guide049.Unpin" else "Guide049.Pin"),
						onClick = function()
							SettingsController:SetPin(def.id, not pinned(def.id))
						end,
					},
				}
				if def.task.kind == "TurnIn" then
					table.insert(actions, 1, {
						text = Text.get("Guide049.HandIn"),
						onClick = function()
							Net.get("RequestQuestTurnIn"):FireServer(def.id)
						end,
					})
				end
				wayAction(actions, def.id)
				detailsAction(actions, def.id)
				ItemUi.row(
					list,
					order,
					`{def.displayName} ({entry.progress}/{entry.count})  ·  {summaryOf(def.id, def.description)}`,
					Ui.Colors.Gold,
					actions,
					150
				)
				details(def.id, true, entry.progress, entry.count)
			end
		end
		header(
			if typeof(giver) == "string" and Quests.Givers[giver]
				then Quests.Givers[giver].displayName
				else Text.get("Ui.Quest.QuestBoard")
		)
		for _, entry in snapshot.authored or {} do
			-- 0.49: a station lists what can be taken HERE (the Journal lists the rest)
			if not entry.active and entry.here == false then
				continue
			end
			order += 1
			local actions: { ItemUi.Action } = {}
			local id = entry.id
			if entry.active then
				table.insert(actions, {
					text = Text.get("Guide049.Abandon"),
					onClick = function()
						Net.get("RequestQuestAbandon"):FireServer(id)
					end,
				})
				table.insert(actions, {
					text = Text.get(if pinned(id) then "Guide049.Unpin" else "Guide049.Pin"),
					onClick = function()
						SettingsController:SetPin(id, not pinned(id))
					end,
				})
				if entry.progress == entry.required then
					table.insert(actions, {
						text = Text.get("Guide049.HandIn"),
						onClick = function()
							Net.get("RequestQuestTurnIn"):FireServer(id)
						end,
					})
				end
				wayAction(actions, id)
			else
				table.insert(actions, {
					text = Text.get("Guide049.Accept"),
					onClick = function()
						Net.get("RequestQuestAccept"):FireServer(id)
					end,
				})
			end
			local text = if entry.active then `{entry.title} ({entry.progress}/{entry.required})` else entry.title
			if entry.prerequisites and #entry.prerequisites > 0 then
				text ..= ` · after: {table.concat(entry.prerequisites, ", ")}`
			end
			local hint = if shownHints[id] then `Hint: {entry.hint or "none"}` else ""
			if entry.hint and not shownHints[id] then
				table.insert(actions, {
					text = "Hint",
					onClick = function()
						shownHints[id] = true
						refresh()
					end,
				})
			end
			if entry.eclipse then
				local window = entry.eclipse
				local untilTime = if window.open then window.endsAt else window.startsAt
				local minutes = math.max(0, math.ceil((untilTime - workspace:GetServerTimeNow()) / 60))
				hint ..= if window.open then ` Eclipse closes in {minutes} min.` else ` Eclipse opens in {minutes} min.`
			end
			detailsAction(actions, id)
			ItemUi.row(list, order, `{text} · {summaryOf(id, entry.detail)} {hint}`, Ui.Colors.Gold, actions, 72)
			details(id, entry.active == true, entry.progress, entry.required)
		end
		for _, questId in snapshot.available do
			local def = Quests.ById[questId]
			if def and (typeof(giver) ~= "string" or giver == "" or def.giver == giver) then
				order += 1
				local who = Quests.Givers[def.giver].displayName
				local offer: { ItemUi.Action } = {
					{
						text = Text.get("Guide049.Accept"),
						onClick = function()
							Net.get("RequestQuestAccept"):FireServer(def.id)
						end,
					},
				}
				detailsAction(offer, def.id)
				ItemUi.row(
					list,
					order,
					`{def.displayName}{if def.police then " (police)" else ""}  ·  {summaryOf(def.id, def.description)}  ·  {who}  ·  {rewardText(
						def
					)}`,
					1,
					offer,
					72
				)
				details(def.id, false)
			end
		end
	end

	Net.get("QuestSnapshot").OnClientEvent:Connect(function(newSnapshot: any)
		snapshot = newSnapshot
		refresh()
	end)
	SettingsController:Watch(function()
		refresh()
	end)
	Net.get("SettingsSnapshot").OnClientEvent:Connect(function()
		task.defer(refresh) -- pins changed (SettingsController updated first)
	end)
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if frame.Visible then
			Net.get("RequestQuestSnapshot"):FireServer()
		end
		refresh()
	end)
	-- 0.49 Journal › Quests (the book's page; flag off = MenuController's own page)
	if FeatureFlags.isEnabled("Ui048") then
		MenuPages.register("Quests", {
			draw = drawPage,
			ready = function()
				return snapshot ~= nil
			end,
		})
		if DeepExpeditionController then
			DeepExpeditionController:OnChanged(function()
				MenuPages.changed("Quests")
			end)
		end
	end
	local exitMarker = Instance.new("BillboardGui")
	exitMarker.Name = "TutorialExitMarker"
	exitMarker.Size = UDim2.fromOffset(150, 30)
	exitMarker.AlwaysOnTop = true
	Ui.label(exitMarker, Text.get("Ui.Quest.KnownExit"), UDim2.fromScale(1, 1), nil, 15, Ui.Colors.Gold)
	local markerPart: Part? = nil
	local function showExitMarker()
		local at = LocalPlayer:GetAttribute("QuestExitMarker")
		if typeof(at) == "Vector3" then
			local pin = markerPart or Instance.new("Part")
			pin.Size = Vector3.one
			pin.Anchored = true
			pin.CanCollide = false
			pin.CanTouch = false
			pin.CanQuery = false
			pin.Transparency = 1
			pin.Position = at + Vector3.yAxis * 4
			pin.Parent = workspace
			exitMarker.Adornee = pin
			markerPart = pin
		elseif markerPart then
			markerPart:Destroy()
			markerPart = nil
		end
	end
	exitMarker.Parent = gui
	LocalPlayer:GetAttributeChangedSignal("QuestExitMarker"):Connect(showExitMarker)
	showExitMarker()
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	stations:start()
end

return QuestController
