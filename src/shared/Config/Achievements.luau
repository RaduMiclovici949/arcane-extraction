--!strict
-- Achievements (0.3 completion, WP7). Data only: each counts a run stat
-- (Stats.*) or the Grimoire size and is earned once. Candidate set; the 0.4
-- catalogue adds more in this shape. `title` = cosmetic title text shown on
-- the nameplate (UnlockService "Title_<id>" unlock).

export type Achievement = { id: string, displayName: string, stat: string, count: number, title: string? }

local list: { Achievement } = {
	{ id = "FirstEscape", displayName = "First Escape", stat = "Extractions", count = 1 },
	{ id = "Seasoned", displayName = "Seasoned Thief", stat = "Extractions", count = 25, title = "Seasoned" },
	{ id = "Unlucky", displayName = "Lessons Learned", stat = "Deaths", count = 10 },
	{ id = "Lawbringer", displayName = "Lawbringer", stat = "Arrests", count = 10, title = "Lawbringer" },
	{ id = "Collector", displayName = "Collector", stat = "Grimoire", count = 50, title = "Collector" },
}

local byId: { [string]: Achievement } = {}
for _, a in list do
	assert(not byId[a.id], `Duplicate achievement {a.id}`)
	byId[a.id] = table.freeze(a)
end

return table.freeze({ Version = 1, List = table.freeze(list), ById = table.freeze(byId) })
