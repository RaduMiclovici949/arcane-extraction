--!strict
-- Cross-server list of showcased estates (0.46 WP11: FD42.40.b property
-- directory, CAT.nb.4 public showcase). Only estates whose owner opted in
-- (Estate.Showcase) are listed, and only fixed facts (display name, house,
-- themes, counts): no player-typed text (M8.14).
-- Live: a MemoryStore sorted map (entries expire unless the owner's
-- neighborhood server refreshes them). Studio / tests: in-memory, so
-- nothing touches real stores. Every live call is protected; a failure
-- shows the last good list.

local MemoryStoreService = game:GetService("MemoryStoreService")
local RunService = game:GetService("RunService")

local ShowcaseStore = {}
ShowcaseStore.UseMemory = RunService:IsStudio()

local MAP_NAME = "EstateShowcase1"
local TTL = 600 -- seconds an entry lives without a refresh
local CACHE = 15 -- seconds a fetched list is reused
local LIMIT = 100

local memory: { [string]: any } = {}
local cached: { any } = {}
local cachedAt = -math.huge
local map: any = nil

local function sortedMap(): any
	if not map then
		map = MemoryStoreService:GetSortedMap(MAP_NAME)
	end
	return map
end

-- Adds or refreshes an estate's row (row.userId is the key).
function ShowcaseStore.put(row: { userId: number, [string]: any })
	local key = tostring(row.userId)
	if ShowcaseStore.UseMemory then
		memory[key] = table.clone(row)
		return
	end
	pcall(function()
		sortedMap():SetAsync(key, row, TTL)
	end)
end

function ShowcaseStore.remove(userId: number)
	local key = tostring(userId)
	if ShowcaseStore.UseMemory then
		memory[key] = nil
		return
	end
	pcall(function()
		sortedMap():RemoveAsync(key)
	end)
end

-- Every listed estate (may yield live; cached for a few seconds).
function ShowcaseStore.list(): { any }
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

return ShowcaseStore
