--!strict
-- Furniture placement preview (0.46 WP11: FD42.56.a/b/c). Display + intent:
-- a ghost of the piece follows the pointer (PC) or the screen center
-- (touch), snapped to the grid with Shared/Util/Placement, green when the
-- server's own rule accepts it and red (with the reason) when not. R or the
-- Rotate button turns it 90 degrees; click / Place commits
-- (RequestPlaceDecor, or RequestMoveDecor when moving a placed piece);
-- Cancel / Escape leaves without changes. The zone (Interior / Garden) is
-- picked from where the ghost stands. The server re-checks everything.
-- 0.48 Access (WP09, Access048; PX06-32 / 38 / 40): button alternatives to
-- precise aiming: "Hold spot" freezes the ghost where it is (camera moves no
-- longer drag it) and four arrows move it one grid step relative to the
-- camera. Off = the 0.46 panel.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Furniture = require(Shared.Config.Furniture)
local Text = require(Shared.Util.Text)
local Placement = require(Shared.Util.Placement)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Ui = require(script.Parent.Ui)

local LocalPlayer = Players.LocalPlayer

local PlacementMode = {}

export type Options = {
	id: string, -- Config/Furniture id
	moveIndex: number?, -- index into House.Decor when moving
	tier: number, -- house tier
	pieces: { Placement.Piece }, -- what's placed now
	rotation: number?,
}

-- This player's plot in this server (HouseService sets OwnerUserId), or nil.
function PlacementMode.ownPlot(): BasePart?
	for _, plot in CollectionService:GetTagged(MapTags.HomePlot) do
		if plot:IsA("BasePart") and plot:GetAttribute("OwnerUserId") == LocalPlayer.UserId then
			return plot
		end
	end
	return nil
end

local active: { stop: () -> () }? = nil

function PlacementMode.isActive(): boolean
	return active ~= nil
end

function PlacementMode.stop()
	if active then
		active.stop()
	end
end

