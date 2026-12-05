--!strict
-- 0.46 WP16 FD42.14: walks an NPC body to a point with local pathfinding
-- (PathfindingService) and recovers when blocked. Plain module used by
-- NpcService and TownsfolkService; the route network (Util/RouteNetwork)
-- picks the nodes, this walks each leg.
--   * go(nav, destination): computes a path (async) and follows its
--     waypoints; a new destination cancels the old walk.
--   * blocked waypoint (no progress within Util/RouteNetwork.legTimeout):
--     jump and retry once, then recompute; a path that cannot be computed
--     falls back to a direct MoveTo (status "direct").
--   * a Path.Blocked event ahead of the NPC recomputes from where it is.
-- status: "idle" | "moving" | "direct" | "arrived" | "blocked"
-- 0.49 (founder F20): every computed path treats openings as no-go
-- (PathfindingModifier label Util/NpcGround.Label, infinite cost; enemies
-- too). A probing nav (Navigator.new(..., { probe = true }): townsfolk and
-- scheduled NPCs) also checks the ground just ahead while it walks: a drop
-- stops it, marks the spot no-go (NpcGround.markHole) and recomputes; its
-- straight-line fallback never walks across a known opening.

local PathfindingService = game:GetService("PathfindingService")
local RouteNetwork = require(script.Parent.Parent.Util.RouteNetwork)
local NpcGround = require(script.Parent.Parent.Util.NpcGround)

export type Nav = {
	humanoid: Humanoid,
	root: BasePart,
	generation: number,
	destination: Vector3?,
	status: string,
	recomputes: number,
	probe: boolean, -- 0.49: check the ground ahead while walking
}
export type Options = { probe: boolean? }

local Navigator = {}

local AGENT = {
	AgentRadius = 2,
	AgentHeight = 5,
	AgentCanJump = true,
	WaypointSpacing = 6,
	Costs = { [NpcGround.Label] = math.huge }, -- 0.49 F20: never path across an opening
}
local ARRIVE = 3 -- studs (flat) that count as reached
local MAX_RECOMPUTES = 2
local PROBE_EVERY = 0.3 -- seconds between ground probes of a walking NPC

function Navigator.new(humanoid: Humanoid, root: BasePart, options: Options?): Nav
	return {
		humanoid = humanoid,
		root = root,
		generation = 0,
		destination = nil,
		status = "idle",
		recomputes = 0,
		probe = options ~= nil and options.probe == true,
	}
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

type Leg = "reached" | "timeout" | "cancel" | "hole"

-- 0.49 F20: a probing nav stops at a drop ahead and marks it no-go.
local function edgeAhead(nav: Nav): boolean
	local speed = math.max(nav.humanoid.WalkSpeed, 1)
	local ok, at = NpcGround.groundAhead(nav.root, nav.humanoid.MoveDirection, math.max(3, speed * 0.35 + 1))
	if ok then
		return false
	end
	nav.humanoid:MoveTo(nav.root.Position)
	NpcGround.markHole(at)
	return true
end

local function waitReached(nav: Nav, generation: number, point: Vector3): Leg
	local timeout = RouteNetwork.legTimeout(flatDistance(nav.root.Position, point), nav.humanoid.WalkSpeed)
	local started = os.clock()
	local probeAt = 0
	while os.clock() - started < timeout do
		if nav.generation ~= generation or not nav.root.Parent then
			return "cancel"
		end
		if flatDistance(nav.root.Position, point) <= ARRIVE then
			return "reached"
		end
		if nav.probe and os.clock() >= probeAt then
			probeAt = os.clock() + PROBE_EVERY
			if edgeAhead(nav) then
				return "hole"
			end
		end
		task.wait(0.15)
	end
	return "timeout"
end

local function walk(nav: Nav, generation: number, destination: Vector3)
	local path = PathfindingService:CreatePath(AGENT)
	local ok = pcall(function()
		path:ComputeAsync(nav.root.Position, destination)
	end)
	if nav.generation ~= generation then
		return
	end
	if not ok or path.Status ~= Enum.PathStatus.Success then
		nav.status = "direct" -- fallback: straight at it
		if nav.probe and NpcGround.crosses(nav.root.Position, destination) then
			nav.status = "blocked" -- 0.49 F20: never straight across a known opening
			return
		end
		nav.humanoid:MoveTo(destination)
		if waitReached(nav, generation, destination) == "reached" and nav.generation == generation then
			nav.status = "arrived"
		elseif nav.generation == generation then
			nav.status = "blocked"
		end
		return
	end
	local waypoints = path:GetWaypoints()
	local index = 2
	local replan = false
	local blocked = path.Blocked:Connect(function(blockedIndex: number)
		if blockedIndex >= index then
			replan = true
		end
	end)
	while index <= #waypoints do
		if nav.generation ~= generation then
			blocked:Disconnect()
			return
		end
		local waypoint = waypoints[index]
		if waypoint.Action == Enum.PathWaypointAction.Jump then
			nav.humanoid.Jump = true
		end
		nav.humanoid:MoveTo(waypoint.Position)
		local leg = waitReached(nav, generation, waypoint.Position)
		if leg == "timeout" and nav.generation == generation then
			nav.humanoid.Jump = true -- stuck: hop and try the same waypoint once more
			nav.humanoid:MoveTo(waypoint.Position)
			leg = waitReached(nav, generation, waypoint.Position)
		end
		-- "hole": the drop is no-go now, so the recompute goes around it
		if replan or leg ~= "reached" then
			blocked:Disconnect()
			if nav.generation ~= generation then
				return
			end
			if nav.recomputes < MAX_RECOMPUTES then
				nav.recomputes += 1
				walk(nav, generation, destination) -- recompute from here
			else
				nav.status = "blocked"
			end
			return
		end
		index += 1
	end
	blocked:Disconnect()
	if nav.generation == generation then
		nav.status = "arrived"
	end
end

-- Walks to `destination` (same destination again keeps the current walk).
function Navigator.go(nav: Nav, destination: Vector3)
	local current = nav.destination
	if current and flatDistance(current, destination) < 2 and (nav.status == "moving" or nav.status == "direct") then
		return
	end
	if current and flatDistance(current, destination) < 2 and nav.status == "arrived" then
		return
	end
	nav.generation += 1
	nav.destination = destination
	nav.status = "moving"
	nav.recomputes = 0
	local generation = nav.generation
	task.spawn(walk, nav, generation, destination)
end

function Navigator.stop(nav: Nav)
	nav.generation += 1
	nav.destination = nil
	nav.status = "idle"
	if nav.root.Parent then
		nav.humanoid:MoveTo(nav.root.Position)
	end
end

-- Places the body without walking (dormant NPCs, out of every player's view).
function Navigator.snap(nav: Nav, position: Vector3)
	Navigator.stop(nav)
	local model = nav.root.Parent
	if model and model:IsA("Model") then
		model:PivotTo(CFrame.new(position + Vector3.new(0, 3, 0)))
	end
	nav.status = "arrived"
	nav.destination = position
end

return Navigator
