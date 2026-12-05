--!strict
-- 0.48 founder amendment (Entry048 flag; docs/audits/0.48/ENTRY.md): the
-- main menu and the new character flow, display + intent only.
--   Main Menu -> Character Selection -> Lineage Awakening Chamber ->
--   School Selection -> protected prologue -> Wizard's Tavern.
-- Shown in the Tavern on the session's first arrival (not after a teleport
-- from our own places: server attribute "EntryArrival"), always in Studio,
-- and always while the character's creation is unfinished (server
-- attribute "Creation", IdentityService). It waits for the loading screen
-- (src/first/LoadingScreen closes by itself once "EntryMenu" is set).
-- While it is up: every other screen is hidden (restored on close), the
-- character controls are off and the camera slowly circles the Tavern (the
-- placeholder showcase; cinematics are 0.5). The Tavern is a hub: nothing
-- there can hurt a player standing at the spawn.
-- Left column: Play (continue, or the next creation step), Characters
-- (CharacterSelectController), Settings (the book's Settings page,
-- Nav.open, with a Back button). The creation steps are
-- AwakeningController and SchoolSelectController; each builds into the
-- content area and calls ctx.continue() when its step is done.
-- Also: the Tavern lineage service station opens Character > Lineage.
-- Flag off: nothing (the old entry: loading screen, then the game).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local EntryRules = require(Shared.Util.EntryRules)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local Nav = require(Util.Nav)
local Modal = require(Util.Modal)
local Stations = require(Util.Stations)

local MainMenuController = {}

local LocalPlayer = Players.LocalPlayer

local CharacterSelectController: any
local AwakeningController: any
local SchoolSelectController: any

export type Context = {
	snapshot: () -> any,
	onSnapshot: (callback: (any) -> ()) -> () -> (),
	request: () -> (),
	continue: () -> (),
	back: () -> (),
	touch: boolean,
}

local snapshot: any = nil
local listeners: { [number]: (any) -> () } = {}
local nextListener = 0

-- Screens that stay visible over the menu (toasts and captions).
local KEEP: { [string]: boolean } = {
	EntryMenu = true,
	EntryBack = true,
	LoadingScreen = true,
	Notifications = true,
	Captions = true,
}

function MainMenuController:Init(registry)
	CharacterSelectController = registry.CharacterSelectController
	AwakeningController = registry.AwakeningController
	SchoolSelectController = registry.SchoolSelectController
end

-- The last EntrySnapshot (nil before the first).
function MainMenuController:Snapshot(): any
	return snapshot
end

local function on(): boolean
	return FeatureFlags.isEnabled("Entry048") and FeatureFlags.isEnabled("Identities")
end

