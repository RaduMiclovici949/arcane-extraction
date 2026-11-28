--!strict
-- In-map HUD (display only): Ghost/Red badge with the ghost timer, carried
-- coins, bag contents, and the extraction channel progress bar.
-- Reads server-owned Player attributes (RunState, GhostEndsAt, CarriedGold,
-- ExtractEndsAt, ExtractDuration) and the inventory snapshot.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage:WaitForChild("Shared").Config.Items)
local ItemRules = require(ReplicatedStorage.Shared.Util.ItemRules)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local RunHudController = {}
local InventoryController

function RunHudController:Init(registry)
	InventoryController = registry.InventoryController
end

local function formatTime(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

function RunHudController:Start()
	local gui = Ui.screen("RunHud", 5)

	-- Top-left: state + coins + bag
	local panel = Ui.panel(gui, UDim2.fromOffset(240, 230), UDim2.fromOffset(12, 60))
	local stateLabel = Ui.label(panel, "", UDim2.new(1, -20, 0, 28), UDim2.fromOffset(10, 8), 22)
	stateLabel.Font = Enum.Font.GothamBlack
	local hintLabel = Ui.label(panel, "", UDim2.new(1, -20, 0, 30), UDim2.fromOffset(10, 36), 12, Ui.Colors.Muted)
	local coinsLabel = Ui.label(panel, "", UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 68), 15, Ui.Colors.Gold)
	local bagLabel = Ui.label(panel, "", UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 92), 14)
	local bagList = Ui.list(panel, UDim2.new(1, -20, 1, -122), UDim2.fromOffset(10, 116))

	-- Bottom-center: extraction progress
	local channelBack = Ui.panel(gui, UDim2.fromOffset(300, 26), UDim2.new(0.5, 0, 1, -130), Vector2.new(0.5, 1))
	channelBack.Visible = false
	local channelFill = Instance.new("Frame")
	channelFill.BackgroundColor3 = Color3.fromRGB(80, 220, 255)
	channelFill.BorderSizePixel = 0
	channelFill.Size = UDim2.fromScale(0, 1)
	channelFill.Parent = channelBack
	Instance.new("UICorner").Parent = channelFill
	local channelText = Ui.label(channelBack, "Extracting...", UDim2.fromScale(1, 1), nil, 14)
	channelText.TextXAlignment = Enum.TextXAlignment.Center
	channelText.ZIndex = 2

	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	local function refreshBag(snapshot: any)
		Ui.clearRows(bagList)
		local carried = snapshot.carried or {}
		bagLabel.Text = `Bag {ItemRules.slotsUsed(carried)}/{snapshot.bagSlots}`
		for i, item in carried do
			local template = Items[item.id]
			local name = if template then template.displayName else item.id
			if item.bound then
				name ..= " (bound)"
			end
			local row = Ui.label(bagList, name, UDim2.new(1, 0, 0, 18), nil, 13, Ui.TierColors[item.tier] or Ui.Colors.Text)
			row.LayoutOrder = i
		end
	end
	InventoryController:OnChanged(refreshBag)

	RunService.RenderStepped:Connect(function()
		local state = LocalPlayer:GetAttribute("RunState")
		local now = workspace:GetServerTimeNow()
		if state == "Ghost" then
			local endsAt = LocalPlayer:GetAttribute("GhostEndsAt") :: number?
			stateLabel.Text = `GHOST  {formatTime((endsAt or now) - now)}`
			stateLabel.TextColor3 = Ui.Colors.Ghost
			hintLabel.Text = "Safe. Break into a building or sell to go Red."
		elseif state == "Red" then
			stateLabel.Text = "RED"
			stateLabel.TextColor3 = Ui.Colors.Red
			hintLabel.Text = "You can be attacked. Reach a channel to extract!"
		elseif state == "Police" then
			stateLabel.Text = "POLICE"
			stateLabel.TextColor3 = Color3.fromRGB(110, 160, 255)
			hintLabel.Text = "Take down Red players for bounties. Extract when you're done."
		else
			stateLabel.Text = "..."
			stateLabel.TextColor3 = Ui.Colors.Muted
			hintLabel.Text = ""
		end
		coinsLabel.Text = `Coins: {LocalPlayer:GetAttribute("CarriedGold") or 0} (carried)`

		local extractEndsAt = LocalPlayer:GetAttribute("ExtractEndsAt") :: number?
		local duration = LocalPlayer:GetAttribute("ExtractDuration") :: number?
		if extractEndsAt and duration and duration > 0 then
			channelBack.Visible = true
			local progress = 1 - math.clamp((extractEndsAt - now) / duration, 0, 1)
			channelFill.Size = UDim2.fromScale(progress, 1)
		else
			channelBack.Visible = false
		end
	end)
end

return RunHudController
