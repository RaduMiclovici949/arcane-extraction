--!strict
-- 0.48 WP02 Adventure Guide card (Bible §11; docs/audits/0.48/GUIDE.md).
-- Display + intent only: shows the server's GuideSnapshot (one primary, at
-- most three alternatives, the reason, destination, duration band, risk,
-- reward category and requirements) and sends RequestGuide. Nothing here
-- decides eligibility or grants anything; following a card still goes
-- through the owner's own station / remote.
--   * compact card on the left, never modal; "Less / More" (Minimal), and
--     the Guide button (N, or the TouchActions "Guide" button on touch)
--     toggles it; Hidden mode hides the card, never access (Browse stays)
--   * "Show me the way": an optional beam + marker to the KNOWN public
--     station of this place (no teleport, no trail left behind: it clears on
--     arrival, on a new primary, or after WAY_SECONDS)
--   * Browse all / Ambitions / Preferences windows, all closable
--   * hidden while the tutorial panel shows a step ("TutorialStep") and on
--     an expedition (the run HUD has the floor)
-- Placeholder look (final art 0.5); text from Config/Strings048/Guide.
-- 0.48 WP08 (Ui048): the card is the "Guide" foreground layer (one hint /
-- teaching card at a time, Util/Foreground) and the windows are a modal
-- sheet (Util/Modal); the menu's Adventure group opens Browse (OpenBrowse).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local Activities = require(Shared.Config.Activities)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local TouchActions = require(script.Parent.Parent.Parent.Util.TouchActions)
local Foreground = require(script.Parent.Parent.Parent.Util.Foreground)
local Modal = require(script.Parent.Parent.Parent.Util.Modal)

local LocalPlayer = Players.LocalPlayer

local GuideController = {}

local RequestGuide = Net.get("RequestGuide")

local WAY_SECONDS = 120 -- [DEFAULT] (0.48 autonomous design) a beam never lingers
local ARRIVE_STUDS = 12

local snapshot: any = nil
local bound = false
local collapsed = false
local open = true
local way: { beam: Beam, a0: Attachment, a1: Attachment, marker: BillboardGui, id: string, started: number }? = nil

local function request(action: string, arg: any?)
	RequestGuide:FireServer(action, arg)
end

local function rowHeight(): number
	return if TouchActions.enabled() then 40 else 28
end

---------------------------------------------------------------------------
-- "Show me the way" (known public stations in this place only)
---------------------------------------------------------------------------

local function clearWay()
	if way then
		way.beam:Destroy()
		way.a0:Destroy()
		way.a1:Destroy()
		way.marker:Destroy()
		way = nil
	end
end

local function findStation(id: string): BasePart?
	if not Activities.GuideStations[id] then
		return nil
	end
	for _, part in CollectionService:GetTagged(MapTags.Station) do
		if part:IsA("BasePart") and part:GetAttribute("Station") == id and part:IsDescendantOf(workspace) then
			return part
		end
	end
	return nil
end

local function showWay(id: string): boolean
	clearWay()
	local station = findStation(id)
	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not station or not root or not root:IsA("BasePart") then
		return false
	end
	local a0 = Instance.new("Attachment")
	a0.Name = "GuideWayFrom"
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Name = "GuideWayTo"
	a1.Position = Vector3.new(0, station.Size.Y / 2 + 2, 0)
	a1.Parent = station
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new(Ui.Colors.Gold)
	beam.Width0 = 0.4
	beam.Width1 = 0.4
	beam.FaceCamera = true
	beam.Transparency = NumberSequence.new(0.35)
	beam.Parent = root
	local marker = Instance.new("BillboardGui")
	marker.Name = "GuideWayMarker"
	marker.Size = UDim2.fromOffset(160, 36)
	marker.StudsOffset = Vector3.new(0, station.Size.Y / 2 + 4, 0)
	marker.AlwaysOnTop = false -- never through walls
	marker.Adornee = station
	Ui.label(marker, Text.get(`Guide.Dest.Station.{id}`), UDim2.fromScale(1, 1), nil, 14, Ui.Colors.Gold).TextXAlignment =
		Enum.TextXAlignment.Center
	marker.Parent = LocalPlayer:WaitForChild("PlayerGui")
	local started = os.clock()
	way = { beam = beam, a0 = a0, a1 = a1, marker = marker, id = id, started = started }
	task.spawn(function()
		while way and way.started == started do
			local current = way
			local here = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
			local arrived = here
				and here:IsA("BasePart")
				and (here.Position - station.Position).Magnitude <= ARRIVE_STUDS
			if arrived or os.clock() - current.started > WAY_SECONDS or not station:IsDescendantOf(workspace) then
				clearWay()
				break
			end
			task.wait(0.5)
		end
	end)
	return true
