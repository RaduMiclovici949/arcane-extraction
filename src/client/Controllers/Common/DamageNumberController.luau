--!strict
-- Floating damage numbers (0.46 WP16, M5.17). Display only: DamageFact from
-- the server (what you dealt: gold; what you took: red). Off with the
-- "Damage numbers" HUD setting. Reduced motion keeps them still.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local DamageNumberController = {}

local SettingsController: any
local LIFETIME = 0.9

function DamageNumberController:Init(registry)
	SettingsController = registry.SettingsController
end

function DamageNumberController:Start()
	local LocalPlayer = Players.LocalPlayer
	Net.get("DamageFact").OnClientEvent:Connect(function(position: Vector3, amount: number, kind: string)
		if SettingsController:Get("Hud_DamageNumbers") == false then
			return
		end
		if typeof(position) ~= "Vector3" or typeof(amount) ~= "number" then
			return
		end
		local anchor = Instance.new("Part")
		anchor.Name = "DamageNumber"
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.Transparency = 1
		anchor.Size = Vector3.one
		local jitter = Vector3.new(math.random() * 2 - 1, 0, math.random() * 2 - 1)
		anchor.Position = position + Vector3.new(0, 3, 0) + jitter
		local billboard = Instance.new("BillboardGui")
		billboard.AlwaysOnTop = true
		billboard.Size = UDim2.fromOffset(80, 30)
		billboard.LightInfluence = 0
		billboard.Parent = anchor
		local color = if kind == "taken" then Ui.Colors.Bad else Ui.Colors.Gold
		local label = Ui.label(billboard, tostring(amount), UDim2.fromScale(1, 1), nil, 20, color)
		label.Name = "Amount"
		label.Font = Enum.Font.GothamBlack
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.TextStrokeTransparency = 0.2
		anchor.Parent = workspace
		if LocalPlayer:GetAttribute("ReducedMotion") ~= true then
			TweenService:Create(billboard, TweenInfo.new(LIFETIME), { StudsOffset = Vector3.new(0, 2.5, 0) }):Play()
		end
		TweenService:Create(label, TweenInfo.new(LIFETIME), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		task.delay(LIFETIME, function()
			anchor:Destroy()
		end)
	end)
end

return DamageNumberController
