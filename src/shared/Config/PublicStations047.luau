--!strict
-- 0.47 F housing (bible F02/F03, Data/Public_Station_Bindings_12.json): the
-- twelve public stations, a Workshop, a Cauldron and a Research desk in each
-- neighborhood hub. Each stands at its site (Config/HomeSites047: Workshop and
-- Cauldron in the Community workshop GDE.Site.<R>.HOME.3, Research in the
-- Reading room GDE.Site.<R>.HOME.4) as a physical anchor part (attribute
-- PublicStation = id) that the server checks the player is near.
--
-- Founder FA-0.47-10 (overrides the bible's blanket public_fallback):
-- public stations never replace property ownership. They serve ONLY content
-- tagged `access = "public"` (recipes in Config/Crafting, research in wave 2):
--   * basic content: station / output tier <= MaxPublicTier (2), or
--   * content mandatory for progression or a quest (`mandatory = true`).
-- Everything else is `access = "home"` (the default): tier 3-4 recipes and
-- research, boss material recipes, commissions and masterwork upgrades,
-- tier >= 3 tome inscriptions. Those need the player's own home facility at
-- the required level (M8.17) and are refused here.
-- One job slot per player across all public stations (Crafting.Jobs key
-- `JobSlot`), no research queue. No house or property needed; the hub's
-- tier gate is the relocation level gate (Config/Housing) [DEFAULT].
-- Shared/Util/PublicStations decides; CraftingService applies it.

export type Station = {
	id: string, -- bible id SP.Public.<R>.<Kind>
	region: string,
	hub: string, -- neighborhood site id (Config/Housing siteId)
	site: string, -- GDE.Site.<R>.HOME.n (Config/HomeSites047)
	kind: string, -- "Workshop" | "Cauldron" | "Research"
	tier: number,
	anchor: string, -- bible interaction anchor id
	level: number, -- the facility level it stands for (M8.17: 1 -> tier <= 2)
}

local HUBS: { [string]: { hub: string, tier: number } } = {
	H = { hub = "H.HOME", tier = 1 },
	S = { hub = "S.HOME", tier = 2 },
	M = { hub = "M.HOME", tier = 3 },
	A = { hub = "A.HOME", tier = 4 },
}

local list: { Station } = {}
for _, region in { "H", "S", "M", "A" } do
	local hub = HUBS[region]
	for _, kind in { "Workshop", "Cauldron", "Research" } do
		local id = `SP.Public.{region}.{kind}`
		table.insert(list, {
			id = id,
			region = region,
			hub = hub.hub,
			site = `GDE.Site.{region}.HOME.{if kind == "Research" then 4 else 3}`,
			kind = kind,
			tier = hub.tier,
			anchor = `{id}.Anchor`,
			level = 1, -- FA-0.47-10: public = basic facility (tier <= 2) everywhere [DEFAULT]
		})
	end
end

local byId: { [string]: Station } = {}
for _, station in list do
	byId[station.id] = table.freeze(station)
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
	MaxPublicTier = 2, -- FA-0.47-10 basic content
	JobSlot = "PublicStation", -- Crafting.Jobs key: one public job per player
	Reach = 14, -- studs from the anchor part (server checked) [DEFAULT]
	AccessClasses = table.freeze({ "public", "home" }),
})
