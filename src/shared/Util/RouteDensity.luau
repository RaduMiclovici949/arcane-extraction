--!strict
-- 0.48 WP05 PX05-31 route-density audit (pure, unit-tested; World048).
-- Walks every road of a layout in fixed steps and marks a road point
-- "covered" when a point of interest (a building, landmark, prop, gate,
-- service, fixture, camp or roadside decoration) lies within `reach` studs
-- (on the ground plane). Runs of uncovered points at least `minGap` long are
-- the empty stretches. The audit only reports: it never places anything and
-- never adds an encounter (PX05-38). tools/audit/route048.luau prints it for
-- Hollowmere and the generated S / M / A layouts; Config/World048.Roadside
-- binds approved roadside decorations into the stretches it found.

local RouteDensity = {}

export type Road = { from: Vector3, to: Vector3, width: number?, name: string? }
export type Poi = { at: Vector3, kind: string, radius: number? }
export type Options = { step: number?, reach: number?, minGap: number? }
export type Stretch = {
	road: number, -- index into the roads list
	name: string?,
	from: Vector3,
	to: Vector3,
	length: number,
	mid: Vector3,
}

RouteDensity.Defaults = table.freeze({
	step = 10, -- studs between samples [DEFAULT] (0.48 autonomous design)
	reach = 45, -- a point of interest this close (plus its radius) covers the road [DEFAULT]
	minGap = 90, -- an uncovered run this long is an empty stretch [DEFAULT]
})

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function covered(at: Vector3, pois: { Poi }, reach: number): boolean
	local p = flat(at)
	for _, poi in pois do
		if (flat(poi.at) - p).Magnitude <= reach + (poi.radius or 0) then
			return true
		end
	end
	return false
end

-- Every empty stretch on every road, longest first.
function RouteDensity.audit(roads: { Road }, pois: { Poi }, options: Options?): { Stretch }
	local o: Options = options or {}
	local step = o.step or RouteDensity.Defaults.step
	local reach = o.reach or RouteDensity.Defaults.reach
	local minGap = o.minGap or RouteDensity.Defaults.minGap
	local out: { Stretch } = {}
	for index, road in roads do
		local span = road.to - road.from
		local length = flat(span).Magnitude
		local samples = math.max(1, math.floor(length / step))
		local runStart: number? = nil
		local function close(last: number)
			local first = runStart :: number
			runStart = nil
			local a = road.from + span * (first / samples)
			local b = road.from + span * (last / samples)
			local runLength = flat(b - a).Magnitude
			if runLength >= minGap then
				table.insert(out, {
					road = index,
					name = road.name,
					from = a,
					to = b,
					length = runLength,
					mid = (a + b) / 2,
				})
			end
		end
		for i = 0, samples do
			local at = road.from + span * (i / samples)
			if covered(at, pois, reach) then
				if runStart then
					close(i - 1)
				end
			elseif runStart == nil then
				runStart = i
			end
		end
		if runStart then
			close(samples)
		end
	end
	table.sort(out, function(a, b)
		if a.length ~= b.length then
			return a.length > b.length
		end
		return a.road < b.road
	end)
	return out
end

-- Total empty length (for before / after comparisons in the report).
function RouteDensity.emptyLength(stretches: { Stretch }): number
	local total = 0
	for _, s in stretches do
		total += s.length
	end
	return total
end

-- The points of interest of a Config/Layouts layout (Hollowmere). Trees
-- and woods are random scenery, so they do not count.
function RouteDensity.layoutPois(layout: any): { Poi }
	local out: { Poi } = {}
	local function add(at: any, kind: string, radius: number?)
		if typeof(at) == "Vector3" then
			table.insert(out, { at = at, kind = kind, radius = radius })
		end
	end
	for _, b in layout.buildings or {} do
		if b.shape ~= "underground" then
			add(b.at, "building", math.max(b.size.X, b.size.Z) / 2)
		end
	end
	for _, p in layout.props or {} do
		add(p.at, if p.landmark then "landmark" else "prop", math.max(p.size.X, p.size.Z) / 2)
	end
	for _, list in { layout.channels or {}, layout.additionalChannels or {} } do
		for _, c in list do
			add(c.at, "gate")
		end
	end
	for _, m in layout.merchants or {} do
		add(m.at, "service")
	end
	for _, q in layout.questGivers or {} do
		add(q.at, "service")
	end
	for _, f in layout.fixtures or {} do
		add(f.at, "fixture")
	end
	for _, e in layout.enemySpawns or {} do
		add(e.at, "camp")
	end
	if layout.square then
		add(layout.square.at, "landmark", layout.square.size / 2)
	end
	if layout.swamp then
		add(layout.swamp.at, "landmark", layout.swamp.size / 2)
	end
	if layout.inn then
		add(layout.inn.at, "building", math.max(layout.inn.size.X, layout.inn.size.Z) / 2)
	end
	if layout.hill then
		add(layout.hill.at, "landmark", layout.hill.radius)
	end
	for _, key in { "well", "noticeBoard", "constablePost", "oak", "waterwheel", "tower" } do
		add(layout[key], "landmark")
	end
	return out
end

return table.freeze(RouteDensity)
