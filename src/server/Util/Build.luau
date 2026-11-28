--!strict
-- Tiny helpers for the placeholder builders (TestMapService,
-- TavernBuilderService, NeighborhoodBuilderService): anchored parts and
-- floating name signs. Real places are built by hand in Studio; this only
-- keeps the generated placeholders consistent.

local Build = {}

function Build.part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

export type SignOptions = {
	width: number?, -- pixels (default 220)
	height: number?, -- pixels (default 46)
	maxDistance: number?, -- studs (default 90)
	alwaysOnTop: boolean?, -- visible through walls (default false)
}

-- A floating label above a part.
function Build.sign(adornee: BasePart, text: string, color: Color3, options: SignOptions?)
	local o: SignOptions = options or {}
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(o.width or 220, o.height or 46)
	gui.StudsOffset = Vector3.new(0, adornee.Size.Y / 2 + 3.5, 0)
	gui.MaxDistance = o.maxDistance or 90
	gui.AlwaysOnTop = o.alwaysOnTop == true
	gui.Parent = adornee
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.Text = text
	label.Parent = gui
end

return Build
