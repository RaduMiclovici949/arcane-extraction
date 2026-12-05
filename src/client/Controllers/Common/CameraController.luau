--!strict
-- Camera settings (0.46 WP16, FDL R12.8, IP.5). Third-person Roblox camera
-- with the saved distance (applied on spawn and when changed; the player
-- can still zoom with the wheel / pinch afterwards) and an optional
-- over-the-shoulder offset (Humanoid.CameraOffset, sideways only).
-- 0.49 D49-01: frames the camera behind the character after an arrival
-- (Shared/Util/CameraRules).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CameraRules = require(ReplicatedStorage.Shared.Util.CameraRules)

local CameraController = {}

local SettingsController: any
local LocalPlayer = Players.LocalPlayer

function CameraController:Init(registry)
	SettingsController = registry.SettingsController
end

function CameraController:Start()
	local defaultMin = LocalPlayer.CameraMinZoomDistance
	local defaultMax = LocalPlayer.CameraMaxZoomDistance
	local lastDistance: number? = nil
	local function applyDistance(distance: number, force: boolean)
		if not force and distance == lastDistance then
			return
		end
		lastDistance = distance
		-- pin min = max for a moment so the camera snaps to the distance
		LocalPlayer.CameraMaxZoomDistance = math.max(distance, defaultMin)
		LocalPlayer.CameraMinZoomDistance = math.min(distance, LocalPlayer.CameraMaxZoomDistance)
		task.delay(0.2, function()
			LocalPlayer.CameraMinZoomDistance = defaultMin
			LocalPlayer.CameraMaxZoomDistance = math.max(defaultMax, distance)
		end)
	end
	local function applyOffset()
		local character = LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.CameraOffset = Vector3.new(SettingsController:Get("ShoulderOffset") or 0, 0, 0)
		end
	end
	SettingsController:Watch(function(prefs)
		applyDistance(prefs.CameraDistance, false)
		applyOffset()
	end)
	LocalPlayer.CharacterAdded:Connect(function(character)
		character:WaitForChild("Humanoid", 10)
		applyDistance(SettingsController:Get("CameraDistance"), true)
		applyOffset()
	end)

	-- 0.49 D49-01: after an arrival the camera sits behind the character,
	-- looking the way it faces (a server move keeps the old camera direction,
	-- so a new wizard arrived in the prologue facing a wall).
	local function frameBehind()
		local camera = Workspace.CurrentCamera
		local character = LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not (camera and root) or camera.CameraType ~= Enum.CameraType.Custom then
			return
		end
		local distance = (camera.Focus.Position - camera.CFrame.Position).Magnitude
		camera.CFrame = CameraRules.behind(root.CFrame, distance)
	end
	local lastPosition: Vector3? = nil
	RunService:BindToRenderStep("ArrivalFraming", Enum.RenderPriority.Camera.Value + 1, function()
		local character = LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			lastPosition = nil
			return
		end
		local position = root.Position
		if CameraRules.isArrival(lastPosition, position) then
			frameBehind()
		end
		lastPosition = position
	end)
	local watched: Camera? = nil
	local function watchCamera()
		local camera = Workspace.CurrentCamera
		if not camera or camera == watched then
			return
		end
		watched = camera
		camera:GetPropertyChangedSignal("CameraType"):Connect(function()
			if camera.CameraType == Enum.CameraType.Custom then
				task.defer(frameBehind)
			end
		end)
	end
	watchCamera()
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
end

return CameraController
