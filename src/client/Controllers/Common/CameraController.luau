--!strict
-- Camera settings (0.46 WP16, FDL R12.8, IP.5). Third-person Roblox camera
-- with the saved distance (applied on spawn and when changed; the player
-- can still zoom with the wheel / pinch afterwards) and an optional
-- over-the-shoulder offset (Humanoid.CameraOffset, sideways only).

local Players = game:GetService("Players")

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
end

return CameraController
