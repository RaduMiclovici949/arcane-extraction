--!strict
-- 0.47A placeholder telegraphs for shaped spells (display only). Draws the
-- same shapes the server hits with (Shared/Util/SpellPatterns): Circle,
-- Ring, Sector, Line, plus animated zone spokes and lanes. A polish pass
-- can swap these parts for real effects without touching game logic.

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SpellPatterns = require(ReplicatedStorage:WaitForChild("Shared").Util.SpellPatterns)

local ShapeFx = {}

local RING_SEGMENTS = 24
local SECTOR_RAYS = 9
local THICK = 0.25

local function part(
	folder: Instance,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	transparency: number,
	life: number
): Part
	local p = Instance.new("Part")
	p.Name = "ShapeFx"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Transparency = transparency
	p.Parent = folder
	Debris:AddItem(p, life)
	return p
end

local function headingCFrame(frame: CFrame, offset: { number }?, angle: number?): CFrame
	local anchor = if offset then Vector3.new(offset[1] or 0, 0, -(offset[2] or 0)) else Vector3.zero
	return frame * CFrame.new(anchor) * CFrame.Angles(0, -math.rad(angle or 0), 0)
end

-- Draws one shape for `life` seconds; returns its parts.
function ShapeFx.draw(
	folder: Instance,
	shape: SpellPatterns.Shape,
	frame: CFrame,
	color: Color3,
	transparency: number,
	life: number
): { BasePart }
	local parts: { BasePart } = {}
	local lift = CFrame.new(0, 0.2, 0)
	local kind = shape.shape
	if kind == "Circle" then
		local r = shape.radius or 1
		local origin = headingCFrame(frame, shape.offset, 0) * lift
		local disc = part(
			folder,
			Vector3.new(THICK, r * 2, r * 2),
			origin * CFrame.Angles(0, 0, math.rad(90)),
			color,
			transparency,
			life
		)
		disc.Shape = Enum.PartType.Cylinder
		table.insert(parts, disc)
	elseif kind == "Ring" then
		local inner, outer = shape.inner or 0, shape.radius or 1
		local mid, band = (inner + outer) / 2, outer - inner
		local origin = headingCFrame(frame, shape.offset, 0) * lift
		local arc = 2 * math.pi * mid / RING_SEGMENTS
		for i = 0, RING_SEGMENTS - 1 do
			local a = i * (2 * math.pi / RING_SEGMENTS)
			local cf = origin * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -mid)
			table.insert(parts, part(folder, Vector3.new(arc * 1.05, THICK, band), cf, color, transparency, life))
		end
	elseif kind == "Sector" then
		local r, width = shape.radius or 1, shape.width or 90
		local origin = headingCFrame(frame, shape.offset, shape.angle) * lift
		local spacing = math.max(0.6, (2 * math.pi * r * width / 360) / SECTOR_RAYS)
		for i = 0, SECTOR_RAYS - 1 do
			local a = math.rad(-width / 2 + width * (i + 0.5) / SECTOR_RAYS)
			local cf = origin * CFrame.Angles(0, -a, 0) * CFrame.new(0, 0, -r / 2)
			table.insert(parts, part(folder, Vector3.new(spacing, THICK, r), cf, color, transparency, life))
		end
	elseif kind == "Line" then
		local length, width = shape.length or 1, shape.width or 1
		local origin = headingCFrame(frame, shape.offset, shape.angle) * lift
		table.insert(
			parts,
			part(
				folder,
				Vector3.new(width, THICK, length),
				origin * CFrame.new(0, 0, -length / 2),
				color,
				transparency,
				life
			)
		)
	end
	return parts
end

-- Area pattern: each strike's telegraph from now until it lands, then a flash.
function ShapeFx.pattern(folder: Instance, frame: CFrame, strikes: { any }, color: Color3)
	for _, strike in strikes do
		local at = math.max(0.25, tonumber(strike.at) or 0)
		ShapeFx.draw(folder, strike, frame, color, 0.65, at)
		task.delay(at, function()
			for _, p in ShapeFx.draw(folder, strike, frame, color, 0.2, 0.3) do
				p.Size += Vector3.new(0, 0.6, 0)
			end
		end)
	end
end

-- Shaped zone: a warning outline for `delay`, then the live shape; spokes
-- and lanes animate exactly like the server's ticks.
function ShapeFx.zone(folder: Instance, data: { [string]: any }, color: Color3)
	local frame = data.frame :: CFrame
	local delay = tonumber(data.delay) or 0
	local duration = tonumber(data.duration) or 1
	local radius = tonumber(data.radius) or 1
	local outline: SpellPatterns.Shape = { shape = "Ring", inner = math.max(0, radius - 0.6), radius = radius }
	ShapeFx.draw(folder, outline, frame, color, 0.5, delay + duration)
	if data.inner then
		ShapeFx.draw(
			folder,
			{ shape = "Ring", inner = tonumber(data.inner) or 0, radius = radius },
			frame,
			color,
			0.7,
			delay + duration
		)
	end
	if not data.spokes and not data.lanes then
		return
	end
	local started = os.clock()
	local live: { BasePart } = {}
	local connection: RBXScriptConnection
	local lastLaneTick = -1
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - started - delay
		if t >= duration then
			connection:Disconnect()
			for _, p in live do
				p:Destroy()
			end
			return
		end
		local shapes: { SpellPatterns.Shape }? = nil
		if data.spokes then
			shapes = SpellPatterns.spokes(data.spokes, math.max(0, t), duration)
		elseif data.lanes then
			local tick = math.max(0, math.floor(t))
			if tick ~= lastLaneTick then
				lastLaneTick = tick
				shapes = SpellPatterns.lanes(data.lanes, tick)
			end
		end
		if shapes then
			for _, p in live do
				p:Destroy()
			end
			live = {}
			for _, shape in shapes do
				for _, p in ShapeFx.draw(folder, shape, frame, color, if t < 0 then 0.75 else 0.35, duration + delay) do
					table.insert(live, p)
				end
			end
		end
	end)
end

return ShapeFx