end

---------------------------------------------------------------------------
-- Windows (Browse all / Ambitions / Preferences)
---------------------------------------------------------------------------

local gui: ScreenGui
local window: Frame
local windowTitle: TextLabel
local windowList: ScrollingFrame
local windowKind = ""
local catalogKind = ""

local function closeWindow()
	window.Visible = false
	windowKind = ""
	Modal.closed("GuideWindow")
end

local function addText(text: string, size: number?, color: Color3?, order: number): TextLabel
	local label = Ui.label(windowList, text, UDim2.new(1, -8, 0, 0), nil, size or 13, color)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.LayoutOrder = order
	return label
end

local function addButtons(order: number, buttons: { { text: string, onClick: () -> () } }): Frame
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, -8, 0, rowHeight())
	row.LayoutOrder = order
	row.Parent = windowList
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 6)
	layout.Parent = row
	for _, spec in buttons do
		local button = Ui.button(row, spec.text, UDim2.fromScale(0, 1), spec.onClick)
		button.AutomaticSize = Enum.AutomaticSize.X
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 8)
		pad.PaddingRight = UDim.new(0, 8)
		pad.Parent = button
	end
	return row
end

local renderWindow: () -> ()

local function openWindow(kind: string)
	windowKind = kind
	window.Visible = true
	Modal.opened("GuideWindow")
	renderWindow()
end

local function cardLines(card: any): string
	local where = card.destination.label
	if not card.destination.here then
		where = `{card.destination.placeLabel}: {where}`
	end
	return Text.format("Ui.GuideController.Where", { where = where })
		.. "\n"
		.. Text.format("Ui.GuideController.Facts", { duration = card.duration, risk = card.risk, reward = card.reward })
end

