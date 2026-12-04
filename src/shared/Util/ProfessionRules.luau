--!strict
-- 0.47 F professions (bible F04, GDE-J01-10): the pure rules of profession
-- progression over the save's `Professions` record (v30; owner
-- ProfessionService). Lune-tested in tests/Professions047F.spec.luau.
--
--   Professions = {
--     Xp       = { [trackKey] = xp }           lifetime, kept by Ascension
--     Day      = UTC day of the two maps below
--     Daily    = { ["<track>:<target>"] = xp } xp earned today per target
--     Done     = { [actionKey] = true }        today's credited outcomes
--     Garden   = { [slotKey] = { P = profileId, At = plantedAt } }
--     Restored = { [restoreProfileId] = n }    committed restoration services
--                ["cache:<source>"] = n        the service count a restoration
--                                              cache last answered (OB-F-28)
--   }
--
-- XP comes ONLY from a verified outcome a server service already committed
-- (a gather, a craft, a restoration, a delivery, a receipt...), each named
-- by a unique action key: the same key never credits twice, a target pays at
-- most Professions047.DailyCap per day. Nothing here is combat power.

local Professions = require(script.Parent.Parent.Config.Professions047)

local ProfessionRules = {}

export type State = {
	Xp: { [string]: number },
	Day: number,
	Daily: { [string]: number },
	Done: { [string]: boolean },
	Garden: { [string]: { P: string, At: number } },
	Restored: { [string]: number },
}

export type TrackView = {
	key: string,
	name: string,
	xp: number,
	rank: number,
	maxRank: number,
	nextAt: number?, -- xp of the next rank (nil at the top)
	rewards: { string }, -- unlocked rank rewards (bible text)
	nextReward: string?,
}

ProfessionRules.DaySeconds = 86400

function ProfessionRules.empty(): State
	return { Xp = {}, Day = 0, Daily = {}, Done = {}, Garden = {}, Restored = {} }
end

function ProfessionRules.day(now: number): number
	return math.floor(now / ProfessionRules.DaySeconds)
end

-- Rank (1..#thresholds) of `xp` on a track.
function ProfessionRules.rank(track: Professions.Track, xp: number): number
	local rank = 1
	for index, need in track.thresholds do
		if xp >= need then
			rank = index
		end
	end
	return rank
end

-- Starts a new day: today's per-target xp and outcome keys reset.
function ProfessionRules.rollDay(state: State, now: number)
	local today = ProfessionRules.day(now)
	if state.Day ~= today then
		state.Day = today
		state.Daily = {}
		state.Done = {}
	end
end

export type Award = { granted: number, reason: string?, before: number, after: number }

-- Credits `amount` xp of track `trackKey` for the verified outcome `actionKey`
-- on `target`. Never twice for one action key; never above the daily cap of
-- the target. Returns what was granted (0 with a reason when nothing).
function ProfessionRules.award(
	state: State,
	trackKey: string,
	target: string,
	actionKey: string,
	amount: number,
	now: number
): Award
	local track = Professions.ByKey[trackKey]
	if not track or type(target) ~= "string" or target == "" or type(actionKey) ~= "string" or actionKey == "" then
		return { granted = 0, reason = "invalid", before = 1, after = 1 }
	end
	local xp = state.Xp[trackKey] or 0
	local before = ProfessionRules.rank(track, xp)
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount == math.huge then
		return { granted = 0, reason = "invalid", before = before, after = before }
	end
	ProfessionRules.rollDay(state, now)
	if state.Done[actionKey] then
		return { granted = 0, reason = "duplicate", before = before, after = before }
	end
	local daily = `{trackKey}:{target}`
	local earned = state.Daily[daily] or 0
	local room = Professions.DailyCap - earned
	if room <= 0 then
		return { granted = 0, reason = "capped", before = before, after = before }
	end
	local granted = math.min(math.floor(amount), room)
	state.Xp[trackKey] = xp + granted
	state.Daily[daily] = earned + granted
	state.Done[actionKey] = true
	return { granted = granted, before = before, after = ProfessionRules.rank(track, xp + granted) }
end

-- The cosmetic title ids a rank has earned on a track (Config/Cosmetics).
function ProfessionRules.titleId(trackKey: string, kind: string): string
	return `TitleProf{trackKey}{kind}`
end

function ProfessionRules.titlesAt(trackKey: string, rank: number): { string }
	local out: { string } = {}
	for kind, need in Professions.TitleRanks :: { [string]: number } do
		if rank >= need then
			table.insert(out, ProfessionRules.titleId(trackKey, kind))
		end
	end
	table.sort(out)
	return out
end

-- Rank 2 "quality information": the outcome tells the sample quality.
function ProfessionRules.showsQuality(state: State?, trackKey: string): boolean
	local track = Professions.ByKey[trackKey]
	if not track or not state then
		return false
	end
	return ProfessionRules.rank(track, state.Xp[trackKey] or 0) >= 2
end

-- The panel view of every built track.
function ProfessionRules.view(state: State?): { TrackView }
	local out: { TrackView } = {}
	for _, track in Professions.List do
		local xp = if state then state.Xp[track.key] or 0 else 0
		local rank = ProfessionRules.rank(track, xp)
		local rewards = {}
		for index = 1, rank do
			table.insert(rewards, track.rewards[index])
		end
		table.insert(out, {
			key = track.key,
			name = track.name,
			xp = xp,
			rank = rank,
			maxRank = #track.thresholds,
			nextAt = track.thresholds[rank + 1],
			rewards = rewards,
			nextReward = track.rewards[rank + 1],
		})
	end
	return out
end

-- Ascension (canonical policy): profession xp has no power and is kept;
-- crops in progress are ordinary goods and reset like the stash.
function ProfessionRules.ascend(state: State)
	state.Garden = {}
end

return ProfessionRules
