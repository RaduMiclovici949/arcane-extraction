--!strict
-- 0.48 final acceptance (founder, 2026-12-05): the Tavern interior is a
-- non-casting social space. Flag IndoorMagic048; data Config/CastZones048.
--   A position inside a no-cast volume (a box part tagged
--   MapTags.NoCastZone; TavernBuilderService tags the hall, a hand-built
--   tavern tags its own) may not cast, unless it is within PracticeRadius
--   studs (horizontal) of a practice stand (MapTags.PracticeDummy): the
--   training corner keeps the tutorial's Attack step, the Ward lesson and
--   the wand trial. Outside every volume nothing changes (maps, the
--   prologue scene, the Neighborhood).
-- SpellService (authoritative, refuses before any mana or cooldown) and the
-- client cast guard (never predicts a refused cast) use the same rule.

local CastZones = {}

export type Box = { cframe: CFrame, size: Vector3 }

function CastZones.inBox(point: Vector3, box: Box): boolean
	local p = box.cframe:PointToObjectSpace(point)
	local half = box.size / 2
	return math.abs(p.X) <= half.X and math.abs(p.Y) <= half.Y and math.abs(p.Z) <= half.Z
end

-- Pure: may a wizard standing at `point` cast?
function CastZones.blocked(point: Vector3, noCast: { Box }, practice: { Vector3 }, radius: number): boolean
	local inside = false
	for _, box in noCast do
		if CastZones.inBox(point, box) then
			inside = true
			break
		end
	end
	if not inside then
		return false
	end
	for _, stand in practice do
		local dx, dz = point.X - stand.X, point.Z - stand.Z
		if dx * dx + dz * dz <= radius * radius then
			return false
		end
	end
	return true
end

-- The world side: reads the tagged parts (server and client see the same).
function CastZones.blockedInWorld(point: Vector3): boolean
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local CollectionService = game:GetService("CollectionService")
	local Shared = ReplicatedStorage:WaitForChild("Shared")
	local FeatureFlags = require(Shared:WaitForChild("Util"):WaitForChild("FeatureFlags")) :: any
	if not FeatureFlags.isEnabled("IndoorMagic048") then
		return false
	end
	local MapTags = require(Shared.Util.MapTags) :: any
	local Config = require(Shared.Config.CastZones048) :: any
	local boxes: { Box } = {}
	for _, part in CollectionService:GetTagged(MapTags.NoCastZone) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			table.insert(boxes, { cframe = part.CFrame, size = part.Size })
		end
	end
	if #boxes == 0 then
		return false
	end
	local stands: { Vector3 } = {}
	for _, part in CollectionService:GetTagged(MapTags.PracticeDummy) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			table.insert(stands, part.Position)
		end
	end
	return CastZones.blocked(point, boxes, stands, Config.PracticeRadius)
end

return CastZones
