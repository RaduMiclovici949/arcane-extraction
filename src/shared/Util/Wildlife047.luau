--!strict
-- 0.47 E seams (OB-E-05): pure rules of the 32 wildlife creatures
-- (Config/Wildlife047). WildlifeService (Map) applies them; unit-tested in
-- tests/Seams047E.spec.
--   home      the creature's place beside its bible habitat site
--             (Config/Exploration047.SiteById, the D03 site framework). No
--             site = nil: the creature is not placed (fails closed, no
--             district or route fallback).
--   behavior  flee (a fast approach scares it off for a while), shy (hidden
--             while a player is closer than ShyRadius), path (a three-point
--             loop), anomaly (hidden while its region's anomaly weather shows).
--   observe   only a visible creature within ObserveRange counts.

local Config = script.Parent.Parent.Config
local Wildlife = require(Config.Wildlife047)
local Exploration = require(Config.Exploration047)
local DistrictEvents = require(script.Parent.DistrictEvents047)

local Rules = {}

-- The door direction of a site ("N" = -Z, "S" = +Z), Util/ExploreWorld rule.
local function doorDir(facing: string): Vector3
	return if facing == "N" then Vector3.new(0, 0, -1) else Vector3.new(0, 0, 1)
end

-- Home of `creature` (y = the site's ground level), nil when its habitat site
-- is not in the site framework.
function Rules.home(creature: Wildlife.Creature): Vector3?
	local site = Exploration.SiteById[creature.habitat]
	if not site then
		return nil
	end
	local dir = doorDir(site.facing)
	local side = Vector3.new(dir.Z, 0, -dir.X)
	return site.at + dir * (Exploration.Size.Z / 2 + Wildlife.SiteGap) + side * Wildlife.SideOffset
end

-- The observation spot (bible observation anchor), further out from the door.
function Rules.observeSpot(creature: Wildlife.Creature): Vector3?
	local site = Exploration.SiteById[creature.habitat]
	local home = Rules.home(creature)
	if not site or not home then
		return nil
	end
	return home + doorDir(site.facing) * Wildlife.ObserveDistance
end

-- Point `index` (1..3) of the "path" loop around `home`.
function Rules.pathPoint(home: Vector3, index: number): Vector3
	local angle = ((index - 1) % 3) * math.pi * 2 / 3
	return home + Vector3.new(math.cos(angle), 0, math.sin(angle)) * Wildlife.PathRadius
end

-- Does a player `distance` studs away moving at `speed` scare a "flee" creature?
function Rules.scares(behavior: string, distance: number, speed: number): boolean
	return behavior == "flee" and distance <= Wildlife.FleeTrigger and speed >= Wildlife.FleeSpeed
end

-- Where a scared creature runs: away from the player, FleeDistance from home.
function Rules.fleeTo(home: Vector3, from: Vector3): Vector3
	local away = Vector3.new(home.X - from.X, 0, home.Z - from.Z)
	if away.Magnitude < 0.01 then
		away = Vector3.new(1, 0, 0)
	end
	return home + away.Unit * Wildlife.FleeDistance
end

-- Is the creature hidden now? `nearest` = the closest player's distance,
-- `weather` = the Workspace Weather attribute.
function Rules.hidden(creature: Wildlife.Creature, nearest: number, weather: string?): boolean
	if creature.behavior == "shy" then
		return nearest < Wildlife.ShyRadius
	end
	if creature.behavior == "anomaly" then
		local anomaly = DistrictEvents.anomalyWeather(creature.region, nil)
		return anomaly ~= nil and weather == anomaly
	end
	return false
end

-- May a player `distance` studs from the creature record it now?
function Rules.canObserve(visible: boolean, distance: number): boolean
	return visible and distance <= Wildlife.ObserveRange
end

-- One rare-variant roll; `forced` (Studio) always gives it.
function Rules.rollRare(rng: Random, forced: boolean?): boolean
	return forced == true or rng:NextNumber() < Wildlife.RareChance
end

-- The Grimoire Bestiary entry of a creature.
function Rules.entryKey(creature: Wildlife.Creature): string
	return `Enemy:{creature.id}`
end

return table.freeze(Rules)
