--!strict
-- 0.48 WP05 local prop motion (World048). A moving decoration is a local,
-- non-colliding copy parented to the camera; the real part only hides locally
-- (LocalTransparencyModifier) while the copy moves, so nothing the server
-- owns ever moves, resizes or changes collision. Used by
-- WorldReactionController and WorldAmbienceController.

local TweenService = game:GetService("TweenService")

local WorldProps = {}

local busy: { [BasePart]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- The goal of a vignette motion (Config/WorldMoments048 `motion`).
function WorldProps.goal(part: BasePart, motion: string): CFrame?
	if motion == "Slide" then
		return part.CFrame * CFrame.new(1.2, 0, 0)
	elseif motion == "Sway" then
		return part.CFrame * CFrame.Angles(0, 0, math.rad(12))
	elseif motion == "Spin" then
		return part.CFrame * CFrame.Angles(0, math.rad(170), 0)
	elseif motion == "Bob" then
		return part.CFrame * CFrame.new(0, 0.8, 0)
	elseif motion == "Shake" then
		return part.CFrame * CFrame.new(0.25, 0, 0) * CFrame.Angles(0, 0, math.rad(5))
	end
	return nil -- "Glow": no movement
end

-- Moves a local copy of `part` to `goal` and back over `seconds`.
function WorldProps.ghostMove(part: BasePart, goal: CFrame, seconds: number)
	if busy[part] then
		return
	end
	busy[part] = true
	local ghost = Instance.new("Part")
	ghost.Name = "WorldGhost"
	ghost.Anchored, ghost.CanCollide, ghost.CanQuery, ghost.CanTouch = true, false, false, false
	ghost.CastShadow = false
	ghost.Size, ghost.Color, ghost.Material, ghost.CFrame = part.Size, part.Color, part.Material, part.CFrame
	if part:IsA("Part") then
		ghost.Shape = part.Shape
	end
	ghost.Parent = workspace.CurrentCamera
	part.LocalTransparencyModifier = 1
	local half = seconds / 2
	TweenService:Create(ghost, TweenInfo.new(half, Enum.EasingStyle.Sine), { CFrame = goal }):Play()
	task.delay(half, function()
		TweenService:Create(ghost, TweenInfo.new(half, Enum.EasingStyle.Sine), { CFrame = part.CFrame }):Play()
	end)
	task.delay(seconds, function()
		ghost:Destroy()
		part.LocalTransparencyModifier = 0
		busy[part] = nil
	end)
end

-- A brief local glow on `part`.
function WorldProps.glow(part: BasePart, color: Color3, seconds: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Name = "WorldGlow"
	light.Color, light.Range, light.Brightness = color, 10, brightness
	light.Parent = part
	task.delay(seconds, function()
		light:Destroy()
	end)
end

return WorldProps
