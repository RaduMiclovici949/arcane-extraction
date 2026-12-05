--!strict
-- Broom flight on the client. The server decides IF we fly ("Flying"
-- attribute) and how fast ("BroomSpeed"); this file only moves the
-- character, like walking does.
-- 0.47 E special loot: a broom ITEM flown from the bag also sets "BroomAccel"
-- and "BroomTurn" (multipliers, BroomService): velocity then eases toward the
-- wanted one at Brooms.ItemHandling.accelRate x BroomAccel per second and the
-- facing turns at Brooms.ItemHandling.turnResponsiveness x BroomTurn. Without
-- them (owned brooms) flight stays as it was: instant velocity, fixed turn.
--
-- Controls: V = summon / dismiss (on-screen button on touch).
-- Steering follows the camera so it works with a thumbstick: move forward
-- and you fly where the camera looks. Space climbs, LeftControl drops.
-- 0.48 Access (WP09, Access048; PX06-18): touch gets Climb / Descend hold
-- buttons, shown only in flight (AccessController sets the Flight context,
-- which also hides the ground-only actions). Same vertical input as Space /
-- LeftControl; the server still decides IF we fly.

local TouchActions = require(script.Parent.Parent.Parent.Util.TouchActions)
local MoveInput = require(script.Parent.Parent.Parent.Util.MoveInput)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Brooms = require(Shared.Config.Brooms)
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)

local LocalPlayer = Players.LocalPlayer
local PITCH_DEADZONE = math.rad(30) -- [DEFAULT] (0.49 autonomous design): camera tilt that still flies level

local BroomController = {}

local RequestBroom = Net.get("RequestBroom")

type Flight = {
	attachment: Attachment,
	velocity: LinearVelocity,
	align: AlignOrientation,
	humanoid: Humanoid,
}

local flight: Flight? = nil
local touchVertical = 0 -- 0.48 Access: Climb (+1) / Descend (-1) buttons held

-- Raw move input, camera-relative (-Z = forward), from Roblox's control
-- module. In Studio, a "DebugMoveVector" Player attribute overrides it so
-- automated tests can steer (the control module can't be driven by tests).
-- 0.49 F1: Util/MoveInput (works without a PlayerModule).
local function getMoveVector(): Vector3
	return MoveInput.vector()
end

local function stopFlight()
	local current = flight
	if not current then
		return
	end
	flight = nil
	current.velocity:Destroy()
	current.align:Destroy()
	current.attachment:Destroy()
	if current.humanoid.Parent then
		current.humanoid.PlatformStand = false
		current.humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
end

local function startFlight()
	if flight then
		return
	end
	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "BroomAttachment"
	attachment.Parent = root

	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	velocity.MaxForce = math.huge
	velocity.VectorVelocity = Vector3.zero
	velocity.Parent = root

	local align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.MaxTorque = math.huge
	align.Responsiveness = Brooms.ItemHandling.turnResponsiveness
	align.CFrame = root.CFrame
	align.Parent = root

	humanoid.PlatformStand = true
	flight = { attachment = attachment, velocity = velocity, align = align, humanoid = humanoid }
end

local function steer(dt: number)
	local current = flight
	if not current then
		return
	end
	local accel = LocalPlayer:GetAttribute("BroomAccel")
	local turn = LocalPlayer:GetAttribute("BroomTurn")
	current.align.Responsiveness = Brooms.ItemHandling.turnResponsiveness
		* (if typeof(turn) == "number" then math.clamp(turn, 0.5, 1.5) else 1)
	local camera = workspace.CurrentCamera
	local speed = (LocalPlayer:GetAttribute("BroomSpeed") :: number?) or 40
	local look = camera.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	flatLook = if flatLook.Magnitude > 0.01 then flatLook.Unit else Vector3.new(0, 0, -1)

	-- Camera-relative input turned into a world direction: pushing forward
	-- flies where the camera looks, pitch included (touch players climb/dive
	-- by tilting the camera).
	local input = getMoveVector()
	-- 0.49 F1: steer on the camera's heading; the camera's own tilt (it
	-- looks down at the wizard by default) no longer dives the broom. Only a
	-- deliberate look beyond PITCH_DEADZONE climbs or dives, plus Space/Ctrl.
	local heading = CFrame.lookAt(Vector3.zero, flatLook)
	local direction = heading:VectorToWorldSpace(input)
	if direction.Magnitude > 1 then
		direction = direction.Unit
	end
	local pitch = math.asin(math.clamp(look.Y, -1, 1))
	local forward = math.max(0, -input.Z)
	if math.abs(pitch) > PITCH_DEADZONE and forward > 0 then
		local beyond = (math.abs(pitch) - PITCH_DEADZONE) / (math.pi / 2 - PITCH_DEADZONE)
		direction += Vector3.new(0, math.sign(pitch) * math.clamp(beyond * 2, 0, 1) * forward, 0)
		if direction.Magnitude > 1 then
			direction = direction.Unit
		end
	end
	local move = Vector3.new(direction.X, 0, direction.Z)
	local vertical = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
		vertical += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
		vertical -= 1
	end
	vertical = math.clamp(vertical + touchVertical, -1, 1)

	local velocity = direction * speed + Vector3.new(0, vertical * speed * Brooms.VerticalSpeed, 0)
	local root = current.attachment.Parent :: BasePart
	if root.Position.Y >= Brooms.MaxAltitude and velocity.Y > 0 then
		velocity = Vector3.new(velocity.X, 0, velocity.Z)
	end
	if typeof(accel) == "number" then
		-- ease toward the wanted velocity (frame-rate independent)
		local rate = Brooms.ItemHandling.accelRate * math.clamp(accel, 0.5, 1.5)
		velocity = current.velocity.VectorVelocity:Lerp(velocity, 1 - math.exp(-rate * dt))
	end
	current.velocity.VectorVelocity = velocity

	-- Face the travel direction (or the camera when hovering)
	local faceDir = if move.Magnitude > 0.1 then Vector3.new(move.X, 0, move.Z).Unit else flatLook
	current.align.CFrame = CFrame.lookAt(Vector3.zero, faceDir)
end

function BroomController:Start()
	TouchActions.bind("ToggleBroom", "Broom", 20, function(_, state)
		if state == Enum.UserInputState.Begin then
			RequestBroom:FireServer(not LocalPlayer:GetAttribute("Flying"))
		end
		return Enum.ContextActionResult.Pass
	end, Enum.KeyCode.V)

	if FeatureFlags.isEnabled("Access048") and TouchActions.enabled() then
		local function hold(direction: number)
			return function(_: string, state: Enum.UserInputState): Enum.ContextActionResult?
				if state == Enum.UserInputState.Begin then
					touchVertical = direction
				elseif touchVertical == direction then
					touchVertical = 0 -- End or Cancel (interruption) stops climbing
				end
				return Enum.ContextActionResult.Pass
			end
		end
		TouchActions.bind("BroomUp", Text.get("Access.Control.BroomUp"), 21, hold(1))
		TouchActions.bind("BroomDown", Text.get("Access.Control.BroomDown"), 22, hold(-1))
	end

	LocalPlayer:GetAttributeChangedSignal("Flying"):Connect(function()
		if LocalPlayer:GetAttribute("Flying") then
			startFlight()
		else
			touchVertical = 0
			stopFlight()
		end
	end)
	LocalPlayer.CharacterAdded:Connect(function()
		flight = nil -- old character is gone; constraints went with it
	end)

	RunService.RenderStepped:Connect(steer)
end

return BroomController
