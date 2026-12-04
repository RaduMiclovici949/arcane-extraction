--!strict
-- 0.47 E closure OB-E-21 (founder FA-0.47-05): records when a solved
-- secret's artifact is LOST, so the secret can yield it again (rules:
-- Util/SecretCustody). Owns no save field of its own: the owed marks are
-- Quests.ItemClaims["RELOST.<itemId>"] entries in the durable claim map that
-- ExplorationService already writes (CLAIM.<id>); they survive Ascension.
--
--   settlement "SecretCustody" (durable, every place): a run that ended in
--     death or arrest marks each lost secret item the account no longer holds
--   ReservedDropService:OnReleased (Map): an owner-reserved secret item that
--     was never picked up before the run ended is lost too
--   DataService:OnReleasing (Map, 0.47 E closure OB-E-25): drops still lying
--     when their owner LEAVES are released 90 s later, with no profile left
--     to mark, so they are marked now, in the final save. If the owner comes
--     back within the grace and picks one up, holding it clears the mark
--     (below); while it lies there, Holds() keeps it from being re-yielded.
--   InventoryService:OnChanged: holding the item again (Sigil restoration,
--     a trade in) clears its mark, so nothing is owed twice
--   SecretCustodyService:Reclaimable(player, secretId): what the secret's
--     last step may give back now (ExplorationService)

local Util = script.Parent.Parent.Parent.Util
local SecretCustody = require(Util.SecretCustody)

local SecretCustodyService = {}
SecretCustodyService.OptionalDependencies = { "ReservedDropService" }

local DataService: any
local InventoryService: any
local RaidService: any
local ReservedDropService: any -- optional (Map only)

local function holder(player: Player): (string) -> boolean
	return function(itemId: string): boolean
		return InventoryService:HoldsTemplate(player, itemId)
			or (ReservedDropService ~= nil and ReservedDropService:Holds(player, itemId))
	end
end

-- Marks the loss of these items (ids). Returns the ids marked owed.
function SecretCustodyService:MarkLost(player: Player, itemIds: { string }): { string }
	local data = DataService:GetData(player)
	if not data then
		return {}
	end
	return SecretCustody.markLost(data, itemIds, holder(player))
end

-- The items of a solved secret this player may get again now.
function SecretCustodyService:Reclaimable(player: Player, secretId: string): { string }
	local data = DataService:GetData(player)
	if not data then
		return {}
	end
	return SecretCustody.reclaimable(data, secretId, holder(player))
end

function SecretCustodyService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
	ReservedDropService = registry.ReservedDropService
end

function SecretCustodyService:Start()
	RaidService:OnSettle("SecretCustody", function(player: Player, data: any, summary: any)
		if summary.outcome ~= "Died" and summary.outcome ~= "Arrested" then
			return
		end
		local ids: { string } = {}
		for _, item in summary.items or {} do
			if type(item) == "table" and type(item.id) == "string" then
				table.insert(ids, item.id)
			end
		end
		SecretCustody.markLost(data, ids, holder(player))
	end)
	if ReservedDropService then
		ReservedDropService:OnReleased(function(player: Player, templateIds: { string })
			SecretCustodyService:MarkLost(player, templateIds)
		end)
		DataService:OnReleasing(function(player: Player, data: any)
			-- the drops themselves do not count as held: they are about to go
			SecretCustody.markLost(data, ReservedDropService:LyingFor(player), function(itemId: string): boolean
				return InventoryService:HoldsTemplate(player, itemId)
			end)
		end)
	end
	InventoryService:OnChanged(function(player: Player)
		local data = DataService:GetData(player)
		if data then
			SecretCustody.clearHeld(data, function(itemId: string): boolean
				return InventoryService:HoldsTemplate(player, itemId)
			end)
		end
	end)
end

return SecretCustodyService
