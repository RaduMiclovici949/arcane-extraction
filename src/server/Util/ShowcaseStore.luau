--!strict
-- Cross-server list of showcased estates (0.46 WP11: FD42.40.b property
-- directory, CAT.nb.4 public showcase). Only estates whose owner opted in
-- (Estate.Showcase) are listed, and only fixed facts (display name, house,
-- themes, counts): no player-typed text (M8.14).
-- Live: a MemoryStore sorted map (entries expire unless the owner's
-- neighborhood server refreshes them). Studio / tests: in-memory, so
-- nothing touches real stores. Every live call is protected; a failure
-- shows the last good list.
-- 0.47 H02: ShowcaseStore.open(name, ttl) gives another list with the same
-- rules (the property exhibitions, Util/ExhibitionRules); the module
-- functions below are the estate showcase list, unchanged.

local MemoryStoreService = game:GetService("MemoryStoreService")
local RunService = game:GetService("RunService")

local ShowcaseStore = {}
ShowcaseStore.UseMemory = RunService:IsStudio()

local CACHE = 15 -- seconds a fetched list is reused
local LIMIT = 100

export type Store = {
	put: (row: { userId: number, [string]: any }) -> (),
	remove: (userId: number) -> (),
	list: () -> { any },
	-- atomic change of one row (live: UpdateAsync); `change(old) -> new?`
	update: (userId: number, change: (any) -> any) -> boolean,
}

function ShowcaseStore.open(mapName: string, ttl: number): Store
	local memory: { [string]: any } = {}
	local cached: { any } = {}
	local cachedAt = -math.huge
	local map: any = nil

	local function sortedMap(): any
		if not map then
			map = MemoryStoreService:GetSortedMap(mapName)
		end
		return map
	end

	local store = {}

	-- Adds or refreshes a row (row.userId is the key).
	function store.put(row: { userId: number, [string]: any })
		local key = tostring(row.userId)
		if ShowcaseStore.UseMemory then
			memory[key] = table.clone(row)
			return
		end
		pcall(function()
			sortedMap():SetAsync(key, row, ttl)
		end)
	end

	function store.remove(userId: number)
		local key = tostring(userId)
		if ShowcaseStore.UseMemory then
			memory[key] = nil
			return
		end
		pcall(function()
			sortedMap():RemoveAsync(key)
		end)
	end

	-- Every listed row (may yield live; cached for a few seconds).
	function store.list(): { any }
		if ShowcaseStore.UseMemory then
			local rows = {}
			for _, row in memory do
				table.insert(rows, table.clone(row))
			end
			return rows
		end
		if os.clock() - cachedAt < CACHE then
			return cached
		end
		local ok, entries = pcall(function()
			return sortedMap():GetRangeAsync(Enum.SortDirection.Ascending, LIMIT)
		end)
		if ok and type(entries) == "table" then
			local rows = {}
			for _, entry in entries do
				if type(entry) == "table" and type(entry.value) == "table" then
					table.insert(rows, entry.value)
				end
			end
			cached, cachedAt = rows, os.clock()
		end
		return cached
	end

	function store.update(userId: number, change: (any) -> any): boolean
		local key = tostring(userId)
		if ShowcaseStore.UseMemory then
			local new = change(memory[key])
			if new ~= nil then
				memory[key] = new
			end
			return true
		end
		local ok = pcall(function()
			sortedMap():UpdateAsync(key, change, ttl)
		end)
		return ok
	end

	return store :: Store
end

-- The estate showcase list (0.46).
local showcase = ShowcaseStore.open("EstateShowcase1", 600) -- 600 s: an entry lives without a refresh
ShowcaseStore.put = showcase.put
ShowcaseStore.remove = showcase.remove
ShowcaseStore.list = showcase.list

return ShowcaseStore
