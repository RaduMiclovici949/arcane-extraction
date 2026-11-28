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
-- Lobby tags (Tavern, Neighborhood):
--   Station  : BasePart, attribute Station = what it does. Tavern: "Stash",
--              "Quartermaster", "MapBoard", "Shop", "TravelNeighborhood".
--              Neighborhood: "HouseOffice", "Builder", "Library", "HomeShop",
--              "Stash", "TravelTavern". Walking up opens that screen
--              (client: src/client/Util/Stations).
--   HomePlot : BasePart, attribute Index (1..n). A house lot in the Neighborhood.

return table.freeze({
	Building = "Building",
	Container = "Container",
	Merchant = "Merchant",
	Channel = "Channel",
	Station = "Station",
	HomePlot = "HomePlot",
})
