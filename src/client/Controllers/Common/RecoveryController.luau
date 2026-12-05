--!strict
-- 0.48 WP07 Recovery and pacing, client side (Recovery048; inert while off).
-- Display + intent only: every fact comes from RecoveryService.
--   * Status window (key L / touch "Status"): your own timers, read only
--     (jobs, research, study, garden, claim and reentry cooldowns), counting
--     down locally from the server's numbers; in a map, this server's resting
--     bosses; a pointer to the Adventure Guide while you wait; the last recap.
--   * Session line (map, in a run): what leaving now means for a Ghost, a Red
--     wizard or a Watch patrol, and how Red resolves (PX05-59 / PX05-25).
--   * Honest loading (PX05-58): "Loading your wizard..." until the profile
--     really loaded (DataLoaded), with the real reason when it takes long.
--   * Readiness (PX05-12, 21..30): a block in the map board's deploy preview
--     filled with the server's verdict and the real rules (MapBoardWindow
--     previewHooks); "Checking..." until the answer arrives.
-- 0.48 WP08 (Ui048): the Status window is a modal sheet (Util/Modal) and is
-- reached from the menu (Progression > Status) and the L key, so touch gets
-- no extra HUD button; the session line sits under the run HUD's column
-- (Util/HudLayout, UiRules.runLayout) and never overlaps it.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Recovery048)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local RecoveryRules = require(Shared.Util.RecoveryRules)
local Text = require(Shared.Util.Text)
local Util = script.Parent.Parent.Parent.Util
local MapBoardWindow = require(Util.MapBoardWindow)
local TouchActions = require(Util.TouchActions)
local Modal = require(Util.Modal)
local HudLayout = require(Util.HudLayout)
local Ui = require(Util.Ui)

local RecoveryController = {}

local player = Players.LocalPlayer
local RequestRecovery = Net.get("RequestRecovery")

local gui: ScreenGui
local window: Frame? = nil
local windowList: ScrollingFrame? = nil
local timerRows: { { label: TextLabel, key: string, args: { [string]: any }, endsAt: number } } = {}
local readinessBlocks: { [string]: Frame } = {}

local function tone(kind: string): Color3
	return if kind == "Risk" then Ui.Colors.Bad elseif kind == "Warn" then Ui.Colors.Gold else Ui.Colors.Muted
end

local function wrapped(parent: Instance, text: string, color: Color3?, size: number?, order: number?): TextLabel
	local label = Ui.label(parent, text, UDim2.new(1, -8, 0, 0), nil, size or 13, color)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextWrapped = true
	label.LayoutOrder = order or 0
	return label
end

---------------------------------------------------------------------------
-- Status window
---------------------------------------------------------------------------

local function timerText(row: any): string
	local left = row.endsAt - os.clock()
	local label = Text.format(row.key, row.args)
	if left <= 0 then
		return Text.format("Ui.RecoveryController.Ready", { label = label })
	end
	return Text.format("Ui.RecoveryController.Left", { label = label, time = Ui.formatDuration(left) })
end

local function renderStatus(status: any)
	local list = windowList
	if not list then
		return
	end
	Ui.clearRows(list)
	timerRows = {}
	local order = 0
	local function add(text: string, color: Color3?, size: number?): TextLabel
		order += 1
		return wrapped(list, text, color, size, order)
	end
	local session = status.session
	if typeof(session) == "table" and typeof(session.key) == "string" then
		add(Text.get(session.key), Ui.Colors.Text, 14)
		if typeof(session.resolve) == "string" then
			add(Text.get(session.resolve), Ui.Colors.Muted)
		end
		if typeof(session.wanted) == "number" then
			add(Text.format("Recovery.Session.Wanted", { level = session.wanted }), Ui.Colors.Bad)
		end
	end
	if status.pending then
		add(Text.get("Ui.RecoveryController.Pending"), Ui.Colors.Info)
	end
	add(Text.get("Ui.RecoveryController.Waits"), Ui.Colors.Text, 14).Font = Enum.Font.GothamBold
	local waits = if typeof(status.waits) == "table" then status.waits else {}
	if #waits == 0 then
		add(Text.get("Ui.RecoveryController.NoWaits"), Ui.Colors.Muted)
	end
	for _, wait in waits do
		local row = {
			key = tostring(wait.key),
			args = if typeof(wait.args) == "table" then wait.args else {},
			endsAt = os.clock() + (tonumber(wait.left) or 0),
		}
		local label = add("", Ui.Colors.Text)
		table.insert(timerRows, { label = label, key = row.key, args = row.args, endsAt = row.endsAt })
		label.Text = timerText(row)
	end
	if typeof(status.bosses) == "table" then
		add(Text.get("Ui.RecoveryController.Bosses"), Ui.Colors.Text, 14).Font = Enum.Font.GothamBold
		if #status.bosses == 0 then
			add(Text.get("Ui.RecoveryController.NoBoss"), Ui.Colors.Muted)
		end
		for _, boss in status.bosses do
			if boss.state == "Active" then
				add(Text.format("Ui.RecoveryController.BossActive", { name = boss.name }), Ui.Colors.Bad)
			else
				local key = "Ui.RecoveryController.BossResting"
				local label = add("", Ui.Colors.Muted)
				local args = { name = boss.name }
				local endsAt = os.clock() + (tonumber(boss.left) or 0)
				table.insert(timerRows, { label = label, key = key, args = args, endsAt = endsAt, boss = true } :: any)
				label.Text = Text.format(key, { name = boss.name, time = Ui.formatDuration(endsAt - os.clock()) })
			end
		end
	end
	add(Text.get("Ui.RecoveryController.WaitAlt"), Ui.Colors.Info)
