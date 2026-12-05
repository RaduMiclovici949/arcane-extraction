--!strict
-- 0.48 WP11 welcome-back card (Bible §27; docs/audits/0.48/RETURN.md).
-- Display + intent only: shows the server's RecapSnapshot (a critical claim,
-- at most three prominent entries, "More" on demand) and sends RequestRecap.
-- Every claim button fires the OWNER's own remote (login gift, recovery
-- inbox, last expedition summary, lesson replay); the owner still decides
-- and the card asks the server for a fresh recap afterwards, so it never
-- shows a success the server did not report.
--   * non-modal: a card at the top of the screen; the game stays playable
--     behind it, "Play" dismisses it at once (PX07-50)
--   * hidden while the prologue / tutorial runs (Prologue / TutorialStep
--     attributes) and shown again when it ends
--   * after "Play", a small "Summary" chip stays for a short while so the
--     recap remains available on demand (RequestRecap "Open")
--   * touch: 40 px buttons, a narrower card; controls text for this device
-- Placeholder look (final art 0.5); text from Config/Strings048/Return.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local Config = require(Shared.Config.Return048)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local TouchActions = require(script.Parent.Parent.Parent.Util.TouchActions)
local Foreground = require(script.Parent.Parent.Parent.Util.Foreground)
local UiRules = require(Shared.Util.UiRules)

local LocalPlayer = Players.LocalPlayer

local ReturnController = {}

local RequestRecap = Net.get("RequestRecap")

local gui: ScreenGui
local panel: Frame
local body: ScrollingFrame
local chip: TextButton
local recap: any = nil
local open = false
local showMore = false
local chipToken = 0

local function rowHeight(): number
	return if TouchActions.enabled() then 40 else 28
end

-- The prologue / tutorial has the floor (PX07-50: no re-onboarding, and no
-- recap on top of a lesson).
local function suppressed(): boolean
	return LocalPlayer:GetAttribute("Prologue") ~= nil or typeof(LocalPlayer:GetAttribute("TutorialStep")) == "string"
end

local function act(action: string)
	if action == "Login" then
		Net.get("RequestLoginReward"):FireServer()
		RequestRecap:FireServer("Open") -- fresh facts after the owner answered
	elseif action == "Inbox" then
		Net.get("RequestRecoveryClaim"):FireServer("all")
		RequestRecap:FireServer("Open")
	elseif action == "Keepsake" then
		RequestRecap:FireServer("Keepsake") -- the server re-sends the recap
	elseif action == "Recap" then
		Net.get("RequestRecovery"):FireServer("View")
	elseif action == "Lessons" then
		Net.get("RequestPrologue"):FireServer("Lessons")
	end
end

local function addText(text: string, size: number, color: Color3?, order: number)
	local label = Ui.label(body, text, UDim2.new(1, -8, 0, 0), nil, size, color)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.LayoutOrder = order
end

local function addButtons(order: number, buttons: { { text: string, onClick: () -> () } })
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, -8, 0, rowHeight())
	row.LayoutOrder = order
	row.Parent = body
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
end

local function showChip()
	chipToken += 1
	local token = chipToken
	chip.Visible = not suppressed()
	task.delay(Config.ChipSeconds, function()
		if chipToken == token then
			chip.Visible = false
		end
	end)
end

local function dismiss()
	open = false
	panel.Visible = false
	RequestRecap:FireServer("Dismiss")
	showChip()
end

local render: () -> ()

local function addEntry(entry: any, order: () -> number)
	local color = if entry.group == "Claim" then Ui.Colors.Gold else nil
	addText(entry.text, 13, color, order())
	if entry.id == "Refresher" then
		local key = if TouchActions.enabled()
			then "Ui.ReturnController.Controls.Touch"
			else "Ui.ReturnController.Controls.PC"
		addText(Text.get(key), 12, Ui.Colors.Muted, order())
	end
	local action = entry.action
	if type(action) == "string" and Config.Actions[action] then
		addButtons(order(), {
			{
				text = Text.get(`Ui.ReturnController.Action.{action}`),
				onClick = function()
					act(action)
				end,
			},
		})
	end
end

-- Integration (WP08 x WP11): the card waits while a modal (the run recap,
-- a window), the tutorial or a safety notice holds the foreground, and comes
-- back by itself (Foreground.onChanged). Ui048 off: always allowed.
local function foregroundFree(): boolean
	local top = Foreground.top()
	return top == nil or (UiRules.LAYERS[top] or 0) <= UiRules.LAYERS.Goal
end

function render()
	panel.Visible = open and recap ~= nil and not suppressed() and foregroundFree()
	if not panel.Visible or not recap then
		return
	end
	chip.Visible = false
	Ui.clearRows(body)
	local index = 0
	local function order(): number
		index += 1
		return index
	end
	addText(recap.title or "", 16, Ui.Colors.Gold, order())
	if type(recap.sub) == "string" then
		addText(recap.sub, 12, Ui.Colors.Muted, order())
	end
	if type(recap.empty) == "string" then
		addText(recap.empty, 13, nil, order())
	end
	if type(recap.critical) == "table" then
		addText(recap.critical.text, 14, Ui.Colors.Info, order())
	end
	for _, entry in (if type(recap.entries) == "table" then recap.entries else {}) :: { any } do
		addEntry(entry, order)
	end
	local more = if type(recap.more) == "table" then recap.more else {}
	if showMore then
		for _, entry in more do
			addEntry(entry, order)
		end
	end
	if type(recap.footer) == "string" then
		addText(recap.footer, 11, Ui.Colors.Muted, order())
	end
	local buttons = {
		{ text = Text.get("Ui.ReturnController.Play"), onClick = dismiss },
	}
	if #more > 0 then
		table.insert(buttons, {
			text = Text.get(if showMore then "Ui.ReturnController.Less" else "Ui.ReturnController.More"),
			onClick = function()
				showMore = not showMore
				render()
			end,
		})
	end
	addButtons(order(), buttons)
end

function ReturnController:Start()
	gui = Ui.screen("WelcomeBack", 6)
	local touch = TouchActions.enabled()
	panel = Ui.panel(
		gui,
		UDim2.fromOffset(if touch then 330 else 380, if touch then 230 else 250),
		UDim2.new(0.5, 0, 0, if touch then 44 else 56),
		Vector2.new(0.5, 0)
	)
	panel.Visible = false
	body = Ui.list(panel, UDim2.new(1, -12, 1, -12), UDim2.fromOffset(8, 6))
	chip = Ui.button(gui, Text.get("Ui.ReturnController.Chip"), UDim2.fromOffset(96, rowHeight()), function()
		chip.Visible = false
		chipToken += 1
		RequestRecap:FireServer("Open")
	end)
	chip.AnchorPoint = Vector2.new(0.5, 0)
	chip.Position = UDim2.new(0.5, 0, 0, if touch then 44 else 56)
	chip.Visible = false
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	Net.get("RecapSnapshot").OnClientEvent:Connect(function(next: any)
		if type(next) ~= "table" then
			return
		end
		recap = next
		open = true
		render()
	end)
	Foreground.onChanged(function()
		if open then
			render()
		end
	end)
	for _, attribute in { "Prologue", "TutorialStep" } do
		LocalPlayer:GetAttributeChangedSignal(attribute):Connect(function()
			if open then
				render()
			elseif suppressed() then
				chip.Visible = false
			end
		end)
	end
end

return ReturnController
