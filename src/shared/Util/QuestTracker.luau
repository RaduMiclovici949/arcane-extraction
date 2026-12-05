--!strict
-- 0.48 WP03 single primary tracker (PX02-30, PX02-34; Bible §13 "large quest
-- catalogue: primary tracker"). Pure: QuestController / MenuTabs draw with it,
-- tests pin it. One quest is highlighted by default; its waypoint is the only
-- marker shown (optional discovery stays one tap away in the quest window).
--
-- Order: the first pinned active quest (the player's own choice), else the
-- active quest with the lowest relevance tier (Introductory < Regional <
-- Optional < Profession < Advanced), else the one closest to done, ties on
-- the stable id. Deterministic: the same inputs always give the same answer.

local QuestTracker = {}

export type Active = {
	id: string,
	progress: number,
	required: number,
	tier: string?, -- QuestCopy tier (nil = Optional)
}

local RANK: { [string]: number } = { Introductory = 1, Regional = 2, Optional = 3, Profession = 4, Advanced = 5 }

function QuestTracker.rank(tier: string?): number
	return RANK[tier or "Optional"] or 3
end

-- The highlighted quest id among `active` (nil when nothing is active).
function QuestTracker.primary(active: { Active }, pins: { string }): string?
	for _, pin in pins do
		for _, entry in active do
			if entry.id == pin then
				return pin
			end
		end
	end
	local best: Active? = nil
	local function left(entry: Active): number
		return math.max(0, entry.required - entry.progress)
	end
	for _, entry in active do
		if not best then
			best = entry
		else
			local b = best :: Active
			local ra, rb = QuestTracker.rank(entry.tier), QuestTracker.rank(b.tier)
			if ra < rb or (ra == rb and (left(entry) < left(b) or (left(entry) == left(b) and entry.id < b.id))) then
				best = entry
			end
		end
	end
	return if best then best.id else nil
end

-- The quest's state for its dialogue line (QuestCopy.line).
function QuestTracker.state(active: boolean, progress: number?, required: number?, done: boolean?): string
	if done then
		return "done"
	elseif not active then
		return "offer"
	elseif (progress or 0) >= (required or 1) then
		return "ready"
	end
	return "active"
end

return table.freeze(QuestTracker)
