--!strict
-- Resolves legacy ids through Config/IdCrosswalk (Update 0.3 WP1).
--
--   StableIds.status("quest", "FishingForDinner") -> "retired"
--   StableIds.status("quest", "MayorsLedger")     -> "identity" (unchanged id)
--   StableIds.region("Map1") -> "H";  StableIds.region("Map2") -> nil (pending)
--
-- Anything that needs a verified target gets nil for pending/unknown ids
-- (fail closed). Retired ids still count as valid history.

local IdCrosswalk = require(script.Parent.Parent.Config.IdCrosswalk)

export type Status = "identity" | "bound" | "pending" | "retired" | "legacyOnly"

local StableIds = {}

function StableIds.status(kind: string, id: string): Status
	local entry = IdCrosswalk.Index[kind] and IdCrosswalk.Index[kind][id]
	return if entry then entry.status else "identity"
end

-- Is this id offered/obtainable today? (identity or bound)
function StableIds.isActive(kind: string, id: string): boolean
	local status = StableIds.status(kind, id)
	return status == "identity" or status == "bound"
end

-- Region id of a runtime map id, only when the binding is verified.
function StableIds.region(mapId: string): string?
	local entry = IdCrosswalk.Index.map and IdCrosswalk.Index.map[mapId]
	if entry and entry.status == "bound" then
		return entry.target
	end
	return nil
end

function StableIds.version(): number
	return IdCrosswalk.Version
end

return StableIds
