--!strict
-- 0.47 H02: the cross-server community restoration aggregates
-- (Util/CommunityRules entries), one MemoryStore sorted-map entry per region
-- and cycle, changed only through UpdateAsync (atomic across servers).
-- Same pattern as HubBountyService / ShowcaseStore: Studio (and tests) use an
-- in-memory map for this server only. Live, every call is protected and
-- FAILS CLOSED: a MemoryStore failure means the contribution is not counted
-- and nothing is paid (never a local stand-in that could pay twice).

local MemoryStoreService = game:GetService("MemoryStoreService")
local RunService = game:GetService("RunService")

local CommunityRules = require(script.Parent.CommunityRules)
local Social = require(game:GetService("ReplicatedStorage").Shared.Config.Social047)

local CommunityStore = {}
CommunityStore.UseMemory = RunService:IsStudio()
CommunityStore.MapName = "AE_Community047"
-- entries outlive their cycle so late contributors can still be paid
CommunityStore.Expires = 2 * Social.Community.CycleSeconds + 3600

local memory: { [string]: any } = {}
local map: any = nil

local function sortedMap(): any
	if not map then
		map = MemoryStoreService:GetSortedMap(CommunityStore.MapName)
	end
	return map
end

-- Tests: replace the live map (e.g. one that fails) and clear memory.
function CommunityStore.reset(fake: any?)
	memory = {}
	map = fake
end

-- Applies `change(entry) -> (keep: boolean, result)` atomically. Returns
-- (ok, result, entry). ok = false: the store failed (fail closed).
function CommunityStore.update(
	key: string,
	change: (CommunityRules.Entry) -> (boolean, any)
): (boolean, any, CommunityRules.Entry?)
	if CommunityStore.UseMemory then
		local entry = CommunityRules.read(memory[key])
		local keep, result = change(entry)
		if keep then
			memory[key] = entry
		end
		return true, result, entry
	end
	local result: any, final: CommunityRules.Entry? = nil, nil
	local ok = pcall(function()
		sortedMap():UpdateAsync(key, function(old: any)
			local entry = CommunityRules.read(old)
			local keep
			keep, result = change(entry)
			final = entry
			return if keep then entry else nil -- nil = leave the stored value alone
		end, CommunityStore.Expires)
	end)
	if not ok then
		return false, nil, nil
	end
	return true, result, final
end

-- Reads one entry. ok = false: the store failed (fail closed).
function CommunityStore.get(key: string): (boolean, CommunityRules.Entry?)
	if CommunityStore.UseMemory then
		return true, CommunityRules.read(memory[key])
	end
	local ok, value = pcall(function()
		return sortedMap():GetAsync(key)
	end)
	if not ok then
		return false, nil
	end
	return true, CommunityRules.read(value)
end

return CommunityStore