function MainMenuController:Start()
	if not on() then
		return
	end
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

	local gui = Ui.screen("EntryMenu", 60)
	gui.Enabled = false
	gui.Parent = playerGui
	local backGui = Ui.screen("EntryBack", 61)
	backGui.Enabled = false
	backGui.Parent = playerGui

	-- the Tavern lineage service (after the prologue): Character > Lineage
	local stations = Stations.new(gui)
	stations:action(
		"LineageService",
		Text.get("Ui.Entry.Station.Action"),
		Text.get("Ui.Entry.Station.Object"),
		function()
			Nav.open("Character", "Lineage")
		end
	)
	stations:start()

	Net.get("EntrySnapshot").OnClientEvent:Connect(function(s: any)
		if typeof(s) ~= "table" then
			return
		end
		snapshot = s
		for _, callback in table.clone(listeners) do
			task.spawn(callback, s)
		end
	end)

	-----------------------------------------------------------------------
	-- layout: the left column and the content area

	local columnWidth = if touch then 230 else 280
	local column = Ui.panel(gui, UDim2.new(0, columnWidth, 1, 0), UDim2.new(), nil)
	column.Name = "Column"
	column.BackgroundTransparency = 0.05
	local title = Ui.label(
		column,
		Text.get("Ui.Entry.Menu.Title"),
		UDim2.new(1, -32, 0, 40),
		UDim2.fromOffset(16, 28),
		24,
		Ui.Colors.Gold
	)
	title.Font = Enum.Font.GothamBold
	Ui.label(
		column,
		Text.get("Ui.Entry.Menu.Tagline"),
		UDim2.new(1, -32, 0, 22),
		UDim2.fromOffset(16, 70),
		13,
		Ui.Colors.Muted
	)
	local buttons = Instance.new("Frame")
	buttons.Name = "Buttons"
	buttons.BackgroundTransparency = 1
	buttons.Size = UDim2.new(1, -32, 0, 200)
	buttons.Position = UDim2.fromOffset(16, 130)
	buttons.Parent = column
	local buttonLayout = Instance.new("UIListLayout")
	buttonLayout.Padding = UDim.new(0, 10)
	buttonLayout.SortOrder = Enum.SortOrder.LayoutOrder
	buttonLayout.Parent = buttons
	local footer = Ui.label(
		column,
		Text.get("Ui.Entry.Menu.Footer"),
		UDim2.new(1, -32, 0, 60),
		UDim2.new(0, 16, 1, -76),
		11,
		Ui.Colors.Muted
	)
	footer.TextYAlignment = Enum.TextYAlignment.Bottom

	local area = Instance.new("Frame")
	area.Name = "Content"
	area.BackgroundTransparency = 1
	area.Position = UDim2.fromOffset(columnWidth + 16, 16)
	area.Size = UDim2.new(1, -(columnWidth + 32), 1, -32)
	area.Parent = gui

	-----------------------------------------------------------------------
	-- hiding the game while the menu is up

	local hidden: { [ScreenGui]: boolean } = {}
	local hiding = false
	local settingsOpen = false
	local function sweep()
		for _, child in playerGui:GetChildren() do
			if
				child:IsA("ScreenGui")
				and child.Enabled
				and not KEEP[child.Name]
				and not (settingsOpen and child.Name == "Menu")
			then
				hidden[child] = true
				child.Enabled = false
			end
		end
	end
	local function restoreScreens()
		for screen in hidden do
			if screen.Parent then
				screen.Enabled = true
			end
		end
		table.clear(hidden)
	end

	local controls: any = nil
	local function setControls(enabled: boolean)
		if not controls then
			local module = LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 10)
			if module then
				local ok, result = pcall(function()
					return (require(module :: ModuleScript) :: any):GetControls()
				end)
				controls = if ok then result else nil
			end
		end
		if controls then
			if enabled then
				controls:Enable()
			else
				controls:Disable()
			end
		end
	end

	local cameraConnection: RBXScriptConnection? = nil
	local function startShowcase()
		local camera = Workspace.CurrentCamera
		if not camera or cameraConnection then
			return
		end
		camera.CameraType = Enum.CameraType.Scriptable
		local t = 0
		cameraConnection = RunService.RenderStepped:Connect(function(dt: number)
			t += dt
			local a = t * 0.05
			local focus = Vector3.new(0, 5, 0)
			camera.CFrame = CFrame.lookAt(focus + Vector3.new(math.cos(a) * 34, 9, math.sin(a) * 24), focus)
		end)
	end
	local function stopShowcase()
		if cameraConnection then
			cameraConnection:Disconnect()
			cameraConnection = nil
		end
		local camera = Workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Custom
			local character = LocalPlayer.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				camera.CameraSubject = humanoid
			end
		end
	end

	-----------------------------------------------------------------------
	-- views

	local function clearArea()
		for _, child in area:GetChildren() do
			child:Destroy()
		end
	end

	local showHome: () -> ()
	local showView: (name: string) -> ()
	local close: () -> ()

	local function continueFlow()
		local stage = LocalPlayer:GetAttribute("Creation")
		if stage == "Done" then
			close()
		elseif stage == "School" then
			showView("School")
		else
			showView("Awaken")
		end
	end

	local ctx: Context = {
		snapshot = function()
			return snapshot
		end,
		onSnapshot = function(callback: (any) -> ()): () -> ()
			nextListener += 1
			local id = nextListener
			listeners[id] = callback
			return function()
				listeners[id] = nil
			end
		end,
		request = function()
			Net.get("RequestEntry"):FireServer("View")
		end,
		continue = function()
			continueFlow()
		end,
		back = function()
			showHome()
		end,
		touch = touch,
	}

	showView = function(name: string)
		clearArea()
		local controller = if name == "Characters"
			then CharacterSelectController
			elseif name == "School" then SchoolSelectController
			else AwakeningController
		if controller then
			controller:Build(area, ctx)
		end
	end

	-- home: the showcase (the camera) and a summary card of the character
	showHome = function()
		clearArea()
		local card =
			Ui.panel(area, UDim2.fromOffset(if touch then 300 else 360, 96), UDim2.fromScale(1, 1), Vector2.new(1, 1))
		card.Name = "Summary"
		local headline = Ui.label(card, "", UDim2.new(1, -24, 0, 24), UDim2.fromOffset(12, 10), 16, Ui.Colors.Gold)
		headline.Font = Enum.Font.GothamBold
		local detail = Ui.label(card, "", UDim2.new(1, -24, 0, 52), UDim2.fromOffset(12, 36), 13, Ui.Colors.Text)
		detail.TextYAlignment = Enum.TextYAlignment.Top
		local function fill()
			local stage = LocalPlayer:GetAttribute("Creation")
			if stage == "Done" then
				headline.Text = Text.format("Ui.Entry.Menu.Welcome", { name = LocalPlayer.DisplayName })
				local s = snapshot
				detail.Text = if s
					then Text.format("Ui.Entry.Menu.Ready", { level = s.level or 1, gold = s.gold or 0 })
					else Text.get("Ui.Entry.Menu.Loading")
			else
				headline.Text = Text.get("Ui.Entry.Menu.NewWizard")
				detail.Text =
					Text.get(if stage == "School" then "Ui.Entry.Menu.NextSchool" else "Ui.Entry.Menu.NextAwaken")
			end
		end
		fill()
		local disconnect = ctx.onSnapshot(fill)
		card.Destroying:Connect(disconnect)
	end

	-----------------------------------------------------------------------
	-- settings (the book's Settings page; works before entering the game)

	local function closeSettings()
		if not settingsOpen then
			return
		end
		settingsOpen = false
		backGui.Enabled = false
		Nav.close()
		local book = playerGui:FindFirstChild("Menu")
		if book and book:IsA("ScreenGui") and hiding then
			hidden[book] = true
			book.Enabled = false
		end
		gui.Enabled = true
	end
	local function openSettings()
		settingsOpen = true
		gui.Enabled = false
		backGui.Enabled = true
		local book = playerGui:FindFirstChild("Menu")
		if book and book:IsA("ScreenGui") then
			book.Enabled = true
		end
		Nav.open("Settings")
	end
	local back = Ui.button(
		backGui,
		Text.get("Ui.Entry.Menu.BackToMenu"),
		UDim2.fromOffset(170, 40),
		closeSettings,
		Ui.Colors.PanelLight
	)
	back.Position = UDim2.fromOffset(16, 16)
	Modal.onChanged(function()
		if settingsOpen and Modal.current() ~= "Menu" then
			closeSettings()
		end
	end)

	-----------------------------------------------------------------------
	-- the column buttons

	local function menuButton(order: number, key: string, onClick: () -> (), color: Color3?)
		local b = Ui.button(buttons, Text.get(key), UDim2.new(1, 0, 0, if order == 1 then 52 else 42), onClick, color)
		b.LayoutOrder = order
		b.TextSize = if order == 1 then 20 else 16
		b.Name = key
		return b
	end
	local playButton = menuButton(1, "Ui.Entry.Menu.Play", continueFlow, Color3.fromRGB(70, 120, 80))
	menuButton(2, "Ui.Entry.Menu.Characters", function()
		showView("Characters")
	end)
	menuButton(3, "Ui.Entry.Menu.Settings", openSettings)
	local function refreshPlay()
		local stage = LocalPlayer:GetAttribute("Creation")
		playButton.Text = Text.get(if stage == "Done" then "Ui.Entry.Menu.Play" else "Ui.Entry.Menu.Create")
	end
	LocalPlayer:GetAttributeChangedSignal("Creation"):Connect(refreshPlay)

	-----------------------------------------------------------------------
	-- open / close

	local sweepConnection: RBXScriptConnection? = nil
	local characterConnection: RBXScriptConnection? = nil
	local function open()
		hiding = true
		sweep()
		local acc = 0
		sweepConnection = RunService.Heartbeat:Connect(function(dt: number)
			acc += dt
			if acc >= 0.25 then
				acc = 0
				sweep()
			end
		end)
		characterConnection = LocalPlayer.CharacterAdded:Connect(function()
			task.defer(setControls, false)
		end)
		task.spawn(setControls, false)
		startShowcase()
		refreshPlay()
		showHome()
		gui.Enabled = true
		ctx.request()
	end

	close = function()
		closeSettings()
		hiding = false
		gui.Enabled = false
		clearArea()
		if sweepConnection then
			sweepConnection:Disconnect()
			sweepConnection = nil
		end
		if characterConnection then
			characterConnection:Disconnect()
			characterConnection = nil
		end
		restoreScreens()
		stopShowcase()
		task.spawn(setControls, true)
		LocalPlayer:SetAttribute("EntryMenu", nil)
	end

	task.spawn(function()
		-- the server's creation stage arrives once the profile is loaded
		local deadline = os.clock() + 60
		while LocalPlayer:GetAttribute("Creation") == nil and os.clock() < deadline do
			task.wait(0.2)
		end
		local stage = LocalPlayer:GetAttribute("Creation")
		if typeof(stage) ~= "string" then
			return
		end
		local teleported = LocalPlayer:GetAttribute("EntryArrival") == "Teleport"
		if not EntryRules.showMenu(RunService:IsStudio(), teleported, stage :: any) then
			return
		end
		-- the loading screen closes by itself now, then the menu shows
		LocalPlayer:SetAttribute("EntryMenu", true)
		local started = os.clock()
		while playerGui:FindFirstChild("LoadingScreen") and os.clock() - started < 70 do
			task.wait(0.1)
		end
		open()
	end)
end

return MainMenuController
