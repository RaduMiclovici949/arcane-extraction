--!strict
-- Staged tutorial panel (0.46 WP16; RB.3, MON.10, IP.6). Display + intent
-- only: shows the server's TutorialSnapshot (step title, one-line
-- instruction for PC or touch, progress n/N), highlights the station /
-- target / touch button the step is about, and sends RequestTutorial:
--   "Step" Move    after the character really walked (client-seen step)
--   "Step" <id>    "Got it", only offered after the server's ackIn
--   "Decide" Legal|Red  the explicit Ghost-or-Red choice
--   "Skip"         two taps (Skip -> Skip all?)
-- Sits bottom-center above the hotbar; on touch screens it moves left of
-- the top-right touch bar if they would overlap (Cast / Swap stay clear).
-- Text scale follows Settings (Ui.screen). Placeholder look (final art 0.5).
-- 0.48 WP01 (Prologue048; nil fields while off): hidden while the protected
-- opening runs (snapshot.prologue; PrologueController shows that HUD), and
-- renders the optional extra steps (Config/Prologue048.Extras: Ward, Path)
-- with "Optional" instead of n/N.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local Tutorial = require(Shared.Config.Tutorial)
local Prologue = require(Shared.Config.Prologue048)
local Lineages = require(Shared.Config.Lineages)
local Modal = require(script.Parent.Parent.Parent.Util.Modal)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local TouchActions = require(script.Parent.Parent.Parent.Util.TouchActions)
local Foreground = require(script.Parent.Parent.Parent.Util.Foreground)
local InputKind = require(script.Parent.Parent.Parent.Util.InputKind)
local FeatureFlags = require(Shared.Util.FeatureFlags)

local LocalPlayer = Players.LocalPlayer

local TutorialController = {}

local RequestTutorial = Net.get("RequestTutorial")

local WIDTH, HEIGHT = 300, 104
local BOTTOM = 150 -- above the hotbar, health / mana bars

local function touchText(): boolean
	if FeatureFlags.isEnabled("Access048") then
		return InputKind.current() == "Touch" -- 0.48 Access: the input in use (PX06-62)
	end
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function root(): BasePart?
	local character = LocalPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- The nearest tagged part (optionally filtered) within `range` studs.
local function nearest(tag: string, range: number, accept: ((BasePart) -> boolean)?): BasePart?
	local here = root()
	if not here then
		return nil
	end
	local best: BasePart? = nil
	local bestDistance = range
	for _, part in CollectionService:GetTagged(tag) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) and (not accept or accept(part)) then
			local distance = (part.Position - here.Position).Magnitude
			if distance < bestDistance then
				best, bestDistance = part, distance
			end
		end
	end
	return best
end

local function targetFor(step: { station: string?, target: string? }): Instance?
	if step.station then
		for _, part in CollectionService:GetTagged(MapTags.Station) do
			if part:GetAttribute("Station") == step.station and part:IsDescendantOf(workspace) then
				return part
			end
		end
	elseif step.target == "TrainingDummy" then
		return workspace:FindFirstChild("Training Dummy", true)
	elseif step.target == "PublicContainer" then
		return nearest(MapTags.Container, 250, function(part)
			return part:GetAttribute("AuthoredLootAccess") == "public"
		end)
	elseif step.target == "Channel" then
		return nearest(MapTags.Channel, 2000)
	elseif step.target == "WardLane" then
		return workspace:FindFirstChild("WardLane", true)
	end
	return nil
end

-- 0.48 WP01: the Path extra names the persisted family and the suggestion
local function pathText(key: string): string
	local lineageId = LocalPlayer:GetAttribute("Lineage")
	local lineage = if typeof(lineageId) == "string" then Lineages.ById[lineageId] else nil
	local path = LocalPlayer:GetAttribute("PathRecommended")
	return Text.format(key, {
		lineage = if lineage then lineage.displayName else "?",
		family = if lineage then lineage.family else "?",
		path = if typeof(path) == "string" then path else "?",
	})
end

