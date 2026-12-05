--!strict
-- 0.48 WP05 PX05-31 route-density report (read only). Lists the empty road
-- stretches (Shared/Util/RouteDensity) of the retained Hollowmere layout and
-- of every road the real Util/AuthoredWorld builds for S / M / A, before and
-- after the approved roadside decorations of Config/World048.Roadside.
--   rojo sourcemap default.project.json -o sourcemap.json
--   lune run tools/audit/route048
local Roblox = require("@lune/roblox")
local Runtime = require("../../tests/lib/Runtime")
local Services = require("../../tests/lib/Services")
Runtime.init("sourcemap.json")

local RouteDensity = Runtime.require("ReplicatedStorage/Shared/Util/RouteDensity")
local World048 = Runtime.require("ReplicatedStorage/Shared/Config/World048")
local layout = Runtime.require("ReplicatedStorage/Shared/Config/Layouts/Hollowmere")

local function fmt(v: any): string
	return string.format("(%d, %d)", math.floor(v.X + 0.5), math.floor(v.Z + 0.5))
end

local function report(title: string, roads: { any }, pois: { any }, roadside: { any })
	local before = RouteDensity.audit(roads, pois)
	local withRoadside = table.clone(pois)
	for _, r in roadside do
		table.insert(withRoadside, { at = r.at, kind = "roadside" })
	end
	local after = RouteDensity.audit(roads, withRoadside)
	print(
		string.format(
			"%s: %d roads, %d points of interest; empty stretches %d (%d studs) -> %d (%d studs) with %d roadside decorations",
			title,
			#roads,
			#pois,
			#before,
			RouteDensity.emptyLength(before),
			#after,
			RouteDensity.emptyLength(after),
			#roadside
		)
	)
	for _, s in before do
		print(
			string.format(
				"  %-28s %s -> %s  %d studs  mid %s",
				s.name or `road {s.road}`,
				fmt(s.from),
				fmt(s.to),
				s.length,
				fmt(s.mid)
			)
		)
	end
	local tight = RouteDensity.audit(roads, withRoadside, { reach = 30, minGap = 70 })
	print(
		string.format(
			"  tighter look (reach 30, gap 70): %d stretches, %d studs: 0.5 scenery candidates, not filled now",
			#tight,
			RouteDensity.emptyLength(tight)
		)
	)
	for _, s in tight do
		print(
			string.format("    %-26s %s -> %s  %d studs", s.name or `road {s.road}`, fmt(s.from), fmt(s.to), s.length)
		)
	end
	if #after > 0 then
		print("  still empty after roadside decorations (left quiet on purpose, PX05-40):")
		for _, s in after do
			print(
				string.format(
					"    %-26s %s -> %s  %d studs",
					s.name or `road {s.road}`,
					fmt(s.from),
					fmt(s.to),
					s.length
				)
			)
		end
	end
end

-- Hollowmere (retained layout)
local roads = {}
for i, r in layout.roads do
	table.insert(roads, { from = r.from, to = r.to, width = r.width, name = World048.RoadNames[i] })
end
local hRoadside = {}
for _, r in World048.Roadside do
	if r.layout == "Hollowmere" then
		table.insert(hRoadside, r)
	end
end
report("Hollowmere (Map1)", roads, RouteDensity.layoutPois(layout), hRoadside)

-- S / M / A: the generated grey-box layouts (AuthoredWorld.region)
for _, regionId in { "S", "M", "A" } do
	local tags: { [string]: { any } } = {}
	local env = Services.engine(Runtime, {
		CollectionService = {
			GetTagged = function(_, tag)
				return tags[tag] or {}
			end,
			AddTag = function(_, instance, tag)
				tags[tag] = tags[tag] or {}
				table.insert(tags[tag], instance)
			end,
		},
	})
	env.Instance = Roblox.Instance
	local World = Runtime.loadFresh("ServerScriptService/Server/Util/AuthoredWorld", env)
	local built = World.region(regionId)
	local regionRoads, pois = {}, {}
	for _, p in built.root:GetDescendants() do
		if p:IsA("BasePart") then
			if p.Name == "Road" then
				local half = math.max(0, p.Size.Z / 2 - 6)
				local look = p.CFrame.LookVector
				table.insert(regionRoads, {
					from = p.CFrame.Position - look * half,
					to = p.CFrame.Position + look * half,
					width = p.Size.X,
					name = `{regionId} road {#regionRoads + 1}`,
				})
			elseif p.Name ~= "District" and p.Name ~= "Anchor" then
				table.insert(pois, { at = p.CFrame.Position, kind = p.Name, radius = math.max(p.Size.X, p.Size.Z) / 2 })
			end
		end
	end
	report(`Region {regionId} (generated)`, regionRoads, pois, {})
end
