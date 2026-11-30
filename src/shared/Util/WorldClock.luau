--!strict
-- World time, weather and the F04 eclipse window (Update 0.3 WP4).
-- Pure and deterministic from a server timestamp (seconds) and a seed, so
-- every server and the client agree without replication.

local World = require(script.Parent.Parent.Config.World)

local WorldClock = {}

-- In-game hour 0-24 (day starts at 06:00 at time 0).
function WorldClock.hour(now: number): number
	local day = World.DayLengthMinutes * 60
	local fraction = (now % day) / day
	return (6 + fraction * 24) % 24
end

-- "HH:MM" of the in-game time.
function WorldClock.hhmm(now: number): string
	local hour = WorldClock.hour(now)
	local h = math.floor(hour)
	local m = math.floor((hour - h) * 60)
	return string.format("%02d:%02d", h, m)
end

function WorldClock.isNight(now: number): boolean
	local hour = WorldClock.hour(now)
	return hour >= 20 or hour < 6
end

-- Weather at `now`: periods of WeatherMinutes, each picked by weight from a
-- per-period seed. Returns id and when it changes next.
function WorldClock.weather(now: number, seed: number): (string, number)
	local minimum = World.WeatherMinutes.min * 60
	local maximum = World.WeatherMinutes.max * 60
	-- periods are a fixed-length grid of the average length; length varies
	-- inside the grid cell so boundaries stay deterministic
	local cell = math.floor((minimum + maximum) / 2)
	local index = math.floor(now / cell)
	local rng = Random.new(seed * 7919 + index)
	local total = 0
	for _, w in World.Weather do
		total += w.weight
	end
	local pick = rng:NextNumber() * total
	local id = World.Weather[#World.Weather].id
	for _, w in World.Weather do
		pick -= w.weight
		if pick < 0 then
			id = w.id
			break
		end
	end
	return id, (index + 1) * cell
end

export type Window = { id: number, startsAt: number, endsAt: number, open: boolean }

-- F04: the eclipse window containing or following `now`.
function WorldClock.eclipse(now: number): Window
	local cycle = World.Eclipse.CycleMinutes * 60
	local offset = World.Eclipse.OffsetMinutes * 60
	local length = World.Eclipse.WindowMinutes * 60
	local index = math.floor((now - offset) / cycle)
	local startsAt = index * cycle + offset
	if now >= startsAt + length then
		index += 1
		startsAt = index * cycle + offset
	end
	return {
		id = index,
		startsAt = startsAt,
		endsAt = startsAt + length,
		open = now >= startsAt and now < startsAt + length,
	}
end

return WorldClock
