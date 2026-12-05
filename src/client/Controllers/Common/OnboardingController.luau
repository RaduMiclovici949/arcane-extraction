--!strict
-- Next-goal banner (Update 0.3 WP8). Functional placeholder UI (final look
-- is 0.5). Display + intent only: shows the server's "NextGoal" attribute
-- (text from Config/Strings via Util/Text) with a Skip button that sends
-- RequestSkipTutorial. Gated on that attribute: it's only set while the
-- server's Onboarding flag is on. 0.46 WP16: hidden while the staged
-- tutorial panel shows a step ("TutorialStep" attribute, TutorialController).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local Foreground = require(script.Parent.Parent.Parent.Util.Foreground)

local LocalPlayer = Players.LocalPlayer

local OnboardingController = {}

local RequestSkipTutorial = Net.get("RequestSkipTutorial")

function OnboardingController:Start()
	local gui = Ui.screen("Onboarding", 6)
	local panel = Ui.panel(gui, UDim2.fromOffset(380, 56), UDim2.new(0.5, 0, 0, 70), Vector2.new(0.5, 0))
	panel.Visible = false
	local label = Ui.label(panel, "", UDim2.new(1, -100, 1, -12), UDim2.fromOffset(10, 6), 15)
	label.TextWrapped = true
	local skip = Ui.button(panel, Text.get("Ui.Onboarding.Skip"), UDim2.fromOffset(70, 26), function()
		RequestSkipTutorial:FireServer()
	end)
	skip.Position = UDim2.new(1, -80, 0.5, -13)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	-- 0.48 WP08 (Ui048): the banner is the "Goal" foreground layer (it sits
	-- where the discovery card does; one card at a time, Util/Foreground)
	local wanted = false
	local function show(visible: boolean)
		wanted = visible
		Foreground.want("Goal", visible)
		panel.Visible = visible and Foreground.allowed("Goal")
	end
	Foreground.onChanged(function()
		panel.Visible = wanted and Foreground.allowed("Goal")
	end)
	local hideTimer = 0
	local function refresh()
		local goal = LocalPlayer:GetAttribute("NextGoal")
		if typeof(goal) ~= "string" or typeof(LocalPlayer:GetAttribute("TutorialStep")) == "string" then
			show(false)
			return
		end
		label.Text = Text.get(`Onboarding.{goal}`)
		skip.Visible = goal ~= "Done" and goal ~= "Skipped"
		show(true)
		if goal == "Done" or goal == "Skipped" then
			hideTimer += 1
			local mine = hideTimer
			task.delay(8, function()
				if mine == hideTimer then
					show(false)
				end
			end)
		end
	end
	LocalPlayer:GetAttributeChangedSignal("NextGoal"):Connect(refresh)
	LocalPlayer:GetAttributeChangedSignal("TutorialStep"):Connect(refresh)
	refresh()
end

return OnboardingController
