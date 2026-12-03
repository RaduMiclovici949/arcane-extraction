--!strict
-- Fishing on the client (display + intent only, FishingService decides).
-- After you cast at a fishing spot the server sets "FishBiteAt" (server
-- time). This shows "Waiting for a bite...", then "BITE! Reel in!" at that
-- moment; press R or tap Reel to send RequestFishReel.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Text = require(ReplicatedStorage.Shared.Util.Text)

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local FeatureFlags = require(ReplicatedStorage:WaitForChild("Shared").Util.FeatureFlags)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local FishingController = {}

local RequestFishReel = Net.get("RequestFishReel")

function FishingController:Start()
	if FeatureFlags.isEnabled("RetireFishing") then
		return -- 0.3: fishing removed
	end
	local gui = Ui.screen("Fishing", 7)
	local panel = Ui.panel(gui, UDim2.fromOffset(260, 70), UDim2.fromScale(0.5, 0.3), Vector2.new(0.5, 0.5))
	panel.Visible = false
	local text = Ui.label(panel, "", UDim2.new(1, -20, 0, 30), UDim2.fromOffset(10, 6), 18)
	text.TextXAlignment = Enum.TextXAlignment.Center
	local reel = Ui.button(panel, Text.get("Ui.Fishing.ReelR"), UDim2.fromOffset(120, 24), function()
		RequestFishReel:FireServer()
	end, Color3.fromRGB(60, 110, 160))
	reel.AnchorPoint = Vector2.new(0.5, 0)
	reel.Position = UDim2.new(0.5, 0, 0, 40)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	ContextActionService:BindAction("FishReel", function(_, state)
		if state == Enum.UserInputState.Begin and LocalPlayer:GetAttribute("FishBiteAt") ~= nil then
			RequestFishReel:FireServer()
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.R)

	RunService.RenderStepped:Connect(function()
		local biteAt = LocalPlayer:GetAttribute("FishBiteAt")
		panel.Visible = typeof(biteAt) == "number"
		if typeof(biteAt) == "number" then
			local biting = workspace:GetServerTimeNow() >= biteAt
			text.Text = if biting then Text.get("Ui.Fishing.BITEReelIn") else Text.get("Ui.Fishing.WaitingForABite")
			text.TextColor3 = if biting then Ui.Colors.Gold else Ui.Colors.Text
		end
	end)
end

return FishingController
