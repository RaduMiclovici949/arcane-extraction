--!strict
-- The gold economy as a graph (0.47 C04): every way gold or value ENTERS a
-- player's hands (sources) and LEAVES the economy (sinks), with the service
-- that owns it. Data only: Util/EconomyModel reads it for the quiet-server
-- affordability model and the source-graph tests. It adds no route: every
-- entry is an existing service (0.46 baseline) or a 0.47 C addition named
-- in its `since`.
--
-- route:
--   legal    earned without a crime (Ghost stays Ghost)
--   criminal needs a crime (selling to a merchant turns a Ghost Red, F02)
--   watch    Watch duty (bounties are a share of a REAL Red player's carry,
--            so a quiet server with no criminals pays nothing: no fake
--            criminals, no flat pay)
--   sink     gold or materials leave the economy
-- quiet: works with one player on the server (no other real player needed)

export type Route = {
	id: string,
	route: "legal" | "criminal" | "watch" | "sink",
	service: string, -- owning service module (src/server/Services/<folder>/<service>)
	folder: "Common" | "Map" | "Tavern" | "Neighborhood",
	quiet: boolean,
	note: string,
	since: string?,
}

local list: { Route } = {
	-- legal sources
	{
		id = "Earn.Legal.Contracts",
		route = "legal",
		service = "ContractService",
		folder = "Common",
		quiet = true,
		note = "Daily / weekly contract gold (Config/Contracts); modeled per run",
	},
	{
		id = "Earn.Legal.Quests",
		route = "legal",
		service = "QuestService",
		folder = "Common",
		quiet = true,
		note = "One-time quest gold (Config/Quests); not counted per run",
	},
	{
		id = "Earn.Legal.Business",
		route = "legal",
		service = "BusinessService",
		folder = "Neighborhood",
		quiet = true,
		note = "Capped passive business income (EconomyRules.passiveIncome); needs a house, not counted",
	},
	{
		id = "Earn.Legal.DeepExpedition",
		route = "legal",
		service = "DeepExpeditionService",
		folder = "Map",
		quiet = true,
		note = "Deep route payout at settlement (flag DeepExpeditions); not counted",
		since = "0.47 B01",
	},
	{
		id = "Earn.Legal.Salvage",
		route = "legal",
		service = "CraftingService",
		folder = "Common",
		quiet = true,
		note = "Salvage turns extracted valuables into crafting materials (no gold)",
	},
	-- criminal sources
	{
		id = "Earn.Crime.MerchantSale",
		route = "criminal",
		service = "MerchantService",
		folder = "Map",
		quiet = true,
		note = "Selling loot to an expedition merchant (carried coins; a Ghost turns Red)",
	},
	{
		id = "Earn.Crime.Burglary",
		route = "criminal",
		service = "LootService",
		folder = "Map",
		quiet = true,
		note = "Break-in containers (Config/Jackpots residential / vault rates)",
	},
	-- Watch
	{
		id = "Earn.Watch.Bounty",
		route = "watch",
		service = "PoliceService",
		folder = "Map",
		quiet = false,
		note = "Share (< 1) of a real Red player's carry; zero on a quiet server",
	},
	{
		id = "Earn.Watch.Reputation",
		route = "watch",
		service = "WatchRankService",
		folder = "Common",
		quiet = false,
		note = "Watch ranks are cosmetic titles only (no gold)",
	},
	-- sinks
	{
		id = "Sink.Shop",
		route = "sink",
		service = "ShopService",
		folder = "Common",
		quiet = true,
		note = "Tavern / home shop; 0.47 vendor sidegrades, material sinks and bible vendor bindings",
	},
	{
		id = "Sink.Appraisal",
		route = "sink",
		service = "AppraisalService",
		folder = "Common",
		quiet = true,
		note = "Appraisal fee (Shared/Util/Appraisal)",
		since = "0.47 C03",
	},
	{
		id = "Sink.Crafting",
		route = "sink",
		service = "CraftingService",
		folder = "Common",
		quiet = true,
		note = "Recipe gold + materials, enchanting rerolls, cleansing",
	},
	{
		id = "Sink.MarketFees",
		route = "sink",
		service = "TradeService",
		folder = "Common",
		quiet = false,
		note = "1 % listing fee + 5 % sale tax (EconomyRules)",
	},
	{
		id = "Sink.VeiledExchange",
		route = "sink",
		service = "VeiledExchangeService",
		folder = "Map",
		quiet = true,
		note = "Nameless Merchant stock bought with banked gold",
	},
	{
		id = "Sink.Permits",
		route = "sink",
		service = "LootService",
		folder = "Map",
		quiet = true,
		note = "District permits (15 x region tier per expedition)",
	},
	{
		id = "Sink.ContractRerolls",
		route = "sink",
		service = "ContractService",
		folder = "Common",
		quiet = true,
		note = "Paid rerolls after the free one",
	},
	{
		id = "Sink.Sigils",
		route = "sink",
		service = "SigilService",
		folder = "Common",
		quiet = true,
		note = "Gold Restoration Sigils (A11 insurance)",
	},
}

local byId: { [string]: Route } = {}
for _, route in list do
	assert(not byId[route.id], `Duplicate earning route {route.id}`)
	byId[route.id] = table.freeze(route)
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
})