function PlacementMode.start(gui: ScreenGui, options: Options): string?
	PlacementMode.stop()
	local def = Furniture.Placeable[options.id] -- 0.47 F: 0.46 + curated pieces
	local plot = PlacementMode.ownPlot()
	if not def then
		return "unknown furniture"
	end
	if not plot then
		return "your lot isn't in this server"
	end
	local rotation = options.rotation or 0
	local ghost = Instance.new("Part")
	ghost.Name = "PlacementGhost"
	ghost.Anchored = true
	ghost.CanCollide = false
	ghost.CanQuery = false
	ghost.CanTouch = false
	ghost.CastShadow = false
	ghost.Material = Enum.Material.ForceField
	ghost.Transparency = 0.35
	ghost.Size = def.size
	ghost.Parent = workspace

	local access = FeatureFlags.isEnabled("Access048")
	local panel = Ui.panel(
		gui,
		UDim2.fromOffset(420, if access then 132 else 92),
		UDim2.new(0.5, 0, 1, if access then -150 else -110),
		Vector2.new(0.5, 0)
	)
	local held: Vector3? = nil -- 0.48 Access: "Hold spot" point
	local nudge = Vector3.zero -- 0.48 Access: arrow offset (studs, world)
	local aimPointRef: () -> Vector3? = function()
		return nil
	end
	local status = Ui.label(panel, "", UDim2.new(1, -16, 0, 40), UDim2.fromOffset(8, 4), 13)
	local current: { zone: string, x: number, z: number, r: number, ok: boolean }? = nil
	local connections: { RBXScriptConnection } = {}

	local function stop()
		for _, c in connections do
			c:Disconnect()
		end
		ghost:Destroy()
		panel:Destroy()
		active = nil
	end

	local function commit()
		local c = current
		if not c or not c.ok then
			return
		end
		if options.moveIndex then
			Net.get("RequestMoveDecor"):FireServer(options.moveIndex, c.zone, c.x, c.z, c.r)
		else
			Net.get("RequestPlaceDecor"):FireServer(options.id, c.zone, c.x, c.z, c.r)
		end
		stop()
	end

	local function rotate()
		rotation = (rotation + Furniture.Placement.RotationStep) % 360
	end

	local buttons: { { text: string, onClick: () -> (), color: Color3? } } = {
		{ text = "Rotate (R)", onClick = rotate },
		{ text = "Place", onClick = commit, color = Color3.fromRGB(60, 120, 70) },
		{ text = "Cancel", onClick = stop, color = Color3.fromRGB(120, 60, 60) },
	}
	for i, spec in buttons do
		local button = Ui.button(panel, spec.text, UDim2.fromOffset(128, 34), spec.onClick, spec.color)
		button.Position = UDim2.fromOffset(8 + (i - 1) * 136, 50)
	end
	if access then
		local function step(dx: number, dz: number)
			return function()
				local camera = workspace.CurrentCamera
				if not camera then
					return
				end
				local look = camera.CFrame.LookVector
				local flat = Vector3.new(look.X, 0, look.Z)
				flat = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
				local right = Vector3.new(-flat.Z, 0, flat.X)
				local grid = Furniture.Placement.Grid
				nudge += (right * dx + flat * dz) * grid
			end
		end
		local holdButton: TextButton
		holdButton = Ui.button(panel, Text.get("Access.Place.Hold"), UDim2.fromOffset(128, 30), function()
			if held then
				held, nudge = nil, Vector3.zero
				holdButton.Text = Text.get("Access.Place.Hold")
			else
				held = aimPointRef()
				holdButton.Text = Text.get("Access.Place.Release")
			end
		end)
		holdButton.Position = UDim2.fromOffset(8, 92)
		local arrows = {
			{ key = "Access.Editor.Left", fn = step(-1, 0) },
			{ key = "Access.Editor.Up", fn = step(0, 1) },
			{ key = "Access.Editor.Down", fn = step(0, -1) },
			{ key = "Access.Editor.Right", fn = step(1, 0) },
		}
		for i, arrow in arrows do
			local button = Ui.button(panel, Text.get(arrow.key), UDim2.fromOffset(62, 30), arrow.fn)
			button.Position = UDim2.fromOffset(144 + (i - 1) * 68, 92)
		end
	end

	local function aimPoint(): Vector3?
		local camera = workspace.CurrentCamera
		if not camera then
			return nil
		end
		local screen = if UserInputService.TouchEnabled and not UserInputService.MouseEnabled
			then camera.ViewportSize / 2
			else UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(screen.X, screen.Y)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { ghost, LocalPlayer.Character :: Instance }
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 400, params)
		if hit then
			return hit.Position
		end
		-- No hit: intersect the plot's top plane
		local top = plot.Position.Y + plot.Size.Y / 2
		if math.abs(ray.Direction.Y) < 1e-4 then
			return nil
		end
		local t = (top - ray.Origin.Y) / ray.Direction.Y
		return if t > 0 then ray.Origin + ray.Direction * t else nil
	end

	aimPointRef = aimPoint
	local function update()
		local point = if held then held else aimPoint()
		if not point then
			return
		end
		point += nudge
		local localPoint = plot.CFrame:PointToObjectSpace(point)
		local x, z, r = Placement.snap(localPoint.X, localPoint.Z, rotation)
		local zones = Placement.zones(options.tier, plot.Size.X, plot.Size.Z)
		local interior = zones.Interior.rect
		local zone = if x >= interior.minX
				and x <= interior.maxX
				and z >= interior.minZ
				and z <= interior.maxZ
			then "Interior"
			else "Garden"
		local why = Placement.check({
			pieces = options.pieces,
			candidate = { Id = options.id, Zone = zone, X = x, Z = z, R = r },
			ignore = options.moveIndex,
			tier = options.tier,
			plotX = plot.Size.X,
			plotZ = plot.Size.Z,
			owned = true,
		})
		current = { zone = zone, x = x, z = z, r = r, ok = why == nil }
		local lift = plot.Size.Y / 2 + (if zone == "Interior" then 0.4 else 0) + def.size.Y / 2
		ghost.CFrame = plot.CFrame * CFrame.new(x, lift, z) * CFrame.Angles(0, math.rad(r), 0)
		ghost.Color = if why then Color3.fromRGB(255, 80, 80) else Color3.fromRGB(90, 230, 120)
		status.Text = Text.format("Ui.PlacementMode.Deg", {
			value = if options.moveIndex then "Moving" else "Placing",
			displayName = def.displayName,
			zone = zone,
			r = r,
			value2 = if why then `Can't place: {why}.` else "Click or press Place.",
		})
	end

	table.insert(connections, RunService.RenderStepped:Connect(update))
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input, processed)
			if processed then
				return
			end
			if input.KeyCode == Enum.KeyCode.R then
				rotate()
			elseif input.KeyCode == Enum.KeyCode.Escape then
				stop()
			elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
				commit()
			end
		end)
	)
	active = { stop = stop }
	return nil
end

return PlacementMode
