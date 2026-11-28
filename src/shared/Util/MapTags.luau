--!strict
-- CollectionService tags that map builders put on instances in Studio.
-- Services find map content by tag, so a real map built by hand works the
-- same as the generated test map.
--
--   Building : Model, attribute BuildingType (Config/MapBuildings), child BasePart "Door"
--   Container: BasePart, attribute ContainerType (Config/LootTables), inside a Building
--   Merchant : BasePart (or Model with PrimaryPart) where valuables are sold
--   Channel  : BasePart, extraction portal
--
-- Tavern (lobby) tags:
--   TavernStation : BasePart, attribute Station = "Stash" | "Quartermaster" |
--                   "MapBoard" | "Shop". Walking up to it opens that screen.

return table.freeze({
	Building = "Building",
	Container = "Container",
	Merchant = "Merchant",
	Channel = "Channel",
	TavernStation = "TavernStation",
})
