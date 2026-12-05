--!strict
-- First-crime confirmation dialog (0.3 GC B.1, built in 0.46). Display +
-- intent only: the server refused the action and sent CrimeWarning; Confirm
-- sends RequestCrimeConsent so the next action of that kind turns the player
-- Red and happens. Cancel changes nothing. Works the same on touch.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Text = require(ReplicatedStorage.Shared.Util.Text)

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local Handbook = require(script.Parent.Parent.Parent.Util.Handbook)
local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)

local CrimeWarningController = {}

function CrimeWarningController:Init(_registry) end

function CrimeWarningController:Start()
	local gui = Ui.screen("CrimeWarning", 40)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local panel = Ui.panel(gui, UDim2.fromOffset(420, 190), UDim2.fromScale(0.5, 0.42), Vector2.new(0.5, 0.5))
	panel.Visible = false
	local title = Ui.label(panel, "", UDim2.new(1, -24, 0, 30), UDim2.fromOffset(12, 10), 20)
	title.Font = Enum.Font.GothamBold
	title.TextColor3 = Color3.fromRGB(255, 110, 100)
	local body = Ui.label(panel, "", UDim2.new(1, -24, 0, 80), UDim2.fromOffset(12, 44), 14)
	body.TextWrapped = true
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top
	local pending: string? = nil
	if FeatureFlags.isEnabled("Ui048") then
		-- 0.48 Home lane: what Red means before you choose (Journal › How it works)
		-- 0.49 CH02: the title wraps beside the button instead of being cut
		-- ("Attack a townsperson or" lost "guard?")
		title.Size = UDim2.new(1, -150, 0, 48)
		title.TextWrapped = true
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextYAlignment = Enum.TextYAlignment.Top
		body.Position = UDim2.fromOffset(12, 64)
		panel.Size = UDim2.fromOffset(420, 210)
		local help = Ui.button(panel, Text.get("Ui.Handbook.WhatIsRed"), UDim2.fromOffset(0, 26), function()
			pending = nil
			panel.Visible = false
			Handbook.show("States")
		end)
		help.AutomaticSize = Enum.AutomaticSize.X
		help.AnchorPoint = Vector2.new(1, 0)
		help.Position = UDim2.new(1, -12, 0, 12)
		help.Name = "HowItWorks"
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 8)
		pad.PaddingRight = UDim.new(0, 8)
		pad.Parent = help
	end
	local confirm = Ui.button(panel, Text.get("Ui.CrimeWarning.DoItTurnRed"), UDim2.fromOffset(180, 40), function()
		if pending then
			Net.get("RequestCrimeConsent"):FireServer(pending)
		end
		pending = nil
		panel.Visible = false
	end, Color3.fromRGB(150, 50, 50))
	confirm.Position = UDim2.new(0, 12, 1, -52)
	confirm.Name = "Confirm"
	local cancel = Ui.button(panel, Text.get("Ui.CrimeWarning.StayAGhost"), UDim2.fromOffset(180, 40), function()
		pending = nil
		panel.Visible = false
	end)
	cancel.Position = UDim2.new(1, -192, 1, -52)
	cancel.Name = "Cancel"
	Net.get("CrimeWarning").OnClientEvent:Connect(function(category: string, heading: string, text: string)
		pending = category
		title.Text = heading
		body.Text = text
		panel.Visible = true
	end)
end

return CrimeWarningController
