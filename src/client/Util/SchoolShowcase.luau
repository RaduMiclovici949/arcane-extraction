--!strict
-- 0.48 founder amendment (Entry048): the reusable school demonstration area
-- of School Selection (and any later screen that presents a school).
--   local showcase = SchoolShowcase.new(parent, size, position)
--   showcase.show("Fire")   -- or nil for the idle state
-- Placeholder effect: an orb in the school's colour (its starter spell's
-- colour, Config/Spells) with orbiting motes that move in the school's
-- rhythm. The animated spell showcases are 0.5; they replace the inside of
-- show() and keep this interface. Display only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SchoolStudy = require(Shared.Util.SchoolStudy)
local Spells = require(Shared.Config.Spells)

local SchoolShowcase = {}

export type Showcase = {
	frame: ViewportFrame,
	show: (schoolId: string?) -> (),
	destroy: () -> (),
}

-- How each school moves (placeholder rhythm): orbit speed, bob, mote count.
local MOTION: { [string]: { speed: number, bob: number, motes: number } } = {
	Fire = { speed = 2.4, bob = 0.6, motes = 7 },
	Frost = { speed = 0.8, bob = 0.2, motes = 5 },
	Storm = { speed = 4, bob = 1, motes = 9 },
	Arcane = { speed = 1.6, bob = 0.4, motes = 6 },
	Shadow = { speed = 1.1, bob = 0.8, motes = 4 },
	Earth = { speed = 0.6, bob = 0.1, motes = 5 },
	Light = { speed = 1.3, bob = 0.5, motes = 8 },
}

local IDLE = Color3.fromRGB(170, 170, 190)

local function colorOf(schoolId: string?): Color3
	local school = if schoolId then SchoolStudy.school(schoolId) else nil
	local spell = school and (Spells :: any)[school.starter]
	return if spell and typeof(spell.color) == "Color3" then spell.color else IDLE
end

local function ball(parent: Instance, size: number, color: Color3, transparency: number): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Anchored = true
	p.CanCollide = false
	p.Size = Vector3.one * size
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Transparency = transparency
	p.Parent = parent
	return p
end

function SchoolShowcase.new(parent: Instance, size: UDim2, position: UDim2): Showcase
	local frame = Instance.new("ViewportFrame")
	frame.Name = "SchoolShowcase"
	frame.Size = size
	frame.Position = position
	frame.BackgroundColor3 = Color3.fromRGB(20, 18, 32)
	frame.BorderSizePixel = 0
	frame.Ambient = Color3.fromRGB(200, 200, 210)
	frame.LightColor = Color3.new(1, 1, 1)
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame

	local camera = Instance.new("Camera")
	camera.FieldOfView = 45
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 1.5, -11), Vector3.zero)
	camera.Parent = frame
	frame.CurrentCamera = camera

	local scene = Instance.new("Model")
	scene.Parent = frame
	local core: Part? = nil
	local halo: Part? = nil
	local motes: { Part } = {}
	local motion = { speed = 0.5, bob = 0.2, motes = 0 }
	local t = 0

	local showcase = {} :: Showcase
	showcase.frame = frame

	showcase.show = function(schoolId: string?)
		scene:ClearAllChildren()
		table.clear(motes)
		local color = colorOf(schoolId)
		motion = (schoolId and MOTION[schoolId]) or { speed = 0.5, bob = 0.2, motes = 3 }
		core = ball(scene, 2.4, color, 0)
		halo = ball(scene, 4, color, 0.8)
		for _ = 1, motion.motes do
			table.insert(motes, ball(scene, 0.45, color, 0.1))
		end
	end

	showcase.destroy = function()
		frame:Destroy()
	end

	local connection = RunService.RenderStepped:Connect(function(dt: number)
		t += dt
		local bob = math.sin(t * 2) * motion.bob
		if core then
			core.CFrame = CFrame.new(0, bob, 0)
		end
		if halo then
			local pulse = 4 + math.sin(t * 3) * 0.4
			halo.Size = Vector3.one * pulse
			halo.CFrame = CFrame.new(0, bob, 0)
		end
		for index, mote in motes do
			local a = t * motion.speed + index * (2 * math.pi / #motes)
			local r = 3 + math.sin(t + index) * 0.4
			mote.CFrame = CFrame.new(math.cos(a) * r, bob + math.sin(a * 2) * 0.6, math.sin(a) * r)
		end
	end)
	frame.Destroying:Connect(function()
		connection:Disconnect()
	end)

	showcase.show(nil)
	return showcase
end

return SchoolShowcase
