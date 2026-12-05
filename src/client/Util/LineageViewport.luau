--!strict
-- 0.48 founder amendment (Entry048): a small 3D stage for a character or a
-- lineage, used by Character Selection (the player's avatar), the Lineage
-- Awakening Chamber and Character > Lineage (each owned lineage). Display
-- only. Placeholder look: a ViewportFrame with either a clone of the
-- player's avatar or a simple mannequin tinted by the lineage's family colour
-- and ringed by its rarity colour (final lineage models are 0.5).
--
--   local view = LineageViewport.new(parent, size, position, { controls = true })
--   view.showLineage("Ashborn")     -- mannequin in the family / rarity look
--   view.showAvatar(Players.LocalPlayer)
--   view.rotate(30) / view.zoom(-1)
-- Drag (mouse or touch) turns the model; the optional buttons turn and zoom
-- it. Everything is cleaned up when the frame is destroyed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Lineages = require(Shared.Config.Lineages)
local Text = require(Shared.Util.Text)
local Ui = require(script.Parent.Ui)

local LineageViewport = {}

-- Placeholder family colours (robe tint); rarity colours come from Ui.
LineageViewport.FamilyColors = table.freeze({
	Fire = Color3.fromRGB(214, 92, 48),
	Frost = Color3.fromRGB(120, 190, 235),
	Storm = Color3.fromRGB(150, 140, 235),
	Arcane = Color3.fromRGB(170, 100, 220),
	Shadow = Color3.fromRGB(70, 60, 95),
	Earth = Color3.fromRGB(130, 150, 80),
	Light = Color3.fromRGB(240, 220, 140),
} :: { [string]: Color3 })

export type Options = {
	controls: boolean?, -- turn / zoom buttons under the stage
	spin: boolean?, -- turn slowly by itself until dragged
	background: Color3?,
}

export type View = {
	frame: ViewportFrame,
	showLineage: (lineageId: string?) -> (),
	showAvatar: (player: Player) -> (),
	showMystery: () -> (), -- the chamber before the press: a veiled figure
	rotate: (degrees: number) -> (),
	zoom: (steps: number) -> (),
	destroy: () -> (),
}

local SKIN = Color3.fromRGB(235, 205, 175)

local function block(model: Model, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

-- A simple robed wizard (about 6 studs tall, feet at y = 0, facing -Z).
local function mannequin(robe: Color3, accent: Color3, glow: boolean): Model
	local model = Instance.new("Model")
	model.Name = "Mannequin"
	local base = block(
		model,
		"Base",
		Vector3.new(0.4, 4.2, 4.2),
		CFrame.new(0, 0.2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		accent,
		Enum.Material.Neon
	)
	base.Shape = Enum.PartType.Cylinder
	block(model, "Robe", Vector3.new(2.2, 3.2, 1.4), CFrame.new(0, 2, 0), robe, Enum.Material.Fabric)
	block(model, "Hem", Vector3.new(2.6, 0.6, 1.8), CFrame.new(0, 0.7, 0), robe, Enum.Material.Fabric)
	block(model, "Sash", Vector3.new(2.25, 0.35, 1.45), CFrame.new(0, 2.6, 0), accent, Enum.Material.Neon)
	block(model, "ArmL", Vector3.new(0.7, 2.4, 0.8), CFrame.new(-1.45, 2.4, 0), robe, Enum.Material.Fabric)
	block(model, "ArmR", Vector3.new(0.7, 2.4, 0.8), CFrame.new(1.45, 2.4, 0), robe, Enum.Material.Fabric)
	local head = block(model, "Head", Vector3.new(1.3, 1.3, 1.3), CFrame.new(0, 4.25, 0), SKIN)
	head.Shape = Enum.PartType.Ball
	block(model, "HatBrim", Vector3.new(2.4, 0.2, 2.4), CFrame.new(0, 4.85, 0), robe, Enum.Material.Fabric)
	block(model, "HatTop", Vector3.new(1.2, 1.4, 1.2), CFrame.new(0, 5.6, 0), robe, Enum.Material.Fabric)
	block(model, "HatTip", Vector3.new(0.6, 0.8, 0.6), CFrame.new(0, 6.6, 0), accent, Enum.Material.Neon)
	block(
		model,
		"Wand",
		Vector3.new(0.18, 1.6, 0.18),
		CFrame.new(1.6, 1.6, -0.6) * CFrame.Angles(math.rad(-30), 0, 0),
		accent,
		Enum.Material.Neon
	)
	if glow then
		local aura = block(model, "Aura", Vector3.new(5.2, 5.2, 5.2), CFrame.new(0, 3, 0), accent, Enum.Material.Neon)
		aura.Shape = Enum.PartType.Ball
		aura.Transparency = 0.82
	end
	model.PrimaryPart = base
	return model
end

-- A clone of a character, still and anchored (no scripts, no physics).
local function avatarClone(player: Player): Model?
	local character = player.Character
	if not character then
		return nil
	end
	local archivable = character.Archivable
	character.Archivable = true
	local ok, clone = pcall(function()
		return character:Clone()
	end)
	character.Archivable = archivable
	if not ok or not clone then
		return nil
	end
	local model = clone :: Model
	for _, item in model:GetDescendants() do
		if item:IsA("BaseScript") or item:IsA("Sound") or item:IsA("ForceField") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	-- stand it on y = 0 at the origin, facing -Z (towards the stage camera)
	local boxCf, size = model:GetBoundingBox()
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local look = if root then root.CFrame.LookVector else boxCf.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	local centered = CFrame.new(-boxCf.Position) * model:GetPivot()
	model:PivotTo(CFrame.new(0, size.Y / 2, 0) * CFrame.Angles(0, -yaw, 0) * centered)
	return model
end

function LineageViewport.new(parent: Instance, size: UDim2, position: UDim2, options: Options?): View
	local opts: Options = options or {}
	local holder = Instance.new("Frame")
	holder.Name = "LineageViewport"
	holder.Size = size
	holder.Position = position
	holder.BackgroundTransparency = 1
	holder.Parent = parent

	local frame = Instance.new("ViewportFrame")
	frame.Name = "Stage"
	frame.Size = if opts.controls then UDim2.new(1, 0, 1, -34) else UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = opts.background or Color3.fromRGB(24, 22, 38)
	frame.BackgroundTransparency = 0
	frame.BorderSizePixel = 0
	frame.Ambient = Color3.fromRGB(150, 150, 165)
	frame.LightColor = Color3.fromRGB(255, 245, 230)
	frame.LightDirection = Vector3.new(-0.4, -1, -0.6)
	frame.Active = true
	frame.Parent = holder
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame

	local camera = Instance.new("Camera")
	camera.FieldOfView = 40
	camera.Parent = frame
	frame.CurrentCamera = camera

	local current: Model? = nil
	local basePivot = CFrame.identity
	local height = 6.5
	local angle = 0
	local distance = 14
	local spinning = opts.spin == true
	local connections: { RBXScriptConnection } = {}

	local function place()
		local model = current
		if not model then
			return
		end
		model:PivotTo(CFrame.Angles(0, math.rad(angle), 0) * basePivot)
		local focus = Vector3.new(0, height * 0.5, 0)
		camera.CFrame = CFrame.lookAt(focus + Vector3.new(0, height * 0.12, -distance), focus)
	end

	local function setModel(model: Model?, modelHeight: number)
		if current then
			current:Destroy()
		end
		current = model
		height = modelHeight
		distance = modelHeight * 2.1
		if model then
			basePivot = model:GetPivot()
			model.Parent = frame
		end
		place()
	end

	local view = {} :: View
	view.frame = frame

	view.showLineage = function(lineageId: string?)
		local lineage = if lineageId then Lineages.ById[lineageId] else nil
		if not lineage then
			view.showMystery()
			return
		end
		local robe = LineageViewport.FamilyColors[lineage.family] or Color3.fromRGB(120, 120, 140)
		local rarityColor = Ui.rarityColor(lineage.rarity)
		local glow = lineage.rarity ~= "Common" and lineage.rarity ~= "Uncommon"
		setModel(mannequin(robe, rarityColor, glow), 7)
	end

	view.showMystery = function()
		setModel(mannequin(Color3.fromRGB(60, 58, 80), Color3.fromRGB(200, 200, 220), true), 7)
	end

	view.showAvatar = function(player: Player)
		local model = avatarClone(player)
		if model then
			local _, extent = model:GetBoundingBox()
			setModel(model, math.max(4, extent.Y))
		else
			view.showMystery()
		end
	end

	view.rotate = function(degrees: number)
		angle = (angle + degrees) % 360
		place()
	end

	view.zoom = function(steps: number)
		distance = math.clamp(distance + steps * height * 0.25, height * 1.1, height * 3.2)
		place()
	end

	view.destroy = function()
		holder:Destroy()
	end

	-- drag to turn (mouse or one finger), wheel to zoom
	local dragging: InputObject? = nil
	local lastX = 0
	table.insert(
		connections,
		frame.InputBegan:Connect(function(input: InputObject)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				dragging = input
				lastX = input.Position.X
				spinning = false
			end
		end)
	)
	table.insert(
		connections,
		frame.InputChanged:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.MouseWheel then
				view.zoom(-input.Position.Z)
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
				local x = input.Position.X
				view.rotate((x - lastX) * 0.8)
				lastX = x
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			if input == dragging or (dragging ~= nil and input.UserInputType == Enum.UserInputType.MouseButton1) then
				dragging = nil
			end
		end)
	)
	table.insert(
		connections,
		RunService.RenderStepped:Connect(function(dt: number)
			if spinning and current then
				view.rotate(dt * 20)
			end
		end)
	)

	if opts.controls then
		local bar = Instance.new("Frame")
		bar.Name = "Controls"
		bar.BackgroundTransparency = 1
		bar.Size = UDim2.new(1, 0, 0, 30)
		bar.Position = UDim2.new(0, 0, 1, -30)
		bar.Parent = holder
		local layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		layout.Padding = UDim.new(0, 6)
		layout.Parent = bar
		local function control(key: string, onClick: () -> ())
			local b = Ui.button(bar, Text.get(key), UDim2.fromOffset(72, 30), function()
				spinning = false
				onClick()
			end)
			b.TextSize = 12
		end
		control("Ui.Entry.Viewport.Left", function()
			view.rotate(-30)
		end)
		control("Ui.Entry.Viewport.Right", function()
			view.rotate(30)
		end)
		control("Ui.Entry.Viewport.Closer", function()
			view.zoom(-1)
		end)
		control("Ui.Entry.Viewport.Farther", function()
			view.zoom(1)
		end)
	end

	holder.Destroying:Connect(function()
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
	end)

	return view
end

return LineageViewport
