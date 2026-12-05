--!strict
-- 0.49 (founder F18 / F20): the live side of Util/NpcPlacement, shared by
-- every walking NPC (TownsfolkService, NpcService) through one module state.
--   * openings: this place's holes (layout hatches + open shafts, the
--     basement descent wells of the exploration sites when they are built,
--     parts tagged NpcNoGo on hand-built maps) plus holes found at runtime
--     (markHole, they expire). install() lays an invisible PathfindingModifier
--     volume (Label NpcNoGo) over each one; Enemies/Navigator gives that label
--     an infinite cost, so computed paths never cross an opening.
--   * claims: one ledger of claimed standing spots for every NPC (F18).
--   * bodies: the "Npc" collision group does not collide with itself, so an
--     NPC can never stand on another NPC's head; players still bump into them.
--   * probes: groundAhead() (one downward ray ahead of a walking NPC) and
--     watch() (fallen / lost check each service tick).

local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local Debris = game:GetService("Debris")
local Shared = game:GetService("ReplicatedStorage").Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Maps = require(Shared.Config.Maps)
local Regions = require(Shared.Config.Regions)
local Exploration = require(Shared.Config.Exploration047)
local NpcPlacement = require(script.Parent.NpcPlacement)
local ExploreWorld = require(script.Parent.ExploreWorld)

local NpcGround = {}

NpcGround.Group = "Npc"
NpcGround.Label = "NpcNoGo" -- PathfindingModifier label (Navigator: infinite cost)
NpcGround.Tag = "NpcNoGo" -- hand-built maps: tag a part laid over any opening
NpcGround.MaxDrop = 6 -- studs of drop ahead that count as an edge
NpcGround.MarkSeconds = 90 -- a hole found at runtime stays no-go this long
NpcGround.MaxMarks = 48

type Mark = { hole: NpcPlacement.Hole, untilAt: number }

local static: { NpcPlacement.Hole }? = nil
local marks: { Mark } = {}
local claims: NpcPlacement.Claims = {}
local wanted: { [string]: Vector3 } = {} -- owner -> the desired spot of its claim
local folder: Folder? = nil
local grouped = false

local function staticHoles(): { NpcPlacement.Hole }
	local out: { NpcPlacement.Hole } = {}
	if PlaceInfo.kind() == "Map" then
		local mapId = PlaceInfo.mapId() or Maps.Order[1]
		local map = Maps.ById[mapId]
		local module = map and map.layout and Shared.Config.Layouts:FindFirstChild(map.layout)
		if module and module:IsA("ModuleScript") then
			for _, hole in NpcPlacement.layoutHoles(require(module :: ModuleScript) :: any) do
				table.insert(out, hole)
			end
		end
		-- the basement descent wells, where MapBuilderService builds the sites
		local region = Regions.ByMapId[mapId]
		local built = region ~= nil
			and FeatureFlags.isEnabled("AuthoredWorld")
			and (region.flag == nil or FeatureFlags.isEnabled(region.flag))
			and FeatureFlags.isEnabled("Exploration047")
		if built and region then
			for _, site in Exploration.Sites do
				local well = if site.region == region.id and site.floor == -1 then ExploreWorld.well(site) else nil
				if well then
					table.insert(out, {
						minX = well.minX,
						maxX = well.maxX,
						minZ = well.minZ,
						maxZ = well.maxZ,
						y = 0,
					})
				end
			end
		end
	end
	for _, part in CollectionService:GetTagged(NpcGround.Tag) do
		if part:IsA("BasePart") then
			local half = part.Size / 2
			table.insert(out, NpcPlacement.box(part.Position - Vector3.new(0, half.Y, 0), half.X, half.Z))
		end
	end
	return out
end

-- Every opening NPCs must keep off right now.
function NpcGround.holes(): { NpcPlacement.Hole }
	if not static then
		static = staticHoles()
	end
	if #marks == 0 then
		return static :: { NpcPlacement.Hole } -- the common case: no copy
	end
	local out = table.clone(static :: { NpcPlacement.Hole })
	local now = os.clock()
	for i = #marks, 1, -1 do
		if marks[i].untilAt <= now then
			table.remove(marks, i)
		else
			table.insert(out, marks[i].hole)
		end
	end
	return out
end

local function volume(hole: NpcPlacement.Hole, margin: number): BasePart
	local parent = folder
	if not parent or not parent.Parent then
		local made = Instance.new("Folder")
		made.Name = "NpcNoGo"
		made.Parent = workspace
		folder = made
		parent = made
	end
	local part = Instance.new("Part")
	part.Name = "NoGo"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.Transparency = 1
	part.Size = Vector3.new(hole.maxX - hole.minX + margin * 2, 10, hole.maxZ - hole.minZ + margin * 2)
	part.CFrame = CFrame.new((hole.minX + hole.maxX) / 2, hole.y + 1, (hole.minZ + hole.maxZ) / 2)
	local modifier = Instance.new("PathfindingModifier")
	modifier.Label = NpcGround.Label
	modifier.PassThrough = false
	modifier.Parent = part
	part.Parent = parent
	return part
end