function TutorialController:Start()
	local gui = Ui.screen("Tutorial", 7)
	local panel = Ui.panel(gui, UDim2.fromOffset(WIDTH, HEIGHT), UDim2.new(0.5, 0, 1, -BOTTOM), Vector2.new(0.5, 1))
	panel.Name = "TutorialPanel"
	panel.Visible = false
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 215, 90)
	stroke.Thickness = 2
	stroke.Parent = panel
	local title = Ui.label(panel, "", UDim2.new(1, -96, 0, 20), UDim2.fromOffset(10, 6), 15)
	title.Font = Enum.Font.GothamBold
	title.TextXAlignment = Enum.TextXAlignment.Left
	local progress = Ui.label(panel, "", UDim2.fromOffset(80, 20), UDim2.new(1, -88, 0, 6), 12, Ui.Colors.Muted)
	progress.TextXAlignment = Enum.TextXAlignment.Right
	local body = Ui.label(panel, "", UDim2.new(1, -20, 0, 42), UDim2.fromOffset(10, 28), 13)
	body.TextWrapped = true
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top

	local snapshot: any = nil
	local wasActive = false
	local function send(action: string, arg: string?)
		RequestTutorial:FireServer(action, arg)
	end
	local ackReadyAt = 0
	local nextButton = Ui.button(panel, Text.get("Tutorial.Next"), UDim2.fromOffset(110, 26), function()
		if snapshot and snapshot.step and os.clock() >= ackReadyAt then
			send("Step", snapshot.step)
		end
	end)
	nextButton.Name = "Next"
	nextButton.Position = UDim2.new(0, 10, 1, -32)
	local legal = Ui.button(panel, Text.get("Tutorial.Crime.Legal"), UDim2.fromOffset(96, 26), function()
		send("Decide", "Legal")
	end, Color3.fromRGB(60, 110, 160))
	legal.Name = "Legal"
	legal.Position = UDim2.new(0, 10, 1, -32)
	local red = Ui.button(panel, Text.get("Tutorial.Crime.Red"), UDim2.fromOffset(118, 26), function()
		send("Decide", "Red")
	end, Color3.fromRGB(150, 50, 50))
	red.Name = "Red"
	red.Position = UDim2.new(0, 112, 1, -32)
	local confirming = 0
	local skip: TextButton
	skip = Ui.button(panel, Text.get("Tutorial.Skip"), UDim2.fromOffset(58, 26), function()
		if confirming > os.clock() then
			confirming = 0
			send("Skip")
			return
		end
		confirming = os.clock() + 3
		skip.Text = Text.get("Tutorial.SkipConfirm")
		task.delay(3, function()
			if confirming <= os.clock() then
				skip.Text = Text.get("Tutorial.Skip")
			end
		end)
	end, Color3.fromRGB(80, 80, 90))
	skip.Name = "Skip"
	skip.Position = UDim2.new(1, -64, 1, -32)
	Modal.yieldSelection(panel)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	-- keep clear of the touch bar (top right) on small touch screens
	local function place()
		panel.Position = UDim2.new(0.5, 0, 1, -BOTTOM)
		local barPos, barSize = TouchActions.area()
		local camera = workspace.CurrentCamera
		if not (barPos and barSize and camera) then
			return
		end
		local view = camera.ViewportSize
		local top = view.Y - BOTTOM - HEIGHT
		local right = view.X / 2 + WIDTH / 2
		if top < barPos.Y + barSize.Y + 8 and right > barPos.X - 8 then
			local x = math.max(8, barPos.X - 8 - WIDTH)
			panel.Position = UDim2.new(0, x + WIDTH / 2, 1, -BOTTOM)
		end
	end

	-- highlights: one world Highlight + one touch button stroke at a time
	local highlight: Highlight? = nil
	local touchLit: string? = nil
	local function clearHighlights()
		if highlight then
			highlight:Destroy()
			highlight = nil
		end
		if touchLit then
			TouchActions.highlight(touchLit, false)
			touchLit = nil
		end
	end
	local function lightUp(step: any?)
		local target = if step then targetFor(step) else nil
		if not highlight or highlight.Parent ~= target then
			if highlight then
				highlight:Destroy()
				highlight = nil
			end
			if target then
				local h = Instance.new("Highlight")
				h.Name = "TutorialHighlight"
				h.FillColor = Color3.fromRGB(255, 215, 90)
				h.FillTransparency = 0.75
				h.OutlineColor = Color3.fromRGB(255, 215, 90)
				h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				h.Parent = target
				highlight = h
			end
		end
		local wanted = if step then step.touch else nil
		if wanted ~= touchLit then
			if touchLit then
				TouchActions.highlight(touchLit, false)
			end
			touchLit = wanted
			if wanted then
				TouchActions.highlight(wanted, true)
			end
		end
	end

	-- 0.48 WP08 (Ui048): the panel is the "Tutorial" foreground layer (one
	-- teaching / hint card at a time, Util/Foreground); flag off: unchanged
	local wanted = false
	local function show(visible: boolean)
		wanted = visible
		Foreground.want("Tutorial", visible)
		panel.Visible = visible and Foreground.allowed("Tutorial")
	end
	Foreground.onChanged(function()
		panel.Visible = wanted and Foreground.allowed("Tutorial")
	end)

	local function render()
		local step: any = if snapshot
				and snapshot.active
				and snapshot.step
			then Tutorial.ById[snapshot.step] or Prologue.ExtraById[snapshot.step]
			else nil
		if snapshot and snapshot.prologue then
			step = nil -- the opening has its own HUD (PrologueController)
		end
		if not step then
			clearHighlights()
			if snapshot and wasActive and not snapshot.active and not snapshot.skipped then
				title.Text = Text.get("Tutorial.Done")
				body.Text = ""
				progress.Text = ""
				nextButton.Visible, legal.Visible, red.Visible, skip.Visible = false, false, false, false
				show(true)
				task.delay(6, function()
					if not (snapshot and snapshot.active) then
						show(false)
					end
				end)
			else
				show(false)
			end
			wasActive = snapshot ~= nil and snapshot.active == true
			return
		end
		wasActive = true
		place()
		title.Text = Text.get(`Tutorial.{step.id}.Title`)
		local bodyKey = `Tutorial.{step.id}.{if touchText() then "Touch" else "Pc"}`
		body.Text = if step.id == "Path" and snapshot.optional then pathText(bodyKey) else Text.get(bodyKey)
		progress.Text = if snapshot.optional
			then Text.get("Tutorial.Optional")
			else Text.format("Tutorial.Progress", { n = snapshot.index, total = snapshot.total })
		local deciding = step.signal == "decision"
		legal.Visible, red.Visible = deciding, deciding
		nextButton.Visible = not deciding and snapshot.ackIn ~= nil
		skip.Visible = true
		show(true)
		lightUp(step)
	end

	Net.get("TutorialSnapshot").OnClientEvent:Connect(function(data: any)
		if typeof(data) ~= "table" then
			return
		end
		snapshot = data
		ackReadyAt = os.clock() + (if typeof(data.ackIn) == "number" then data.ackIn else 0)
		render()
	end)

	-- "Got it" countdown, the Move check and moving targets (nearest container)
	local walked = 0
	local last: Vector3? = nil
	local moveSent = false
	local tick = 0
	game:GetService("RunService").Heartbeat:Connect(function(dt)
		local step = snapshot and snapshot.active and snapshot.step
		if not step then
			return
		end
		if step == "Move" and not moveSent then
			local here = root()
			if here then
				if last then
					local delta = here.Position - last
					walked += Vector3.new(delta.X, 0, delta.Z).Magnitude
				end
				last = here.Position
				if walked >= 12 then
					moveSent = true
					send("Step", "Move")
				end
			end
		end
		if nextButton.Visible then
			local wait = math.ceil(ackReadyAt - os.clock())
			nextButton.Text = if wait > 0 then `{Text.get("Tutorial.Next")} ({wait})` else Text.get("Tutorial.Next")
			nextButton.Active = wait <= 0
			nextButton.AutoButtonColor = wait <= 0
		end
		tick += dt
		if tick >= 2 then
			tick = 0
			local def: any = Tutorial.ById[step]
			if def and (def.target == "PublicContainer" or def.target == "Channel") then
				lightUp(def)
			end
		end
	end)
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(render)
end

return TutorialController
