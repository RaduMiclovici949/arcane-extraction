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

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Quests = require(Shared.Config.Quests)
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local ItemUi = require(Util.ItemUi)
local Stations = require(Util.Stations)

local LocalPlayer = Players.LocalPlayer

local QuestController = {}
local SettingsController: any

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
end

local function pinned(id: string): boolean
	return table.find(SettingsController:Pins(), id) ~= nil
end

function QuestController:Start()
	local gui = Ui.screen("Quests", 6)
	local stations = Stations.new(gui)
	local body = stations:window("Quests", "Quests", Vector2.new(600, 440))
	local list = Ui.list(body, UDim2.fromScale(1, 1), UDim2.new())
	local frame = body.Parent :: Frame

	local tracker = Ui.label(gui, "", UDim2.fromOffset(300, 90), UDim2.new(1, -310, 0, 120), 13)
	tracker.TextYAlignment = Enum.TextYAlignment.Top
	tracker.TextStrokeTransparency = 0.5

	local snapshot: any = nil
	local remaining: { [string]: any } = {}
	local shownHints: { [string]: boolean } = {}
	local marker = Instance.new("BillboardGui")
	marker.Name = "QuestWaypoint"
	marker.Size = UDim2.fromOffset(180, 40)
	marker.AlwaysOnTop = true
	marker.StudsOffset = Vector3.new(0, 6, 0)
	local markerLabel = Ui.label(marker, "", UDim2.fromScale(1, 1), UDim2.new(), 14, Ui.Colors.Gold)
	markerLabel.TextStrokeTransparency = 0.3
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
	local function updateWaypoint()
		local target: BasePart? = nil
		local label = ""
		if snapshot and LocalPlayer:GetAttribute("QuestWaypoints") == true then
			local anyPinned = #SettingsController:Pins() > 0
			for _, entry in snapshot.authored or {} do
				if entry.active and entry.nextAnchor and (not anyPinned or pinned(entry.id)) then
					target = anchorPart(entry.nextAnchor)
					if target then
						label = `{entry.title}: {entry.nextLabel or "objective"}`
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
	local function refresh()
		if not snapshot then
			return
		end
		local lines: { string } = {}
		local anyPinned = #SettingsController:Pins() > 0
		for _, entry in snapshot.active do
			local def = Quests.ById[entry.id]
			if def and (not anyPinned or pinned(entry.id)) then
				table.insert(lines, `• {def.displayName}: {entry.progress}/{entry.count}`)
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
				table.insert(
					lines,
					`{entry.title} ({entry.progress}/{entry.required}) · {entry.nextLabel or "Return to the giver"}`
				)
			end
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
		tracker.Visible = SettingsController:Get("Hud_Quests") ~= false
		updateWaypoint()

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
		header(Text.format("Ui.Quest.Active", { activeTotal = activeTotal, max = snapshot.max }))
		for _, entry in snapshot.active do
			local def = Quests.ById[entry.id]
			if def then
				order += 1
				local actions: { ItemUi.Action } = {
					{
						text = "Abandon",
						onClick = function()
							Net.get("RequestQuestAbandon"):FireServer(def.id)
						end,
					},
					{
						text = if pinned(def.id) then "Unpin" else "Pin",
						onClick = function()
							SettingsController:SetPin(def.id, not pinned(def.id))
						end,
					},
				}
				if def.task.kind == "TurnIn" then
					table.insert(actions, 1, {
						text = "Hand in",
						onClick = function()
							Net.get("RequestQuestTurnIn"):FireServer(def.id)
						end,
					})
				end
				ItemUi.row(
					list,
					order,
					`{def.displayName} ({entry.progress}/{entry.count})  ·  {def.description}`,
					Ui.Colors.Gold,
					actions,
					150
				)
			end
		end
		header(
			if typeof(giver) == "string" and Quests.Givers[giver]
				then Quests.Givers[giver].displayName
				else Text.get("Ui.Quest.QuestBoard")
		)
		for _, entry in snapshot.authored or {} do
			order += 1
			local actions: { ItemUi.Action } = {}
			local id = entry.id
			if entry.active then
				table.insert(actions, {
					text = "Abandon",
					onClick = function()
						Net.get("RequestQuestAbandon"):FireServer(id)
					end,
				})
				table.insert(actions, {
					text = if pinned(id) then "Unpin" else "Pin",
					onClick = function()
						SettingsController:SetPin(id, not pinned(id))
					end,
				})
				if entry.progress == entry.required then
					table.insert(actions, {
						text = "Hand in",
						onClick = function()
							Net.get("RequestQuestTurnIn"):FireServer(id)
						end,
					})
				end
			else
				table.insert(actions, {
					text = "Accept",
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
			ItemUi.row(list, order, `{text} · {entry.detail} {hint}`, Ui.Colors.Gold, actions, 72)
		end
		for _, questId in snapshot.available do
			local def = Quests.ById[questId]
			if def and (typeof(giver) ~= "string" or giver == "" or def.giver == giver) then
				order += 1
				local who = Quests.Givers[def.giver].displayName
				ItemUi.row(
					list,
					order,
					`{def.displayName}{if def.police then " (police)" else ""}  ·  {def.description}  ·  {who}  ·  {rewardText(
						def
					)}`,
					1,
					{
						{
							text = "Accept",
							onClick = function()
								Net.get("RequestQuestAccept"):FireServer(def.id)
							end,
						},
					},
					72
				)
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