function renderWindow()
	if not window.Visible or not snapshot then
		return
	end
	Ui.clearRows(windowList)
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end
	if windowKind == "Browse" then
		windowTitle.Text = Text.get("Ui.GuideController.Browse")
		if #snapshot.all == 0 then
			addText(Text.get("Guide.Empty"), 14, nil, nextOrder())
		end
		for _, card in snapshot.all do
			addText(card.title, 14, Ui.Colors.Text, nextOrder())
			addText(cardLines(card), 12, Ui.Colors.Muted, nextOrder())
			addButtons(nextOrder(), {
				{
					text = Text.get("Ui.GuideController.Follow"),
					onClick = function()
						request("Track", card.key)
					end,
				},
				{
					text = Text.get("Ui.GuideController.Pin"),
					onClick = function()
						request("Pin", `Activity:{card.key}`)
					end,
				},
			})
		end
		if #snapshot.locked > 0 then
			addText(Text.get("Ui.GuideController.NotYet"), 14, Ui.Colors.Muted, nextOrder())
			for _, card in snapshot.locked do
				addText(`{card.title}: {card.why}`, 12, Ui.Colors.Muted, nextOrder())
			end
		end
	elseif windowKind == "Ambitions" then
		windowTitle.Text = Text.get("Ui.GuideController.Ambitions")
		if #snapshot.ambitions == 0 then
			addText(Text.get("Ui.GuideController.NoAmbitions"), 13, Ui.Colors.Muted, nextOrder())
		end
		for _, goal in snapshot.ambitions do
			local header = `{goal.kindLabel}: {goal.name} ({goal.stateLabel})`
			addText(header, 14, if goal.highlighted then Ui.Colors.Gold else Ui.Colors.Text, nextOrder())
			if goal.why then
				addText(goal.why, 12, Ui.Colors.Muted, nextOrder())
			end
			for _, step in goal.steps do
				addText(`{if step.done then "[x]" else "[ ]"} {step.text}`, 12, nil, nextOrder())
			end
			local buttons = {
				{
					text = Text.get("Ui.GuideController.Unpin"),
					onClick = function()
						request("Unpin", goal.key)
					end,
				},
			}
			if not goal.highlighted then
				table.insert(buttons, {
					text = Text.get("Ui.GuideController.Highlight"),
					onClick = function()
						request("Highlight", goal.key)
					end,
				})
			end
			addButtons(nextOrder(), buttons)
		end
		addText(Text.get("Ui.GuideController.Choose"), 14, Ui.Colors.Info, nextOrder())
		local kinds = {}
		for _, kind in Activities.GoalKinds do
			if kind ~= "Activity" then
				table.insert(kinds, {
					text = Text.get(`Guide.Kind.{kind}`),
					onClick = function()
						catalogKind = kind
						request("Catalog", kind)
					end,
				})
			end
		end
		addButtons(nextOrder(), kinds)
	elseif windowKind == "Prefs" then
		windowTitle.Text = Text.get("Ui.GuideController.Prefs")
		local prefs = snapshot.prefs
		addText(Text.get("Ui.GuideController.Interests"), 14, nil, nextOrder())
		local interestButtons = {}
		for _, tag in Activities.Interests do
			local on = table.find(prefs.interests, tag) ~= nil
			table.insert(interestButtons, {
				text = (if on then "* " else "") .. Text.get(`Ui.GuideController.Interest.{tag}`),
				onClick = function()
					local list = table.clone(prefs.interests)
					local index = table.find(list, tag)
					if index then
						table.remove(list, index)
					else
						table.insert(list, tag)
					end
					request("Prefs", { interests = list })
				end,
			})
		end
		addButtons(nextOrder(), { interestButtons[1], interestButtons[2], interestButtons[3], interestButtons[4] })
		addButtons(nextOrder(), { interestButtons[5], interestButtons[6], interestButtons[7] })
		addText(Text.get("Ui.GuideController.Session"), 14, nil, nextOrder())
		local sessions = {}
		for _, session in Activities.Sessions do
			local name = if session == "" then "Any" else session
			table.insert(sessions, {
				text = (if prefs.session == session then "* " else "") .. Text.get(`Ui.GuideController.Session.{name}`),
				onClick = function()
					request("Prefs", { session = session })
				end,
			})
		end
		addButtons(nextOrder(), sessions)
		addText(Text.get("Ui.GuideController.Mode"), 14, nil, nextOrder())
		local modes = {}
		for _, mode in Activities.Modes do
			table.insert(modes, {
				text = (if prefs.mode == mode then "* " else "") .. Text.get(`Ui.GuideController.Mode.{mode}`),
				onClick = function()
					request("Prefs", { mode = mode })
				end,
			})
		end
		addButtons(nextOrder(), modes)
	end
end

local function renderCatalog(rows: any)
	if windowKind ~= "Ambitions" then
		return
	end
	renderWindow()
	local order = 1000
	for _, row in rows do
		order += 1
		addButtons(order, {
			{
				text = if row.tier then `{row.name} (T{row.tier})` else row.name,
				onClick = function()
					request("Pin", row.key)
				end,
			},
		})
	end
end

---------------------------------------------------------------------------
-- The card
---------------------------------------------------------------------------

local panel: Frame
local body: ScrollingFrame
local toggle: TextButton

local function suppressed(): boolean
	return typeof(LocalPlayer:GetAttribute("TutorialStep")) == "string"
		or snapshot == nil
		or snapshot.place == "Map"
		or snapshot.mode == "Hidden"
		or not open
