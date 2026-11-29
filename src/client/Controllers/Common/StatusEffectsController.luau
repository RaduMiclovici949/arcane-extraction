--!strict
-- Client-side parts of status effects and forces on YOUR character
-- (characters are client-simulated, so the server asks; it still decides).
--   ApplyImpulse  : knockback / pull, a short push on your character
--   FeatherFall   : your fall speed is capped while you have the status
--   NightEyes     : containers glow through walls while you have it
--   Mark          : characters you marked (Shadow Bolt) get a marker above them
-- Statuses come from the server's Humanoid "Status" / "MarkedBy" attributes.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local MapTags = require(Shared.Util.MapTags)

local LocalPlayer = Players.LocalPlayer

local StatusEffectsController = {}

local PUSH_SECONDS = 0.2
local FEATHER_FALL_SPEED = -12 -- studs/s
local MARK_NAME = "SpellMark"

local function myRoot(): BasePart?
	local character = LocalPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function hasStatus(humanoid: Humanoid?, id: string): boolean
	local raw = humanoid and humanoid:GetAttribute("Status")
	return typeof(raw) == "string" and table.find(string.split(raw, ","), id) ~= nil
end

local function myHumanoid(): Humanoid?
	local character = LocalPlayer.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- A short forced velocity (the Humanoid would cancel a plain velocity change).
local function push(velocity: Vector3)
	local root = myRoot()
	if not root then
		return
	end
	local attachment = root:FindFirstChild("PushAttachment") :: Attachment?
	if not attachment then
		local new = Instance.new("Attachment")
		new.Name = "PushAttachment"
		new.Parent = root
		attachment = new
	end
	local existing = root:FindFirstChild("SpellPush")
	if existing then
		existing:Destroy()
	end
	local force = Instance.new("LinearVelocity")
	force.Name = "SpellPush"
	force.Attachment0 = attachment
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.MaxForce = 60000
	force.VectorVelocity = velocity
	force.Parent = root
	task.delay(PUSH_SECONDS, function()
		if force.Parent then
			force:Destroy()
		end
	end)
end

-- Night Eyes: one Highlight per container while active
local glows: { Highlight } = {}
local function setNightEyes(on: boolean)
	if on and #glows == 0 then
		for _, container in CollectionService:GetTagged(MapTags.Container) do
			local glow = Instance.new("Highlight")
			glow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			glow.FillColor = Color3.fromRGB(150, 255, 150)
			glow.FillTransparency = 0.6
			glow.OutlineTransparency = 0.2
			glow.Adornee = container
			glow.Parent = container
			table.insert(glows, glow)
		end
	elseif not on and #glows > 0 then
		for _, glow in glows do
			glow:Destroy()
		end
		table.clear(glows)
	end
end

-- Marks: a floating marker above every humanoid we marked
local function updateMarks()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local head = character and character:FindFirstChild("Head") :: BasePart?
		if humanoid and head then
			local marked = humanoid:GetAttribute("MarkedBy") == LocalPlayer.UserId
			local marker = head:FindFirstChild(MARK_NAME)
			if marked and not marker then
				local gui = Instance.new("BillboardGui")
				gui.Name = MARK_NAME
				gui.Size = UDim2.fromOffset(40, 40)
				gui.StudsOffset = Vector3.new(0, 3, 0)
				gui.AlwaysOnTop = true
				local label = Instance.new("TextLabel")
				label.Size = UDim2.fromScale(1, 1)
				label.BackgroundTransparency = 1
				label.Text = "◆"
				label.TextScaled = true
				label.TextColor3 = Color3.fromRGB(190, 90, 255)
				label.Parent = gui
				gui.Parent = head
			elseif not marked and marker then
				marker:Destroy()
			end
		end
	end
end

function StatusEffectsController:Start()
	Net.get("ApplyImpulse").OnClientEvent:Connect(function(velocity: Vector3)
		if typeof(velocity) == "Vector3" then
			push(velocity)
		end
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		local humanoid = myHumanoid()
		local root = myRoot()
		if root and hasStatus(humanoid, "FeatherFall") then
			local v = root.AssemblyLinearVelocity
			if v.Y < FEATHER_FALL_SPEED then
				root.AssemblyLinearVelocity = Vector3.new(v.X, FEATHER_FALL_SPEED, v.Z)
			end
		end
		elapsed += dt
		if elapsed >= 0.25 then
			elapsed = 0
			setNightEyes(hasStatus(humanoid, "NightEyes"))
			updateMarks()
		end
	end)
end

return StatusEffectsController
