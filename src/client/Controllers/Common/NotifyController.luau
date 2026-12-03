--!strict
-- Shows short toast messages from the server's Notify remote (top of screen).
-- 0.46 WP16 (QOL.42, FD42.42.c): a toast's kind maps to a notification
-- category (Config/Settings.NotifyCategory); a category switched off in
-- Settings isn't shown. The crime confirmation dialog is separate and
-- always shows.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local NotifyController = {}

local MAX_TOASTS = 4
local LIFETIME = 4.5

local list: Frame
local SettingsController: any

local function colorFor(kind: string): Color3
	if kind == "good" then
		return Ui.Colors.Good
	elseif kind == "bad" then
		return Ui.Colors.Bad
	elseif kind == "legendary" then
		return Color3.fromRGB(255, 195, 50) -- server-wide Legendary find (UPDATE_0.2 WP9)
	end
	return Ui.Colors.Info
end

function NotifyController:Show(text: string, kind: string?)
	if SettingsController and not SettingsController:NotifyAllowed(kind) then
		return
	end
	local toast = Ui.panel(list, UDim2.fromScale(1, 0), UDim2.new())
	toast.AutomaticSize = Enum.AutomaticSize.Y
	toast.LayoutOrder = math.floor(os.clock() * 1000)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingRight = UDim.new(0, 10)
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingBottom = UDim.new(0, 6)
	padding.Parent = toast
	local stroke = Instance.new("UIStroke")
	stroke.Color = colorFor(kind or "info")
	stroke.Thickness = 2
	stroke.Parent = toast
	local label = Ui.label(toast, text, UDim2.fromScale(1, 0), nil, 15)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextXAlignment = Enum.TextXAlignment.Center

	-- Keep only the newest few
	local toasts = {}
	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			table.insert(toasts, child)
		end
	end
	table.sort(toasts, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	for i = 1, #toasts - MAX_TOASTS do
		toasts[i]:Destroy()
	end

	task.delay(LIFETIME, function()
		toast:Destroy()
	end)
end

function NotifyController:Init(registry)
	SettingsController = registry.SettingsController
end

function NotifyController:Start()
	local gui = Ui.screen("Notifications", 20)
	list = Instance.new("Frame")
	list.BackgroundTransparency = 1
	list.AnchorPoint = Vector2.new(0.5, 0)
	list.Position = UDim2.new(0.5, 0, 0, 12)
	list.Size = UDim2.fromOffset(420, 300)
	list.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = list
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	Net.get("Notify").OnClientEvent:Connect(function(text: string, kind: string)
		if typeof(text) == "string" then
			self:Show(text, if typeof(kind) == "string" then kind else "info")
		end
	end)
end

return NotifyController