end

local function addCardText(text: string, size: number, color: Color3?, order: number)
	local label = Ui.label(body, text, UDim2.new(1, -8, 0, 0), nil, size, color)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.LayoutOrder = order
end

local function addCardButtons(order: number, buttons: { { text: string, onClick: () -> () } })
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, -8, 0, rowHeight())
	row.LayoutOrder = order
	row.Parent = body
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 4)
	layout.Parent = row
	for _, spec in buttons do
		local button = Ui.button(row, spec.text, UDim2.fromScale(0, 1), spec.onClick)
		button.AutomaticSize = Enum.AutomaticSize.X
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 6)
		pad.PaddingRight = UDim.new(0, 6)
		pad.Parent = button
	end
end

local function render()
	local wants = not suppressed()
	Foreground.want("Guide", wants)
	panel.Visible = wants and Foreground.allowed("Guide")
	if not panel.Visible then
		clearWay()
		return
	end
	Ui.clearRows(body)
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end
	local minimal = collapsed or snapshot.mode == "Minimal"
	local primary = snapshot.primary
	addCardButtons(nextOrder(), {
		{
			text = Text.get(if minimal then "Ui.GuideController.Expand" else "Ui.GuideController.Minimize"),
			onClick = function()
				collapsed = not minimal
				if snapshot.mode == "Minimal" and not collapsed then
					request("Prefs", { mode = "Full" })
				end
				render()
			end,
		},
		{
			text = Text.get("Ui.GuideController.Browse"),
			onClick = function()
				openWindow("Browse")
			end,
		},
	})
	if snapshot.status then
		addCardText(snapshot.status, 14, Ui.Colors.Info, nextOrder())
		return
	end
	if snapshot.stopPoint and not minimal then
		addCardText(snapshot.stopPoint, 13, Ui.Colors.Good, nextOrder())
	end
	if not primary then
		addCardText(snapshot.empty or Text.get("Guide.Empty"), 14, nil, nextOrder())
		return
	end
	addCardText(primary.title, 15, Ui.Colors.Gold, nextOrder())
	if minimal then
		return
	end
	addCardText(cardLines(primary), 12, Ui.Colors.Muted, nextOrder())
	if primary.why then
		addCardText(Text.format("Ui.GuideController.Why", { why = primary.why }), 12, nil, nextOrder())
	end
	if #primary.requires > 0 then
		addCardText(
			Text.format("Ui.GuideController.Needs", { needs = table.concat(primary.requires, ", ") }),
			12,
			Ui.Colors.Muted,
			nextOrder()
		)
	end
	local buttons = {}
	if primary.destination.kind == "Station" and primary.destination.here and findStation(primary.destination.id) then
		local showing = way ~= nil and way.id == primary.destination.id
		table.insert(buttons, {
			text = Text.get(if showing then "Ui.GuideController.HideWay" else "Ui.GuideController.ShowWay"),
			onClick = function()
				if showing then
					clearWay()
				else
					showWay(primary.destination.id)
				end
				render()
			end,
		})
	end
	table.insert(buttons, {
		text = Text.get("Ui.GuideController.Refresh"),
		onClick = function()
			request("Refresh")
		end,
	})
	table.insert(buttons, {
		text = Text.get("Ui.GuideController.Dismiss"),
		onClick = function()
			request("Dismiss", primary.key)
		end,
	})
	addCardButtons(nextOrder(), buttons)
	if #snapshot.alternatives > 0 then
		addCardText(Text.get("Ui.GuideController.OrTry"), 12, Ui.Colors.Muted, nextOrder())
		for _, alternative in snapshot.alternatives do
			addCardButtons(nextOrder(), {
				{
					text = alternative.title,
					onClick = function()
						request("Track", alternative.key)
					end,
				},
			})
		end
	end
	addCardButtons(nextOrder(), {
		{
			text = Text.get("Ui.GuideController.Ambitions"),
			onClick = function()
				openWindow("Ambitions")
			end,
		},
		{
			text = Text.get("Ui.GuideController.Prefs"),
			onClick = function()
				openWindow("Prefs")
			end,
		},
	})
