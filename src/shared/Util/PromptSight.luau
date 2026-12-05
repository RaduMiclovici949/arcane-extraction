--!strict
-- 0.49 CH01 FA-0.49-02 F2: can a player see (and so use) a prompt's part?
--
-- Since 0.1 prompts ignored walls: loot and door prompts showed through
-- them, and a container right behind a wall could be searched from outside
-- without breaking in. Now the client hides a prompt it can't see
-- (PromptSightController) and the server re-checks on trigger
-- (Prompts.inSight), both with this rule, from the player's head. (Roblox's
-- RequiresLineOfSight aims at the part's centre, so it hid markers sunk
-- into the ground; it stays off.)
--
-- A ray that stops ON the prompt's part, or within SLACK studs of its box
-- (a chest lid, a door frame around the door), counts as seeing it.
-- Non-colliding parts (leaves, grass, zones, signs) never block, nor do
-- characters and creatures (anything with a Humanoid).

local SightRules = {}

SightRules.SLACK = 0.6 -- [DEFAULT] (0.49 autonomous design): studs around the part's box
local MAX_PASSES = 4

-- Distance from a world point to a part's box (0 inside).
function SightRules.distanceToBox(point: Vector3, cframe: CFrame, size: Vector3): number
	local localPoint = cframe:PointToObjectSpace(point)
	local half = size / 2
	local clamped = Vector3.new(
		math.clamp(localPoint.X, -half.X, half.X),
		math.clamp(localPoint.Y, -half.Y, half.Y),
		math.clamp(localPoint.Z, -half.Z, half.Z)
	)
	return (localPoint - clamped).Magnitude
end

-- Pure: does a ray that stopped at `hit` (nil = nothing in the way) reach the part?
function SightRules.reaches(hit: Vector3?, cframe: CFrame, size: Vector3): boolean
	return hit == nil or SightRules.distanceToBox(hit, cframe, size) <= SightRules.SLACK
end

local function blocksSight(instance: Instance): boolean
	local model = instance:FindFirstAncestorOfClass("Model")
	return not (model and model:FindFirstChildOfClass("Humanoid"))
end

-- From `eye`, is `part` in sight? `exclude` = characters and the like.
function SightRules.clear(eye: Vector3, part: BasePart, exclude: { Instance }): boolean
	local ignore = table.clone(exclude)
	table.insert(ignore, part)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local top = part.Position + part.CFrame.UpVector * math.max(0, part.Size.Y / 2 - 0.2)
	for _, target in { part.Position, top } do
		local from = eye
		for _ = 1, MAX_PASSES do
			params.FilterDescendantsInstances = ignore
			local result = workspace:Raycast(from, target - from, params)
			if not result then
				return true
			end
			if SightRules.reaches(result.Position, part.CFrame, part.Size) then
				return true
			end
			if blocksSight(result.Instance) then
				break
			end
			table.insert(ignore, result.Instance) -- a creature in the way: look past it
		end
	end
	return false
end

return SightRules
