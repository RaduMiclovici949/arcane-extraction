--!strict
-- 0.46 WP16 FD42.14: reusable NPC route networks. Pure, unit-tested.
-- One graph per place, shared by every NPC: nodes are logical anchors (or
-- waypoints) with a position, edges join consecutive points of authored
-- routes (fromRoutes) or nearby waypoints (fromPoints). An NPC asks for the
-- node path to its destination, then walks node to node with local
-- pathfinding (Enemies/Navigator), recovering when blocked.

export type Graph = {
	nodes: { [string]: Vector3 },
	edges: { [string]: { [string]: number } },
}

local RouteNetwork = {}

-- [DEFAULT] (0.46 autonomous design)
RouteNetwork.Neighbours = 3 -- fromPoints: links to the nearest few waypoints
RouteNetwork.MaxLink = 140 -- studs: never link points farther apart than this
RouteNetwork.AttachRange = 120 -- studs: an off-route anchor joins its nearest node

function RouteNetwork.new(): Graph
	return { nodes = {}, edges = {} }
end

function RouteNetwork.addNode(graph: Graph, id: string, position: Vector3)
	graph.nodes[id] = position
	graph.edges[id] = graph.edges[id] or {}
end

function RouteNetwork.link(graph: Graph, a: string, b: string)
	local pa, pb = graph.nodes[a], graph.nodes[b]
	if not pa or not pb or a == b then
		return
	end
	local cost = (pa - pb).Magnitude
	graph.edges[a][b] = cost
	graph.edges[b][a] = cost
end

-- Every authored route whose points are all bound becomes a chain of edges.
function RouteNetwork.fromRoutes(routes: { { string } }, positions: { [string]: Vector3 }): Graph
	local graph = RouteNetwork.new()
	for _, route in routes do
		local complete = #route > 0
		for _, id in route do
			if not positions[id] then
				complete = false
				break
			end
		end
		if complete then
			for i, id in route do
				RouteNetwork.addNode(graph, id, positions[id])
				if i > 1 then
					RouteNetwork.link(graph, route[i - 1], id)
				end
			end
		end
	end
	return graph
end

-- Loose waypoints ("P1", "P2", ...): each links to its nearest neighbours.
function RouteNetwork.fromPoints(points: { Vector3 }, neighbours: number?, maxLink: number?): Graph
	local graph = RouteNetwork.new()
	for i, position in points do
		RouteNetwork.addNode(graph, `P{i}`, position)
	end
	local k = neighbours or RouteNetwork.Neighbours
	local limit = maxLink or RouteNetwork.MaxLink
	for i, position in points do
		local near: { { id: string, d: number } } = {}
		for j, other in points do
			local d = (other - position).Magnitude
			if i ~= j and d <= limit then
				table.insert(near, { id = `P{j}`, d = d })
			end
		end
		table.sort(near, function(a, b)
			return a.d < b.d
		end)
		for n = 1, math.min(k, #near) do
			RouteNetwork.link(graph, `P{i}`, near[n].id)
		end
	end
	return graph
end

-- Joins an anchor that is on no route to its nearest node (within range).
function RouteNetwork.attach(graph: Graph, id: string, position: Vector3, range: number?)
	if graph.nodes[id] then
		return
	end
	local nearest = RouteNetwork.nearest(graph, position, range or RouteNetwork.AttachRange)
	RouteNetwork.addNode(graph, id, position)
	if nearest then
		RouteNetwork.link(graph, id, nearest)
	end
end

function RouteNetwork.nearest(graph: Graph, position: Vector3, range: number?): string?
	local best: string? = nil
	local bestDistance = range or math.huge
	for id, at in graph.nodes do
		local d = (at - position).Magnitude
		if d <= bestDistance and (best == nil or d < bestDistance or (d == bestDistance and id < best)) then
			best = id
			bestDistance = d
		end
	end
	return best
end

-- Shortest node path from `from` to `to` (both included), or nil when the
-- two are not connected. Dijkstra on edge length; ties break by id.
function RouteNetwork.path(graph: Graph, from: string, to: string): { string }?
	if not graph.nodes[from] or not graph.nodes[to] then
		return nil
	end
	local dist: { [string]: number } = { [from] = 0 }
	local previous: { [string]: string } = {}
	local done: { [string]: boolean } = {}
	while true do
		local current: string? = nil
		for id, d in dist do
			if not done[id] and (current == nil or d < dist[current] or (d == dist[current] and id < current)) then
				current = id
			end
		end
		if current == nil then
			return nil
		end
		local here = current :: string
		if here == to then
			break
		end
		done[here] = true
		for neighbour, cost in graph.edges[here] do
			local candidate = dist[here] + cost
			if not done[neighbour] and (dist[neighbour] == nil or candidate < dist[neighbour]) then
				dist[neighbour] = candidate
				previous[neighbour] = here
			end
		end
	end
	local out: { string } = { to }
	local at = to
	while at ~= from do
		at = previous[at]
		table.insert(out, 1, at)
	end
	return out
end

-- Seconds to allow for one leg before it counts as blocked.
function RouteNetwork.legTimeout(distance: number, walkSpeed: number): number
	return math.max(distance, 0) / math.max(walkSpeed, 1) * 1.6 + 1.5
end

return RouteNetwork
