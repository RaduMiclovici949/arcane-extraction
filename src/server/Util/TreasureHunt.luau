--!strict
-- 0.46 M10.17: multi-stage treasure maps. Pure.
-- A found map starts a hunt of Stages clue sites at randomized valid spots,
-- each MinStep..MaxStep studs from the previous one. A clue tells the way to
-- the next site (8-way direction + rough distance); the last site is the
-- shared physical stash (one instance on the server, anyone can dig it up,
-- gone after one search). The map (token) is consumed only when its finder
-- claims the stash.

local TreasureHunt = {}

TreasureHunt.Stages = 3 -- clue sites before the stash [DEFAULT] (0.46 autonomous design)
TreasureHunt.MinStep = 60
TreasureHunt.MaxStep = 200
TreasureHunt.Seconds = 15 * 60 -- whole hunt [DEFAULT]

local DIRECTIONS = { "east", "north-east", "north", "north-west", "west", "south-west", "south", "south-east" }

-- Compass direction from `from` to `to` (-Z is north).
function TreasureHunt.direction(from: Vector3, to: Vector3): string
	local dx, dz = to.X - from.X, -(to.Z - from.Z)
	local angle = math.deg(math.atan2(dz, dx)) % 360
	return DIRECTIONS[math.floor((angle + 22.5) / 45) % 8 + 1]
end

-- The clue text pointing from one site to the next.
function TreasureHunt.clue(from: Vector3, to: Vector3, last: boolean): string
	local distance = math.floor((to - from).Magnitude / 10 + 0.5) * 10
	local target = if last then "the buried stash" else "the next mark"
	return `The map says: {target} lies {TreasureHunt.direction(from, to)}, about {distance} studs away.`
end

-- A candidate spot MinStep..MaxStep away from `from` (`ground` turns it into
-- a valid ground position or nil). Returns nil after `tries` failures.
function TreasureHunt.nextSite(
	random: () -> number,
	from: Vector3,
	ground: (Vector3) -> Vector3?,
	tries: number?
): Vector3?
	for _ = 1, tries or 30 do
		local angle = random() * math.pi * 2
		local distance = TreasureHunt.MinStep + random() * (TreasureHunt.MaxStep - TreasureHunt.MinStep)
		local spot = ground(from + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance))
		if spot then
			local flat = Vector3.new(spot.X - from.X, 0, spot.Z - from.Z).Magnitude
			if flat >= TreasureHunt.MinStep * 0.8 then
				return spot
			end
		end
	end
	return nil
end

-- Whether claiming the stash consumes the map token (only its finder's).
function TreasureHunt.consumesToken(finderUserId: number, claimerUserId: number): boolean
	return finderUserId == claimerUserId
end

return TreasureHunt
