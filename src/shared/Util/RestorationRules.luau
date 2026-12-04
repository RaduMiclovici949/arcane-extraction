--!strict
-- 0.47 F professions: artifact restoration (bible Restoration_Profiles_40,
-- GDE-J06; Config/Restoration047). Pure: the site bench (ServiceDeskService,
-- carried items) and the home Workshop (GardenService, stash items; founder
-- FA-0.47-11) decide with it, the windows list with it, Lune tests pin it.
--   * one service = ONE condition grade up (Restoration047.Restorable:
--     D -> W -> F), the same item (same UID), never a replica or a reroll
--   * inputs: `inputQty` x the profile's `input` + the fee
--   * fee = max(bible fee_candidate, vendor gain of the grade + 1): the cost
--     is always above what a merchant pays more afterwards
--   * unidentified items are appraised first (FA-0.47-07); bound items are
--     never restored (no vendor value to protect, not collectibles)

local Restoration = require(script.Parent.Parent.Config.Restoration047)
local ItemRules = require(script.Parent.ItemRules)

local RestorationRules = {}

export type ItemLike = { uid: string, id: string, c: string?, u: boolean?, bound: boolean? }

-- The grade a restoration gives `item` (nil = nothing to restore).
function RestorationRules.nextGrade(item: ItemLike): string?
	return Restoration.Restorable[item.c or "F"]
end

-- Vendor gain of one restoration (merchant price after - before).
function RestorationRules.gain(item: ItemLike): number
	local nextCode = RestorationRules.nextGrade(item)
	if not nextCode then
		return 0
	end
	local before = ItemRules.sellPrice(item :: any) or 0
	local after = ItemRules.sellPrice({ id = item.id, c = nextCode } :: any) or 0
	return math.max(0, after - before)
end

-- The fee of restoring `item` at `profile`.
function RestorationRules.fee(profile: Restoration.Profile, item: ItemLike): number
	return math.max(profile.fee, RestorationRules.gain(item) + 1)
end

export type State = {
	inputs: number, -- owned unbound `profile.input` items (bag or stash, by place)
	gold: number,
}

-- Why `item` can't be restored at `profile` (Strings key), or nil.
function RestorationRules.refusal(profile: Restoration.Profile, item: ItemLike?, s: State): string?
	if not item then
		return "Restoration.NotOwned"
	end
	if Restoration.ByItem[item.id] ~= profile then
		return "Restoration.NotEligible"
	end
	if item.bound then
		return "Restoration.NotEligible"
	end
	if item.u then
		return "Restoration.Unidentified"
	end
	if not RestorationRules.nextGrade(item) then
		return "Restoration.NothingToRestore"
	end
	if s.inputs < profile.inputQty then
		return "Restoration.NeedsInput"
	end
	if s.gold < RestorationRules.fee(profile, item) then
		return "Restoration.NeedsGold"
	end
	return nil
end

-- Receipt key of restoring `item` from its current grade at `profile`.
function RestorationRules.receiptKey(profile: Restoration.Profile, item: ItemLike): string
	return `{profile.receipt}:{item.uid}:{item.c or "F"}`
end

-- The profiles the home Workshop of a house in `region` serves (the house's
-- neighborhood region; founder FA-0.47-11 moved stash restoration home).
function RestorationRules.workshopProfiles(region: string): { Restoration.Profile }
	local out: { Restoration.Profile } = {}
	for _, profile in Restoration.List do
		if profile.region == region then
			table.insert(out, profile)
		end
	end
	return out
end

-- OB-F-28: is a restoration cache due for this searcher? `count` = their
-- committed services at the cache's profile, `claimed` = the service count
-- the cache last answered (Professions.Restored[cacheKey]), `holds` = they
-- hold the piece (bag / stash / reserved drop). One piece per committed
-- service instance: returns the instance count it answers, or nil.
function RestorationRules.cacheKey(cache: Restoration.Cache): string
	return `cache:{cache.source}`
end

function RestorationRules.cacheDue(_cache: Restoration.Cache, count: number, claimed: number, holds: boolean): number?
	if holds or count < 1 or count <= claimed then
		return nil
	end
	return count
end

return RestorationRules
