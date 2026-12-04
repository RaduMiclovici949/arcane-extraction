--!strict
-- Nameplates (display only): every player's name, wizard level and worn
-- title above their head, from the server's "Level" and "CosmeticTitle"
-- Player attributes (ProgressionService, UnlockService).
-- 0.47 C03: a third line, the "RareFlex" attribute (RareFlexService: the
-- rarest certified find, hubs only; the server composes the text).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage:WaitForChild("Shared").Config.Cosmetics)

local NameplateController = {}

local PLATE_NAME = "WizardNameplate"

local function textFor(player: Player): (string, string)
	local level = player:GetAttribute("Level") or 1
	local titleId = player:GetAttribute("CosmeticTitle")
	local title = if typeof(titleId) == "string" and Cosmetics[titleId] then Cosmetics[titleId].displayName else ""
	local rank = player:GetAttribute("WatchRank") -- 0.46 GC.B.23: on-duty Watch rank title (cosmetic)
	if player:GetAttribute("RunState") == "Police" and typeof(rank) == "string" then
		title = `Watch {rank}`
	end
	return `{player.DisplayName}  ·  Lv {level}`, title
end

local function attach(player: Player, character: Model)
	local head = character:WaitForChild("Head", 5)
	if not head or not head:IsA("BasePart") then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None -- ours replaces Roblox's
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = PLATE_NAME
	gui.Size = UDim2.fromOffset(220, 60)
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.MaxDistance = 90
	gui.Adornee = head
	local name = Instance.new("TextLabel")
	name.Size = UDim2.fromScale(1, 0.4)
	name.BackgroundTransparency = 1
	name.Font = Enum.Font.GothamBold
	name.TextScaled = true
	name.TextColor3 = Color3.new(1, 1, 1)
	name.TextStrokeTransparency = 0.4
	name.Parent = gui
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 0.29)
	title.Position = UDim2.fromScale(0, 0.42)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamMedium
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 215, 120)
	title.TextStrokeTransparency = 0.5
	title.Parent = gui
	local flex = Instance.new("TextLabel")
	flex.Size = UDim2.fromScale(1, 0.26)
	flex.Position = UDim2.fromScale(0, 0.73)
	flex.BackgroundTransparency = 1
	flex.Font = Enum.Font.GothamMedium
	flex.TextScaled = true
	flex.TextColor3 = Color3.fromRGB(240, 228, 66)
	flex.TextStrokeTransparency = 0.5
	flex.Parent = gui
	local function refresh()
		name.Text, title.Text = textFor(player)
		local line = player:GetAttribute("RareFlex")
		flex.Text = if typeof(line) == "string" then line else ""
	end
	refresh()
	player:GetAttributeChangedSignal("Level"):Connect(refresh)
	player:GetAttributeChangedSignal("CosmeticTitle"):Connect(refresh)
	player:GetAttributeChangedSignal("RunState"):Connect(refresh)
	player:GetAttributeChangedSignal("WatchRank"):Connect(refresh)
	player:GetAttributeChangedSignal("RareFlex"):Connect(refresh)
	gui.Parent = head
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		attach(player, character)
	end)
	if player.Character then
		task.spawn(attach, player, player.Character)
	end
end

function NameplateController:Start()
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return NameplateController
