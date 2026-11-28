--!strict
-- Minimal HUD: mana bar driven by the server-owned "Mana" attribute.
-- Read-only display. Swap for a real UI later without touching game logic.

local Players = game:GetService("Players")

local LocalPlayer = Players.LocalPlayer

local HudController = {}

function HudController:Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false

	local back = Instance.new("Frame")
	back.AnchorPoint = Vector2.new(0.5, 1)
	back.Position = UDim2.new(0.5, 0, 1, -24)
	back.Size = UDim2.fromOffset(260, 14)
	back.BackgroundColor3 = Color3.fromRGB(20, 20, 35)
	back.BorderSizePixel = 0
	back.Parent = gui
	Instance.new("UICorner").Parent = back

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(90, 140, 255)
	fill.BorderSizePixel = 0
	fill.Parent = back
	Instance.new("UICorner").Parent = fill

	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	local function refresh()
		local mana = (LocalPlayer:GetAttribute("Mana") :: number?) or 0
		local maxMana = (LocalPlayer:GetAttribute("MaxMana") :: number?) or 100
		fill.Size = UDim2.fromScale(math.clamp(mana / maxMana, 0, 1), 1)
	end
	LocalPlayer:GetAttributeChangedSignal("Mana"):Connect(refresh)
	refresh()
end

return HudController
