--!strict
-- Entry methods on the client (display + intent only, EntryService decides):
--   * Hides the "Pick lock" / "Breach" / "Unlock" prompts unless your bag
--     has a lockpick / breach charge / the right key, and once the
--     building is open.
--   * The lockpick timing bar: shown while the server's "Lockpick*" Player
--     attributes are set. Press Space / click "Pick" (touch) when the cursor
--     is in the gold zone; the server reads the cursor at its own clock.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local EntryController = {}
local InventoryController: any

local RequestLockpickPress = Net.get("RequestLockpickPress")
local RequestLockpickCancel = Net.get("RequestLockpickCancel")

local function carried(): { any }
	local snapshot = InventoryController:Get()
	return if snapshot then snapshot.carried or {} else {}
end

local function hasItem(test: (any) -> boolean): boolean
	for _, item in carried() do
		local template = Items[item.id]
		if template and test(template) then
			return true
		end
	end
	return false
end

local function refreshPrompts()
	for _, prompt in workspace:GetDescendants() do
		if prompt:IsA("ProximityPrompt") then
			local entry = prompt:GetAttribute("Entry")
			if typeof(entry) == "string" then
				local building = prompt.Parent and prompt.Parent.Parent
				local open = building ~= nil and building:GetAttribute("Open") == true
				local usable = false
				if entry == "Lockpick" then
					usable = hasItem(function(t)
						return t.id == "Tool_Lockpick"
					end)
				elseif entry == "Breach" then
					usable = hasItem(function(t)
						return t.id == "Tool_BreachCharge"
					end)
				elseif entry == "Key" then
					local opens = prompt:GetAttribute("Opens")
					usable = hasItem(function(t)
						return t.kind == "Key" and t.opens == opens
					end)
				end
				prompt.Enabled = usable and not open
			end
		end
	end
end

function EntryController:Init(registry)
	InventoryController = registry.InventoryController
end

function EntryController:Start()
	InventoryController:OnChanged(refreshPrompts)
	task.spawn(function()
		while true do
			task.wait(1) -- buildings open / reset
			refreshPrompts()
		end
	end)

	-- Lockpick bar
	local gui = Ui.screen("Lockpick", 8)
	local panel = Ui.panel(gui, UDim2.fromOffset(360, 96), UDim2.fromScale(0.5, 0.62), Vector2.new(0.5, 0.5))
	panel.Visible = false
	local title =
		Ui.label(panel, Text.get("Ui.Entry.PickTheLockPress"), UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 6), 13)
	title.TextXAlignment = Enum.TextXAlignment.Center
	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(1, -20, 0, 18)
	bar.Position = UDim2.fromOffset(10, 32)
	bar.BackgroundColor3 = Ui.Colors.PanelLight
	bar.BorderSizePixel = 0
	bar.Parent = panel
	local zone = Instance.new("Frame")
	zone.BackgroundColor3 = Ui.Colors.Gold
	zone.BorderSizePixel = 0
	zone.Parent = bar
	local cursor = Instance.new("Frame")
	cursor.Size = UDim2.new(0, 4, 1, 8)
	cursor.AnchorPoint = Vector2.new(0.5, 0.5)
	cursor.BackgroundColor3 = Color3.new(1, 1, 1)
	cursor.BorderSizePixel = 0
	cursor.Parent = bar
	local misses = Ui.label(panel, "", UDim2.fromOffset(140, 20), UDim2.fromOffset(10, 62), 12, Ui.Colors.Muted)
	local pick = Ui.button(panel, Text.get("Ui.Entry.Pick"), UDim2.fromOffset(80, 26), function()
		RequestLockpickPress:FireServer()
	end, Color3.fromRGB(60, 110, 70))
	pick.Position = UDim2.new(1, -180, 0, 60)
	local cancel = Ui.button(panel, Text.get("Ui.Entry.Cancel"), UDim2.fromOffset(80, 26), function()
		RequestLockpickCancel:FireServer()
	end)
	cancel.Position = UDim2.new(1, -92, 0, 60)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	local active = false
	ContextActionService:BindAction("LockpickPress", function(_, state)
		if active and state == Enum.UserInputState.Begin then
			RequestLockpickPress:FireServer()
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.Space)

	RunService.RenderStepped:Connect(function()
		local start = LocalPlayer:GetAttribute("LockpickStart")
		active = typeof(start) == "number"
		panel.Visible = active
		if not active then
			return
		end
		local period = (LocalPlayer:GetAttribute("LockpickPeriod") :: number?) or 1.4
		local target = (LocalPlayer:GetAttribute("LockpickTarget") :: number?) or 0.4
		local width = (LocalPlayer:GetAttribute("LockpickWidth") :: number?) or 0.15
		zone.Position = UDim2.fromScale(target, 0)
		zone.Size = UDim2.fromScale(width, 1)
		local t = ((workspace:GetServerTimeNow() - (start :: number)) / period) % 2
		cursor.Position = UDim2.fromScale(if t <= 1 then t else 2 - t, 0.5)
		misses.Text = Text.format("Ui.Entry.Misses3", { value = LocalPlayer:GetAttribute("LockpickMisses") or 0 })
	end)
end

return EntryController