-- Lays the no-go volumes over this place's openings (once).
function NpcGround.install()
	if folder then
		return
	end
	static = staticHoles()
	for _, hole in static :: { NpcPlacement.Hole } do
		volume(hole, 1)
	end
	if not folder then -- no openings here: still mark as installed
		local made = Instance.new("Folder")
		made.Name = "NpcNoGo"
		made.Parent = workspace
		folder = made
	end
end

-- A drop found ahead of a walking NPC: no-go for a while (pathfinding too).
function NpcGround.markHole(at: Vector3)
	if #marks >= NpcGround.MaxMarks or NpcPlacement.inHole(NpcGround.holes(), at, 0) then
		return
	end
	local hole = NpcPlacement.box(at, 2.5, 2.5)
	table.insert(marks, { hole = hole, untilAt = os.clock() + NpcGround.MarkSeconds })
	Debris:AddItem(volume(hole, 0.5), NpcGround.MarkSeconds)
end

-- Puts an NPC body in the Npc group (NPCs pass through each other).
function NpcGround.setBody(model: Model)
	if not grouped then
		grouped = true
		if not PhysicsService:IsCollisionGroupRegistered(NpcGround.Group) then
			PhysicsService:RegisterCollisionGroup(NpcGround.Group)
		end
		PhysicsService:CollisionGroupSetCollidable(NpcGround.Group, NpcGround.Group, false)
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = NpcGround.Group
		end
	end
end

local function rayParams(exclude: Instance?): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if exclude then { exclude } else {}
	params.RespectCanCollide = true
	params.CollisionGroup = NpcGround.Group -- other NPC bodies are not ground
	return params
end

-- Is there walkable ground `distance` studs ahead of a walking NPC? Known
-- openings answer without a ray; otherwise one short downward ray.
function NpcGround.groundAhead(root: BasePart, direction: Vector3, distance: number): (boolean, Vector3)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.05 then
		return true, root.Position
	end
	local ahead = root.Position + flat.Unit * distance
	local feet = ahead - Vector3.new(0, 3, 0)
	if NpcPlacement.inHole(NpcGround.holes(), feet, 0) then
		return false, feet
	end
	local hit = workspace:Raycast(ahead, Vector3.new(0, -(3 + NpcGround.MaxDrop), 0), rayParams(root.Parent))
	return hit ~= nil, feet
end

-- Live check of a claim candidate: ground under it at about the height of
-- the ground under the anchor, and no wall between the anchor and it.
local function acceptFrom(anchor: Vector3): (Vector3) -> boolean
	local params = rayParams(nil)
	local level: number? = nil
	local function groundY(at: Vector3): number?
		local down = workspace:Raycast(at + Vector3.new(0, 6, 0), Vector3.new(0, -14, 0), params)
		return if down then down.Position.Y else nil
	end
	return function(candidate: Vector3): boolean
		if (candidate - anchor).Magnitude < 0.1 then
			return true
		end
		level = level or groundY(anchor) or anchor.Y
		local y = groundY(candidate)
		if not y or math.abs(y - (level :: number)) > 3 then
			return false
		end
		local waist = Vector3.new(0, 2.5, 0)
		return workspace:Raycast(anchor + waist, candidate - anchor, params) == nil
	end
end

-- Claims a standing spot near `desired` for `owner` (released on the next
-- claim or release). Same desired spot again = the same claim, no rays.
function NpcGround.claim(owner: string, desired: Vector3): Vector3
	local held, before = claims[owner], wanted[owner]
	if held and before and (before - desired).Magnitude < 1 then
		return held
	end
	wanted[owner] = desired
	return NpcPlacement.claim(claims, owner, desired, NpcGround.holes(), acceptFrom(desired))
end

function NpcGround.release(owner: string)
	NpcPlacement.release(claims, owner)
	wanted[owner] = nil
end

-- An intermediate point moved off any opening (no claim).
function NpcGround.clear(point: Vector3): Vector3
	return NpcPlacement.clearOfHoles(NpcGround.holes(), point)
end

function NpcGround.crosses(a: Vector3, b: Vector3): boolean
	return NpcPlacement.crosses(NpcGround.holes(), a - Vector3.new(0, 3, 0), b)
end

export type Watch = { safe: Vector3? }

-- Once per service tick: "lost" (the body is gone or dead), "fell" (below an
-- opening or far below its last safe ground: put it back at watch.safe) or
-- "ok" (and the safe ground point is refreshed while it stands on ground).
function NpcGround.watch(watch: Watch, humanoid: Humanoid, root: BasePart): "ok" | "fell" | "lost"
	if not root:IsDescendantOf(workspace) or humanoid.Health <= 0 then
		return "lost"
	end
	local feet = root.Position - Vector3.new(0, 3, 0)
	local holes = NpcGround.holes()
	local safe = watch.safe
	if NpcPlacement.fallen(holes, if safe then safe.Y else nil, feet) then
		return "fell"
	end
	if humanoid.FloorMaterial ~= Enum.Material.Air and not NpcPlacement.inHole(holes, feet, 0) then
		watch.safe = feet
	end
	return "ok"
end

-- Where a fallen NPC goes back to: its last safe ground, off every opening.
function NpcGround.recoverTo(watch: Watch, fallback: Vector3): Vector3
	local holes = NpcGround.holes()
	return NpcPlacement.clearOfHoles(holes, watch.safe or fallback)
end

return NpcGround
