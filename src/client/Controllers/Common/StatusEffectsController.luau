--!strict
-- Client-side parts of status effects and forces on YOUR character
-- (characters are client-simulated, so the server asks; it still decides).
--   ApplyImpulse  : knockback / pull, a short push on your character
--   FeatherFall   : your fall speed is capped while you have the status
--   NightEyes     : containers glow through walls while you have it (any range;
--                   0.47 G02 / FA-0.47-13 Long Scan: only within its scanRadius)
--   Mark          : characters you marked (Shadow Bolt) get a marker above them
-- Statuses come from the server's Humanoid "Status" / "MarkedBy" attributes.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local MapTags = require(Shared.Util.MapTags)
local Spells = require(Shared.Config.Spells)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MasteryRules = require(Shared.Util.MasteryRules)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local StatusEffectsController = {}

local PUSH_SECONDS = 0.2
local FEATHER_FALL_SPEED = -12 -- studs/s
local MARK_NAME = "SpellMark"

-- Night Eyes glow range: unlimited, or the equipped mastery choice's limit.
local function nightEyesRange(): number
	if not FeatureFlags.isEnabled("SpellMastery047") then
		return math.huge
	end
	local choiceId = MasteryRules.decode(LocalPlayer:GetAttribute(MasteryRules.AttributeName) :: string?).NightEyes
	local spell = MasteryRules.effective(Spells.NightEyes, choiceId, false)
	return spell.scanRadius or math.huge
end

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

-- Container glow: every container with Night Eyes, or those within the
-- "ContainerSense" radius (Cat's Eye Ring, a gear attribute from the server).
local glows: { [Instance]: Highlight } = {}
local function updateGlows(radius: number?)
	local root = myRoot()
	local monocle = LocalPlayer:GetAttribute("Monocle") == true
	for _, container in CollectionService:GetTagged(MapTags.Container) do
		local rarity = container:GetAttribute("TopRarity")
		local mine = container:GetAttribute("OwnerUserId") == LocalPlayer.UserId -- your treasure stash
		local near = mine
			or (monocle and typeof(rarity) == "string")
			or (
				radius ~= nil
				and root ~= nil
				and container:IsA("BasePart")
				and (radius == math.huge or (container.Position - root.Position).Magnitude <= radius)
			)
		local glow = glows[container]
		if glow and monocle and typeof(rarity) == "string" then
			glow.FillColor = Ui.rarityColor(rarity, glow.FillColor)
		end
		if near and not glow then
			local new = Instance.new("Highlight")
			new.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			new.FillColor = Color3.fromRGB(150, 255, 150)
			new.FillTransparency = 0.6
			new.OutlineTransparency = 0.2
			new.Adornee = container
			new.Parent = container
			glows[container] = new
		elseif not near and glow then
			glow:Destroy()
			glows[container] = nil
		end
	end
	-- 0.46 M10.17: your treasure-map clue marks glow for you only
	for _, clue in CollectionService:GetTagged("TreasureClue") do
		if clue:GetAttribute("OwnerUserId") == LocalPlayer.UserId and not glows[clue] then
			local new = Instance.new("Highlight")
			new.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			new.FillColor = Color3.fromRGB(255, 220, 120)
			new.FillTransparency = 0.5
			new.Adornee = clue
			new.Parent = clue
			glows[clue] = new
		end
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
			local sense = LocalPlayer:GetAttribute("ContainerSense")
			updateGlows(
				if hasStatus(humanoid, "NightEyes")
					then nightEyesRange()
					elseif typeof(sense) == "number" then sense
					else nil
			)
			updateMarks()
		end
	end)
end

return StatusEffectsController
