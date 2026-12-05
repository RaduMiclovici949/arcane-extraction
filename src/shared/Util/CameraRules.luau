--!strict
-- 0.49 CH00 D49-01: framing the camera after an arrival. When the server
-- moves a character far in one step (prologue entry, Tavern return, any
-- server teleport) or the camera is handed back from a scripted view (main
-- menu showcase), Roblox keeps the old camera direction, so a new wizard can
-- arrive looking at a wall with the goal behind the camera. The client puts
-- the camera behind the character, looking the way the character faces.
-- Pure rules; CameraController applies them.

local CameraRules = {}

CameraRules.ArrivalJump = 40 -- studs in one frame; walking, brooms and dashes stay far below this
CameraRules.MinDistance = 8
CameraRules.MaxDistance = 20
CameraRules.Pitch = math.rad(18) -- look slightly down at the character
CameraRules.FocusHeight = 1.5

-- true when the character moved far enough in one frame to count as an arrival
function CameraRules.isArrival(previous: Vector3?, current: Vector3): boolean
	if previous == nil then
		return false
	end
	local delta = current - previous
	if delta.X ~= delta.X or delta.Y ~= delta.Y or delta.Z ~= delta.Z then
		return false
	end
	return delta.Magnitude >= CameraRules.ArrivalJump
end

-- the camera CFrame behind a root, keeping the player's zoom within bounds
function CameraRules.behind(root: CFrame, distance: number): CFrame
	local d = math.clamp(
		if distance == distance then distance else CameraRules.MaxDistance,
		CameraRules.MinDistance,
		CameraRules.MaxDistance
	)
	local look = root.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, -1)
	else
		flat = flat.Unit
	end
	local focus = root.Position + Vector3.new(0, CameraRules.FocusHeight, 0)
	local eye = focus - flat * (d * math.cos(CameraRules.Pitch)) + Vector3.new(0, d * math.sin(CameraRules.Pitch), 0)
	return CFrame.lookAt(eye, focus)
end

return CameraRules
