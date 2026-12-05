--!strict
-- Owned Paths, the Essence Archive, lineage tickets and shard redemption
-- (0.46 WP16; Config/Identity). Pure rules on a save's `Identity`:
--   Identity.Paths   = { [pathId] = mastery XP } for owned Paths that aren't
--                      active (the active Path's XP stays in PathXP)
--   Identity.Archive = { { Lineage = id, Pending = true? } } saved lineages;
--                      at most one Pending entry (waiting for a free slot)
--   Identity.Tickets = earned lineage roll tickets

local Lineages = require(game:GetService("ReplicatedStorage").Shared.Config.Lineages)
local Paths = require(game:GetService("ReplicatedStorage").Shared.Config.Paths)
local IdentityConfig = require(game:GetService("ReplicatedStorage").Shared.Config.Identity)

local IdentityRules = {}

-- Archive slots: 2 + paid slots + 1 at Ascension ranks 2/4/6/8/10, max 48
-- (FA-0.48-04: with the active lineage, 49 = every unique lineage).
function IdentityRules.archiveCapacity(paidSlots: number, rank: number): number
	local slots = IdentityConfig.ArchiveBase + math.max(0, paidSlots)
	for _, at in IdentityConfig.ArchiveRankSlots do
		if rank >= at then
			slots += 1
		end
	end
	return math.min(IdentityConfig.ArchiveMax, slots)
end

local function saved(identity: any): number
	local n = 0
	for _, entry in identity.Archive do
		if not entry.Pending then
			n += 1
		end
	end
	return n
end

function IdentityRules.pending(identity: any): (number?, string?)
	for index, entry in identity.Archive do
		if entry.Pending then
			return index, entry.Lineage
		end
	end
	return nil, nil
end

-- Is this lineage already the active one or saved/pending in the archive?
function IdentityRules.ownsLineage(identity: any, lineageId: string): boolean
	if identity.Lineage == lineageId then
		return true
	end
	for _, entry in identity.Archive do
		if entry.Lineage == lineageId then
			return true
		end
	end
	return false
end

-- Adds a newly obtained lineage. Returns "archived" | "pending" | "duplicate"
-- | "blocked" (a pending claim must be resolved first).
function IdentityRules.addLineage(identity: any, lineageId: string, capacity: number): string
	if IdentityRules.ownsLineage(identity, lineageId) then
		return "duplicate"
	end
	if IdentityRules.pending(identity) then
		return "blocked"
	end
	if saved(identity) < capacity then
		table.insert(identity.Archive, { Lineage = lineageId })
		return "archived"
	end
	table.insert(identity.Archive, { Lineage = lineageId, Pending = true })
	return "pending"
end

-- Resolves the pending claim: replace archive entry `replaceIndex` with it, or
-- discard it (replaceIndex = 0). Returns true when done.
function IdentityRules.resolvePending(identity: any, replaceIndex: number): boolean
	local index = IdentityRules.pending(identity)
	if not index then
		return false
	end
	local entry = identity.Archive[index]
	if replaceIndex == 0 then
		table.remove(identity.Archive, index)
		return true
	end
	local target = identity.Archive[replaceIndex]
	if not target or target.Pending then
		return false
	end
	target.Lineage = entry.Lineage
	table.remove(identity.Archive, index)
	return true
end

-- Makes archive entry `index` the active lineage; the old one takes its slot.
function IdentityRules.switchLineage(identity: any, index: number): boolean
	local entry = identity.Archive[index]
	if not entry or entry.Pending or identity.Lineage == "" then
		return false
	end
	entry.Lineage, identity.Lineage = identity.Lineage, entry.Lineage
	return true
end

function IdentityRules.ownsPath(identity: any, pathId: string): boolean
	return identity.Path == pathId or identity.Paths[pathId] ~= nil
end

-- Unlocks a further Path (kept with 0 mastery until switched to).
function IdentityRules.unlockPath(identity: any, pathId: string): boolean
	if not Paths.ById[pathId] or not identity.PathChosen or IdentityRules.ownsPath(identity, pathId) then
		return false
	end
	identity.Paths[pathId] = 0
	return true
end

-- Makes an owned Path active; each Path keeps its own mastery XP.
function IdentityRules.switchPath(identity: any, pathId: string): boolean
	if identity.Path == pathId or identity.Paths[pathId] == nil then
		return false
	end
	identity.Paths[identity.Path] = identity.PathXP
	identity.PathXP = identity.Paths[pathId]
	identity.Paths[pathId] = nil
	identity.Path = pathId
	return true
end

-- Paths this identity doesn't own (the random unlock's pool; MON.4 odds = 1/#).
function IdentityRules.unownedPaths(identity: any): { string }
	local list = {}
	for _, path in Paths.List do
		if not IdentityRules.ownsPath(identity, path.id) then
			table.insert(list, path.id)
		end
	end
	return list
end

-- A07 gameplay roll: rarity by gameplayOdds (45/30/16/7/2), then a uniform
-- lineage of that rarity. `premium` uses premiumOdds (paid rolls).
function IdentityRules.rollLineage(rng: Random, premium: boolean): string
	local byRarity: { [string]: { string } } = {}
	local weights: { [string]: number } = {}
	local order: { string } = {}
	for _, lineage in Lineages.List do
		local odds = if premium then lineage.premiumOdds else lineage.gameplayOdds
		if odds > 0 then
			if not byRarity[lineage.rarity] then
				byRarity[lineage.rarity] = {}
				weights[lineage.rarity] = odds
				table.insert(order, lineage.rarity)
			end
			table.insert(byRarity[lineage.rarity], lineage.id)
		end
	end
	local total = 0
	for _, rarity in order do
		total += weights[rarity]
	end
	local pick = rng:NextNumber() * total
	local chosen = order[#order]
	for _, rarity in order do
		pick -= weights[rarity]
		if pick < 0 then
			chosen = rarity
			break
		end
	end
	local pool = byRarity[chosen]
	return pool[rng:NextInteger(1, #pool)]
end

function IdentityRules.shardCost(lineageId: string): number?
	local lineage = Lineages.ById[lineageId]
	return lineage and IdentityConfig.ShardCost[lineage.rarity]
end

return IdentityRules
