--!strict
-- Flying your Owl Familiar (display + control only). The server spawns the
-- owl ("Owl_<yourUserId>" in workspace.SpellObjects), gives your client
-- network ownership, roots your character, leashes the owl and removes it
-- when the spell ends. This file moves the camera to the owl and steers it
-- with the normal move controls (like the broom): forward flies where the
-- camera looks; Space climbs, LeftControl drops.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Spells = require(ReplicatedStorage:WaitForChild("Shared").Config.Spells)

local LocalPlayer = Players.LocalPlayer

local OwlController = {}

local OWL_SPEED = Spells.OwlFamiliar.speed or 40

local controls: any = nil
local owl: BasePart? = nil
local velocity: LinearVelocity? = nil

local function moveVector(): Vector3
	if RunService:IsStudio() then
		local debugMove = LocalPlayer:GetAttribute("DebugMoveVector")
		if typeof(debugMove) == "Vector3" then
			return debugMove
		end
	end
	return if controls then controls:GetMoveVector() else Vector3.zero
end

local function release()
	owl = nil
	if velocity then
		velocity:Destroy()
		velocity = nil
	end
	local camera = workspace.CurrentCamera
	local humanoid = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
end

local function take(part: BasePart)
	owl = part
	local attachment = Instance.new("Attachment")
	attachment.Parent = part
	local force = Instance.new("LinearVelocity")
	force.Attachment0 = attachment
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.MaxForce = math.huge
	force.VectorVelocity = Vector3.zero
	force.Parent = part
	velocity = force
	local camera = workspace.CurrentCamera
	camera.CameraSubject = part
	part.AncestryChanged:Connect(function()
		if not part:IsDescendantOf(workspace) and owl == part then
			release()
		end
	end)
end

function OwlController:Start()
	task.spawn(function()
		local playerModule = LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 10)
		if playerModule then
			controls = (require(playerModule :: ModuleScript) :: any):GetControls()
		end
	end)

	local myName = `Owl_{LocalPlayer.UserId}`
	workspace.DescendantAdded:Connect(function(descendant)
		if descendant.Name == myName and descendant:IsA("BasePart") then
			take(descendant :: any)
		end
	end)

	RunService.RenderStepped:Connect(function()
		local current = owl
		local force = velocity
		if not current or not force then
			return
		end
		local camera = workspace.CurrentCamera
		local direction = camera.CFrame:VectorToWorldSpace(moveVector())
		if direction.Magnitude > 1 then
			direction = direction.Unit
		end
		local vertical = 0
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
			vertical += 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
			vertical -= 1
		end
		force.VectorVelocity = direction * OWL_SPEED + Vector3.new(0, vertical * OWL_SPEED * 0.6, 0)
	end)
end

return OwlController
