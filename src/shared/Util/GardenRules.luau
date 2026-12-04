--!strict
-- 0.47 F professions: magical gardening (bible Gardening_Profiles, GDE-J08;
-- Config/Gardening047). Pure rules over Professions.Garden (owner
-- ProfessionService): { [slotKey] = { P = profileId, At = plantedAt } }.
--   slots     "public" (the ONE public plot slot, any hub's public garden,
--             tier <= MaxPublicTier only: founder FA-0.47-10) and "home1" ..
--             "homeN" (the home Greenhouse, Util/PropertyRooms.greenhouseSlots,
--             a profile only up to the home's facility tier)
--   growth    server clock: ready when now >= At + growth (offline too)
--   harvest   min(harvest, cap) items, the slot empties in the same step: no
--             second harvest of one planting, no offline duplication, one
--             slot per request (no simultaneous harvest)
-- A greenhouse slot beyond the current capacity (smaller home) keeps its crop
-- until harvested but takes no new seed [DEFAULT] (0.47 autonomous design).

local Gardening = require(script.Parent.Parent.Config.Gardening047)

local GardenRules = {}

export type Planting = { P: string, At: number }
export type Context = {
	where: string, -- "public" (a public garden bed) | "home" (the Greenhouse)
	greenhouseSlots: number, -- Util/PropertyRooms.greenhouseSlots
	facilityTier: number, -- Util/Relocation.facilityTier
	tierOf: (itemId: string) -> number, -- the seed item's tier (Config/Items)
	seeds: number, -- owned unbound seeds of the profile's seed item in the stash
}

function GardenRules.homeSlot(index: number): string
	return `{Gardening.GreenhousePrefix}{index}`
end

-- The slot keys usable at `where` for NEW plantings.
function GardenRules.slots(ctx: Context): { string }
	if ctx.where == "public" then
		return { Gardening.PublicSlot }
	end
	local out: { string } = {}
	for index = 1, math.max(0, math.floor(ctx.greenhouseSlots)) do
		table.insert(out, GardenRules.homeSlot(index))
	end
	return out
end

-- Is `slot` a slot of `where` (planted or not)?
function GardenRules.slotAt(slot: string, where: string): boolean
	if where == "public" then
		return slot == Gardening.PublicSlot
	end
	local index = tonumber((string.match(slot, `^{Gardening.GreenhousePrefix}(%d+)$`)))
	return index ~= nil and index >= 1 and index <= 8
end

-- Why `profileId` can't be planted in `slot` now (a Strings key), or nil.
function GardenRules.plantRefusal(
	garden: { [string]: Planting },
	slot: string,
	profileId: string,
	ctx: Context
): string?
	local profile = Gardening.ById[profileId]
	if not profile then
		return "Garden.Unknown"
	end
	if not table.find(GardenRules.slots(ctx), slot) then
		return if ctx.where == "public" then "Garden.NoSlot" else "Garden.NeedsGreenhouse"
	end
	if garden[slot] then
		return "Garden.SlotBusy"
	end
	local tier = ctx.tierOf(profile.seed)
	if ctx.where == "public" and tier > Gardening.MaxPublicTier then
		return "Garden.HomeOnly"
	end
	if ctx.where == "home" and ctx.facilityTier < tier then
		return "Garden.NeedsFacilityTier"
	end
	if ctx.seeds < profile.seedQty then
		return "Garden.NoSeed"
	end
	return nil
end

-- Seconds left (0 = ready) of a planting.
function GardenRules.remaining(planting: Planting, now: number): number
	local profile = Gardening.ById[planting.P]
	if not profile then
		return 0
	end
	return math.max(0, planting.At + profile.growth - now)
end

-- How many items a ripe planting gives (bible harvest_count, at most cap).
function GardenRules.yield(profileId: string): number
	local profile = Gardening.ById[profileId]
	return if profile then math.min(profile.harvest, profile.cap) else 0
end

-- Why `slot` can't be harvested now (Strings key) or nil.
function GardenRules.harvestRefusal(garden: { [string]: Planting }, slot: string, now: number): string?
	local planting = garden[slot]
	if not planting then
		return "Garden.Empty"
	end
	if not Gardening.ById[planting.P] then
		return "Garden.Unknown"
	end
	if GardenRules.remaining(planting, now) > 0 then
		return "Garden.NotRipe"
	end
	return nil
end

-- The profiles a garden of `where` offers: every public garden the profiles
-- of tier <= MaxPublicTier (the Hollowmere and Silverport cultivations; the
-- higher ones need a home: FA-0.47-10), the home Greenhouse every profile (its
-- facility tier decides at planting) [DEFAULT] (0.47 autonomous design: the
-- bible lists the profiles at the H / S / A public gardens only, M has none).
function GardenRules.offered(where: string, tierOf: (string) -> number): { string }
	local out: { string } = {}
	for _, profile in Gardening.List do
		if where ~= "public" or tierOf(profile.seed) <= Gardening.MaxPublicTier then
			table.insert(out, profile.id)
		end
	end
	return out
end

return GardenRules
