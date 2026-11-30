--!strict
-- World event plan (Update 0.3 WP4). Pure, seeded, unit-tested.
--
--   plan(seed, from, horizon, defs) -> { Instance }  (sorted by start)
--
-- Two independent tracks: minor events start every MinorEveryMinutes
-- (uniform), major every MajorEveryMinutes; a major never starts while
-- another major is running (MaxConcurrentMajor = 1), it waits for it to
-- end. Only enabled definitions are scheduled; a track with none stays
-- empty (no fake events). Instance ids are unique: "<eventId>:<seed>:<n>".

local World = require(script.Parent.Parent.Config.World)

export type Def = {
	id: string,
	size: string,
	weight: number,
	minutes: { min: number, max: number },
	enabled: boolean,
}
export type Instance = { id: string, eventId: string, size: string, startsAt: number, endsAt: number }

local EventScheduler = {}

local function pick(defs: { Def }, rng: Random): Def?
	local total = 0
	for _, def in defs do
		total += def.weight
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber() * total
	for _, def in defs do
		roll -= def.weight
		if roll < 0 then
			return def
		end
	end
	return defs[#defs]
end

function EventScheduler.plan(seed: number, from: number, horizon: number, defs: { Def }): { Instance }
	local result: { Instance } = {}
	local counter = 0
	for _, size in { "Minor", "Major" } do
		local pool: { Def } = {}
		for _, def in defs do
			if def.enabled and def.size == size then
				table.insert(pool, def)
			end
		end
		if #pool == 0 then
			continue
		end
		local every = if size == "Minor" then World.MinorEveryMinutes else World.MajorEveryMinutes
		local rng = Random.new(seed * 31 + (if size == "Minor" then 1 else 2))
		local cursor = from
		local runningUntil = -math.huge
		while true do
			cursor += rng:NextNumber(every.min, every.max) * 60
			if size == "Major" and cursor < runningUntil then
				cursor = runningUntil -- wait for the running major to end
			end
			if cursor >= from + horizon then
				break
			end
			local def = pick(pool, rng) :: Def
			local length = rng:NextNumber(def.minutes.min, def.minutes.max) * 60
			counter += 1
			table.insert(result, {
				id = `{def.id}:{seed}:{counter}`,
				eventId = def.id,
				size = size,
				startsAt = cursor,
				endsAt = cursor + length,
			})
			if size == "Major" then
				runningUntil = cursor + length
			end
		end
	end
	table.sort(result, function(a, b)
		return a.startsAt < b.startsAt
	end)
	return result
end

return EventScheduler
