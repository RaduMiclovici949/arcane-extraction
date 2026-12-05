--!strict
-- 0.49 CH01 FA-0.49-02 F1: the player's move input, for anything that moves
-- without walking (broom, owl) and for freezing movement under a menu.
--
-- Before 0.49 the broom and the owl read Roblox's PlayerModule controls
-- (PlayerScripts.PlayerModule:GetControls():GetMoveVector()). Current Roblox
-- runs the default controls without a PlayerModule in PlayerScripts, so
-- that lookup found nothing: the broom flew only up and down (Space / Ctrl
-- are read directly) and every horizontal input was zero.
--
-- Now: the PlayerModule controls when they exist; otherwise the character's
-- Humanoid.MoveDirection (set by the default controls for keyboard,
-- thumbstick, gamepad and touch alike), turned back into camera-relative
-- input (-Z = forward) so callers can still add the camera pitch.

-- Services are looked up on use, so the pure fromWorld can be unit-tested.
local function localPlayer(): Player
	return game:GetService("Players").LocalPlayer
end

local MoveInput = {}

local controls: any = nil
local looked = false

-- The PlayerModule controls if this place has them (never waits long).
function MoveInput.controls(): any?
	if controls or looked then
		return controls
	end
	looked = true
	local scripts = localPlayer():FindFirstChild("PlayerScripts")
	local module = scripts and scripts:FindFirstChild("PlayerModule")
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(function()
			return (require(module) :: any):GetControls()
		end)
		controls = if ok then result else nil
	end
	return controls
end

-- World move direction (flat) -> camera-relative input (-Z forward).
function MoveInput.fromWorld(moveDirection: Vector3, cameraLook: Vector3): Vector3
	local flat = Vector3.new(moveDirection.X, 0, moveDirection.Z)
	if flat.Magnitude < 1e-3 then
		return Vector3.zero
	end
	local look = Vector3.new(cameraLook.X, 0, cameraLook.Z)
	look = if look.Magnitude > 1e-3 then look.Unit else Vector3.new(0, 0, -1)
	local right = Vector3.new(-look.Z, 0, look.X) -- look x up
	local magnitude = math.min(flat.Magnitude, 1)
	local unit = flat.Unit * magnitude
	return Vector3.new(unit:Dot(right), 0, -unit:Dot(look))
end

-- Camera-relative move input (-Z = forward), magnitude <= 1.
function MoveInput.vector(): Vector3
	local LocalPlayer = localPlayer()
	if game:GetService("RunService"):IsStudio() then
		local debugMove = LocalPlayer:GetAttribute("DebugMoveVector")
		if typeof(debugMove) == "Vector3" then
			return debugMove
		end
	end
	local module = MoveInput.controls()
	if module then
		local ok, vector = pcall(function()
			return module:GetMoveVector()
		end)
		if ok and typeof(vector) == "Vector3" then
			return vector
		end
	end
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local camera = workspace.CurrentCamera
	if not humanoid or not camera then
		return Vector3.zero
	end
	return MoveInput.fromWorld(humanoid.MoveDirection, camera.CFrame.LookVector)
end

-- Freeze / restore walking input (menus, cinematics).
local FREEZE = "MoveInputFreeze"
function MoveInput.setEnabled(enabled: boolean)
	local module = MoveInput.controls()
	if module then
		pcall(function()
			if enabled then
				module:Enable()
			else
				module:Disable()
			end
		end)
		return
	end
	local ContextActionService = game:GetService("ContextActionService")
	if enabled then
		ContextActionService:UnbindAction(FREEZE)
	else
		ContextActionService:BindActionAtPriority(FREEZE, function()
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value + 100, table.unpack(Enum.PlayerActions:GetEnumItems()))
	end
end

return MoveInput