end

local function toggleWindow()
	if window then
		window.Visible = not window.Visible
		if window.Visible then
			Modal.opened("RecoveryStatus")
			RequestRecovery:FireServer("Status")
		else
			Modal.closed("RecoveryStatus")
		end
	end
end

local function buildWindow()
	local frame = Ui.panel(gui, UDim2.fromOffset(380, 360), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	frame.Name = "RecoveryStatus"
	frame.Visible = false
	local title =
		Ui.label(frame, Text.get("Ui.RecoveryController.Title"), UDim2.new(1, -60, 0, 30), UDim2.fromOffset(12, 8), 20)
	title.Font = Enum.Font.GothamBlack
	local close = Ui.button(frame, "X", UDim2.fromOffset(32, 32), function()
		frame.Visible = false
		Modal.closed("RecoveryStatus")
	end)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -8, 0, 8)
	windowList = Ui.list(frame, UDim2.new(1, -24, 1, -96), UDim2.fromOffset(12, 44))
	local recap = Ui.button(frame, Text.get("Ui.RecoveryController.LastRecap"), UDim2.fromOffset(150, 30), function()
		RequestRecovery:FireServer("View")
		frame.Visible = false
		Modal.closed("RecoveryStatus")
	end)
	recap.Position = UDim2.new(0, 12, 1, -42)
	Ui.fit(frame, Vector2.new(380, 360))
	window = frame
	Modal.register("RecoveryStatus", "sheet", function()
		frame.Visible = false
	end)
	local function onAction(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			toggleWindow()
		end
		return Enum.ContextActionResult.Pass
	end
	if FeatureFlags.isEnabled("Ui048") then
		-- the L key only (no touch button): touch opens it from the menu
		ContextActionService:BindAction("RecoveryStatus", onAction, false, Enum.KeyCode.L)
	else
		TouchActions.bind("RecoveryStatus", Text.get("Ui.RecoveryController.Toggle"), 62, onAction, Enum.KeyCode.L)
	end
end

---------------------------------------------------------------------------
-- Session line (map)
---------------------------------------------------------------------------

local function buildSessionLine()
	local label = Ui.label(gui, "", UDim2.fromOffset(300, 0), UDim2.new(0, 12, 0.36, 0), 12, Ui.Colors.Muted)
	label.Name = "SessionLine"
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextWrapped = true
	label.BackgroundTransparency = 0.5
	label.BackgroundColor3 = Ui.Colors.Panel
	local function update()
		local session = RecoveryRules.session(
			player:GetAttribute("InRun") == true,
			player:GetAttribute("RunState") :: string?,
			player:GetAttribute("Wanted") :: number?
		)
		label.Visible = session ~= nil
		if session then
			local text = Text.get(session.key)
			if session.resolve then
				text ..= " " .. Text.get(session.resolve)
			end
			label.Text = text
			label.TextColor3 = if session.key == "Recovery.Session.Red" then Ui.Colors.Bad else Ui.Colors.Muted
		end
	end
	for _, name in { "InRun", "RunState", "Wanted" } do
		player:GetAttributeChangedSignal(name):Connect(update)
	end
	update()
	if FeatureFlags.isEnabled("Ui048") then
		local function place()
			local spot = HudLayout.layout().session
			label.Position = UDim2.fromOffset(spot.x, spot.y)
			label.Size = UDim2.fromOffset(spot.width, 0)
		end
		HudLayout.onChanged(place)
		place()
	end
end

---------------------------------------------------------------------------
-- Honest loading (PX05-58)
---------------------------------------------------------------------------

local function buildLoading()
	if player:GetAttribute("DataLoaded") == true then
		return
	end
	local label = Ui.label(
		gui,
		Text.get("Ui.RecoveryController.Loading"),
		UDim2.fromOffset(420, 0),
		UDim2.new(0.5, 0, 0, 72),
		14,
		Ui.Colors.Text
	)
	label.Name = "Loading048"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Center
	local done = false
	local connection
	connection = player:GetAttributeChangedSignal("DataLoaded"):Connect(function()
		if player:GetAttribute("DataLoaded") == true then
			done = true
			label:Destroy()
			connection:Disconnect()
		end
	end)
	task.delay(Config.LoadingSlowSeconds, function()
		if not done and label.Parent then
			label.Text = Text.get("Ui.RecoveryController.LoadingSlow")
		end
	end)
end

---------------------------------------------------------------------------
-- Readiness block in the deploy preview
---------------------------------------------------------------------------

local function fillReadiness(model: any)
	local block = readinessBlocks[model.mapId]
	if not block or not block.Parent then
		return
	end
	for _, child in block:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	local order = 0
	local function add(text: string, color: Color3?)
		order += 1
		wrapped(block, text, color, 12, order)
	end
	if model.admitted then
		add(Text.format("Ui.Readiness048.Admitted", { name = model.name }), Ui.Colors.Good)
	else
		local text = Text.format("Ui.Readiness048.Refused", { text = tostring(model.text) })
		if typeof(model.nextKey) == "string" then
			text ..= " " .. Text.get(model.nextKey)
		end
		add(text, Ui.Colors.Bad)
	end
	for _, row in model.rows or {} do
		add(`· {Text.format(row.key, row.args or {})}`, tone(row.tone))
	end
end

local function readinessHook(mapId: string, list: ScrollingFrame, layoutOrder: number)
	local block = Instance.new("Frame")
	block.Name = "Readiness048"
	block.BackgroundTransparency = 1
	block.Size = UDim2.new(1, -8, 0, 0)
	block.AutomaticSize = Enum.AutomaticSize.Y
	block.LayoutOrder = layoutOrder
	block.Parent = list
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2)
	layout.Parent = block
	wrapped(block, Text.get("Ui.Readiness048.Checking"), Ui.Colors.Muted, 12, 1)
	readinessBlocks[mapId] = block
	RequestRecovery:FireServer("Readiness", mapId)
