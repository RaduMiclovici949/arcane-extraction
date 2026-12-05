--!strict
-- 0.48 founder amendment, Inventory lane: the player's own avatar in a
-- ViewportFrame (a local display copy: scripts stripped, anchored, never
-- replicated), dragged left / right (mouse or touch) to turn it. The turn
-- angle is remembered between redraws of the page. Display only.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Ui)

local CharacterViewport = {}

local yaw = math.rad(200) -- [DEFAULT] (0.48 autonomous design) a three-quarter front view
local DRAG_SPEED = 0.012 -- radians per pixel

local function displayCopy(character: Model): Model?
	local archivable = character.Archivable
	character.Archivable = true
	local ok, copy = pcall(function()
		return character:Clone()
	end)
	character.Archivable = archivable
	if not ok or not copy then
		return nil
	end
	for _, descendant in copy:GetDescendants() do
		if descendant:IsA("BaseScript") or descendant:IsA("ForceField") or descendant:IsA("Sound") then
			descendant:Destroy()
		elseif descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
		end
	end
	local humanoid = copy:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	return copy
end

-- Draws the viewport into `parent` at `size` / `position`. `emptyText` shows
-- while there is no character (respawning).
function CharacterViewport.draw(parent: Instance, size: UDim2, position: UDim2, emptyText: string): ViewportFrame
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "CharacterViewport"
	viewport.Size = size
	viewport.Position = position
	viewport.BackgroundColor3 = Ui.Colors.Panel
	viewport.BackgroundTransparency = 0.2
	viewport.BorderSizePixel = 0
	viewport.Ambient = Color3.fromRGB(170, 170, 190)
	viewport.LightColor = Color3.fromRGB(255, 245, 230)
	viewport.LightDirection = Vector3.new(-1, -1, -1)
	viewport.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = viewport

	local character = Players.LocalPlayer.Character
	local copy = character and displayCopy(character)
	local root = copy and (copy.PrimaryPart or copy:FindFirstChild("HumanoidRootPart"))
	if not copy or not root or not root:IsA("BasePart") then
		local label = Ui.label(viewport, emptyText, UDim2.fromScale(1, 1), nil, 12, Ui.Colors.Muted)
		label.TextXAlignment = Enum.TextXAlignment.Center
		if copy then
			copy:Destroy()
		end
		return viewport
	end
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local center = root.CFrame.Position
	copy:PivotTo(CFrame.new(center) * CFrame.Angles(0, yaw, 0))
	copy.Parent = world
	local camera = Instance.new("Camera")
	camera.FieldOfView = 40
	local _, extents = copy:GetBoundingBox()
	local distance = math.max(extents.Y, 4) * 1.55
	camera.CFrame = CFrame.lookAt(center + Vector3.new(0, 0.4, distance), center + Vector3.new(0, 0.2, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	-- drag to turn (mouse button 1 or one finger)
	local dragging: InputObject? = nil
	local lastX = 0
	local connections: { RBXScriptConnection } = {}
	table.insert(
		connections,
		viewport.InputBegan:Connect(function(input: InputObject)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				dragging = input
				lastX = input.Position.X
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input: InputObject)
			if not dragging then
				return
			end
			local moved = input.UserInputType == Enum.UserInputType.MouseMovement
				or (input.UserInputType == Enum.UserInputType.Touch and input == dragging)
			if moved then
				local dx = input.Position.X - lastX
				lastX = input.Position.X
				yaw += dx * DRAG_SPEED
				copy:PivotTo(CFrame.new(center) * CFrame.Angles(0, yaw, 0))
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			if input == dragging or (dragging and input.UserInputType == Enum.UserInputType.MouseButton1) then
				dragging = nil
			end
		end)
	)
	viewport.Destroying:Connect(function()
		for _, connection in connections do
			connection:Disconnect()
		end
	end)
	return viewport
end

return CharacterViewport