end

function GuideController:Start()
	gui = Ui.screen("AdventureGuide", 5)
	local touch = TouchActions.enabled()
	local width = if touch then 270 else 300
	panel = Ui.panel(gui, UDim2.fromOffset(width, 250), UDim2.new(0, 10, 0.3, 0))
	panel.Visible = false
	local header =
		Ui.label(panel, Text.get("Ui.GuideController.Title"), UDim2.new(1, -16, 0, 18), UDim2.fromOffset(8, 4), 12)
	header.TextColor3 = Ui.Colors.Muted
	body = Ui.list(panel, UDim2.new(1, -8, 1, -26), UDim2.fromOffset(6, 22))

	window = Ui.panel(
		gui,
		UDim2.fromOffset(if touch then 340 else 420, 360),
		UDim2.fromScale(0.5, 0.5),
		Vector2.new(0.5, 0.5)
	)
	window.Visible = false
	Modal.register("GuideWindow", "sheet", function()
		window.Visible = false
		windowKind = ""
	end)
	windowTitle = Ui.label(window, "", UDim2.new(1, -90, 0, 24), UDim2.fromOffset(10, 6), 16)
	local close = Ui.button(window, Text.get("Ui.GuideController.Close"), UDim2.fromOffset(70, 26), closeWindow)
	close.Position = UDim2.new(1, -80, 0, 6)
	windowList = Ui.list(window, UDim2.new(1, -16, 1, -44), UDim2.fromOffset(8, 38))

	toggle = Ui.button(gui, Text.get("Ui.GuideController.Toggle"), UDim2.fromOffset(64, 26), function()
		-- Hidden: the toggle only opens Browse and leaves the card state alone
		-- (B03 bench: flipping it invisibly kept the card shut after Full)
		if snapshot and snapshot.mode == "Hidden" then
			openWindow("Browse") -- Hidden mode hides the card, never access
		else
			open = not open
		end
		render()
	end)
	toggle.Position = UDim2.new(0, 10, 0.3, -32)
	toggle.Visible = false
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	Net.get("GuideSnapshot").OnClientEvent:Connect(function(next: any)
		if type(next) ~= "table" then
			return
		end
		local before = snapshot and snapshot.primary and snapshot.primary.key
		if not bound then
			-- only once the server says the guide is on (flag off = no button, no key)
			bound = true
			TouchActions.bind("Guide", Text.get("Ui.GuideController.Toggle"), 60, function(_, state)
				if state == Enum.UserInputState.Begin and snapshot then
					if snapshot.mode == "Hidden" then
						openWindow("Browse") -- the card state stays as it was
					else
						open = not open
					end
					render()
				end
				return Enum.ContextActionResult.Pass
			end, Enum.KeyCode.O) -- [DEFAULT] O (objective): N is the menu key
		end
		snapshot = next
		if way and (not next.primary or next.primary.key ~= before) then
			clearWay() -- a new primary never inherits an old beam
		end
		toggle.Visible = next.place ~= "Map"
		render()
		renderWindow()
	end)
	Net.get("GuideCatalog").OnClientEvent:Connect(function(catalog: any)
		if type(catalog) == "table" and catalog.kind == catalogKind and type(catalog.rows) == "table" then
			renderCatalog(catalog.rows)
		end
	end)
	LocalPlayer:GetAttributeChangedSignal("TutorialStep"):Connect(function()
		if panel then
			render()
		end
	end)
	Foreground.onChanged(function()
		if panel and snapshot then
			render()
		end
	end)
	request("View")
end

-- 0.48 WP08: is the guide live here (the server sent a snapshot)?
function GuideController:Available(): boolean
	return snapshot ~= nil
end

-- 0.48 WP08: the menu's Adventure group opens "Browse all" (never a station).
function GuideController:OpenBrowse()
	if snapshot then
		openWindow("Browse")
	end
end

return GuideController
