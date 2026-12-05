--!strict
-- Shows short toast messages from the server's Notify remote (top of screen).
-- 0.46 WP16 (QOL.42, FD42.42.c): a toast's kind maps to a notification
-- category (Config/Settings.NotifyCategory); a category switched off in
-- Settings isn't shown. The crime confirmation dialog is separate and
-- always shows.
-- 0.48 WP00 C-NOTE (Ui048 flag): toasts go through the central queue
-- (Shared/Util/NoticeRules): critical / action notices show at once,
-- ordinary ones wait for a free slot (fewer on touch), group by key, expire
-- unshown and are held while the player is taking damage (combat).
-- Flag off = the 0.46 behaviour (every toast at once, newest four kept).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)
local NoticeRules = require(ReplicatedStorage.Shared.Util.NoticeRules)
local UserInputService = game:GetService("UserInputService")
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local NotifyController = {}

local MAX_TOASTS = 4
local LIFETIME = 4.5

local list: Frame
local SettingsController: any
local queue = NoticeRules.new()
local ordinaryVisible = 0
local combatUntil = 0
local COMBAT_HOLD = 6 -- seconds after taking damage that info / ambient wait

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

local function render(text: string, kind: string?, ordinary: boolean)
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

	if ordinary then
		ordinaryVisible += 1
	end
	task.delay(LIFETIME, function()
		toast:Destroy()
		if ordinary then
			ordinaryVisible = math.max(0, ordinaryVisible - 1)
		end
	end)
end

local function pump()
	local camera = workspace.CurrentCamera
	local small = camera ~= nil and camera.ViewportSize.X < 700
	local slots = NoticeRules.budget(UserInputService.TouchEnabled, small) - ordinaryVisible
	if slots <= 0 then
		return
	end
	-- 0.48 WP08 (PX01-17): ordinary toasts wait while the protected opening
	-- runs ("Prologue" attribute, set only while Prologue048 is on)
	local quiet = Players.LocalPlayer:GetAttribute("Prologue") ~= nil
	for _, notice in NoticeRules.take(queue, os.clock(), slots, os.clock() < combatUntil, quiet) do
		render(NoticeRules.label(notice), notice.kind, true)
	end
end

function NotifyController:Show(text: string, kind: string?, meta: any?)
	if SettingsController and not SettingsController:NotifyAllowed(kind) then
		return
	end
	if not FeatureFlags.isEnabled("Ui048") then
		render(text, kind, false)
		return
	end
	local notice = NoticeRules.make(text, kind, meta, os.clock())
	local verdict = NoticeRules.push(queue, notice, os.clock())
	if verdict == "show" then
		render(text, kind, false)
	elseif verdict == "queued" then
		pump()
	end
end

-- Drops queued notices about a fact that no longer holds (key prefix).
function NotifyController:Cancel(prefix: string)
	NoticeRules.cancel(queue, prefix)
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

	Net.get("Notify").OnClientEvent:Connect(function(text: string, kind: string, meta: any)
		if typeof(text) == "string" then
			self:Show(text, if typeof(kind) == "string" then kind else "info", meta)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			pump()
		end
	end)
	local function watch(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
		if not humanoid then
			return
		end
		local last = humanoid.Health
		humanoid.HealthChanged:Connect(function(health)
			if health < last then
				combatUntil = os.clock() + COMBAT_HOLD
			end
			last = health
		end)
	end
	local player = Players.LocalPlayer
	if player.Character then
		task.spawn(watch, player.Character)
	end
	player.CharacterAdded:Connect(watch)
end

return NotifyController
