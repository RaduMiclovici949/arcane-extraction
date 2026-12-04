--!strict
-- 0.47 H02 community restorations GDE.Community.<R> (Config/Social047).
-- Pure, unit-tested. One aggregate per region and cycle (a UTC week):
--   Entry = { users = { [userId string] = { contribution keys } }, total, reached }
-- A contribution is one distinct verified restoration receipt or survey
-- point of one character, in that region. At most PerCharacter count per
-- character per cycle. The goal scales with the contributors (solo
-- alternative): required = clamp(PerParticipant x contributors, MinRequired,
-- Goal). Once reached the cycle closes (later work keeps only its own
-- ordinary reward). Only contributors are ever paid (no idle reward), once
-- per cycle (receipt comm:<R>:<cycle>). Never required for progression.

local Shared = game:GetService("ReplicatedStorage").Shared
local Social = require(Shared.Config.Social047)
local Regions = require(Shared.Config.Regions)

local CommunityRules = {}

export type Entry = { users: { [string]: { string } }, total: number, reached: boolean }

local Tuning = Social.Community
CommunityRules.MaxKeyLength = 80

function CommunityRules.cycle(now: number): number
	return math.floor(now / Tuning.CycleSeconds)
end

function CommunityRules.empty(): Entry
	return { users = {}, total = 0, reached = false }
end

-- A stored value back into a well-formed entry (anything malformed = empty).
function CommunityRules.read(value: any): Entry
	local entry = CommunityRules.empty()
	if type(value) ~= "table" or type(value.users) ~= "table" then
		return entry
	end
	for userId, keys in value.users do
		if type(userId) == "string" and type(keys) == "table" then
			local list = {}
			for _, key in keys do
				if type(key) == "string" and #list < Tuning.PerCharacter then
					table.insert(list, key)
				end
			end
			entry.users[userId] = list
			entry.total += #list
		end
	end
	entry.reached = value.reached == true
	return entry
end

function CommunityRules.contributors(entry: Entry): number
	local n = 0
	for _, keys in entry.users do
		if #keys > 0 then
			n += 1
		end
	end
	return n
end

-- Receipts needed this cycle for these contributors (solo scaling).
function CommunityRules.required(contributors: number): number
	return math.clamp(Tuning.PerParticipant * contributors, Tuning.MinRequired, Tuning.Goal)
end

-- Adds one contribution in place. Returns (accepted, why?) where why is a
-- Config/Strings key.
function CommunityRules.contribute(entry: Entry, userId: number, key: string): (boolean, string?)
	if type(key) ~= "string" or #key == 0 or #key > CommunityRules.MaxKeyLength then
		return false, "Community047.Invalid"
	end
	if entry.reached then
		return false, "Community047.Closed"
	end
	local id = tostring(userId)
	local mine = entry.users[id] or {}
	if table.find(mine, key) then
		return false, "Community047.Duplicate"
	end
	if #mine >= Tuning.PerCharacter then
		return false, "Community047.Capped"
	end
	table.insert(mine, key)
	entry.users[id] = mine
	entry.total += 1
	if entry.total >= CommunityRules.required(CommunityRules.contributors(entry)) then
		entry.reached = true
	end
	return true, nil
end

-- May this character be paid for this cycle? (a contributor of a reached goal)
function CommunityRules.payable(entry: Entry, userId: number): boolean
	local mine = entry.users[tostring(userId)]
	return entry.reached and mine ~= nil and #mine > 0
end

function CommunityRules.mine(entry: Entry, userId: number): number
	local mine = entry.users[tostring(userId)]
	return if mine then #mine else 0
end

function CommunityRules.storeKey(region: string, cycle: number): string
	return `{region}:{cycle}`
end

function CommunityRules.receiptKey(region: string, cycle: number): string
	return `comm:{region}:{cycle}`
end

-- Contribution keys (distinct per character): a committed restoration
-- receipt, or one survey point.
function CommunityRules.restorationKey(receiptKey: string): string
	return string.sub(`r:{receiptKey}`, 1, CommunityRules.MaxKeyLength)
end
function CommunityRules.surveyKey(pointId: string): string
	return string.sub(`s:{pointId}`, 1, CommunityRules.MaxKeyLength)
end

-- The region a contribution belongs to: the map's region, or the
-- neighborhood's (H.HOME -> H). nil = no community there (the Tavern).
function CommunityRules.regionOf(kind: string, mapId: string?, neighborhoodId: string?): string?
	if kind == "Map" and mapId then
		local region = Regions.ByMapId[mapId]
		return if region and Social.CommunityByRegion[region.id] then region.id else nil
	elseif kind == "Neighborhood" and neighborhoodId then
		local id = string.match(neighborhoodId, "^(%u)%.HOME$")
		return if id and Social.CommunityByRegion[id] then id else nil
	end
	return nil
end

return table.freeze(CommunityRules)
