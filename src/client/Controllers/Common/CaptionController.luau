--!strict
-- Sound captions (0.46 WP16, QOL.45, FDL R12.55). Shows a short caption for
-- every client sound cue (Util/Captions) while the "Sound captions" setting
-- is on: bottom-centre, above the hotbar, newest last, each for 3 s.

local Players = game:GetService("Players")

local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local Captions = require(Util.Captions)

local CaptionController = {}

local SettingsController: any
local LIFETIME = 3
local MAX_LINES = 3

function CaptionController:Init(registry)
	SettingsController = registry.SettingsController
end

function CaptionController:Start()
	local gui = Ui.screen("Captions", 25)
	local box = Instance.new("Frame")
	box.Name = "Lines"
	box.BackgroundTransparency = 1
	box.AnchorPoint = Vector2.new(0.5, 1)
	box.Position = UDim2.new(0.5, 0, 1, -150)
	box.Size = UDim2.fromOffset(420, 90)
	box.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2)
	layout.Parent = box
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local order = 0
	Captions.listen(function(text: string)
		if SettingsController:Get("Captions") ~= true then
			return
		end
		order += 1
		local line = Ui.label(box, text, UDim2.fromOffset(420, 24), nil, 16)
		line.Name = "Caption"
		line.LayoutOrder = order
		line.BackgroundTransparency = 0.35
		line.BackgroundColor3 = Color3.new(0, 0, 0)
		line.TextXAlignment = Enum.TextXAlignment.Center
		local lines = {}
		for _, child in box:GetChildren() do
			if child:IsA("TextLabel") then
				table.insert(lines, child)
			end
		end
		table.sort(lines, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		for i = 1, #lines - MAX_LINES do
			lines[i]:Destroy()
		end
		task.delay(LIFETIME, function()
			line:Destroy()
		end)
	end)
end

return CaptionController