end

-- 0.48 WP08: the menu's Progression > Status entry (only while Recovery048 built it).
function RecoveryController:Available(): boolean
	return window ~= nil
end

function RecoveryController:Toggle()
	toggleWindow()
end

function RecoveryController:Start()
	if not FeatureFlags.isEnabled("Recovery048") then
		return
	end
	gui = Ui.screen("Recovery048", 14)
	gui.Parent = player:WaitForChild("PlayerGui")
	buildLoading()
	buildWindow()
	local kind = PlaceInfo.kind()
	if kind == "Map" then
		buildSessionLine()
	else
		table.insert(MapBoardWindow.previewHooks, readinessHook)
	end
	Net.get("RecoveryState").OnClientEvent:Connect(function(message: any)
		if typeof(message) ~= "table" then
			return
		end
		if message.kind == "Status" and typeof(message.status) == "table" then
			renderStatus(message.status)
		elseif message.kind == "Readiness" and typeof(message.readiness) == "table" then
			fillReadiness(message.readiness)
		end
	end)
	-- local countdown of the read-only timers (no server traffic)
	task.spawn(function()
		while true do
			task.wait(1)
			if window and window.Visible then
				for _, row: any in timerRows do
					if row.boss then
						row.label.Text = Text.format(
							row.key,
							{ name = row.args.name, time = Ui.formatDuration(row.endsAt - os.clock()) }
						)
					else
						row.label.Text = timerText(row)
					end
				end
			end
		end
	end)
end

return RecoveryController
