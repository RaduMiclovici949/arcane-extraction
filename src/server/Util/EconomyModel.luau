--!strict
-- Quiet-server economy model (0.47 C04). Pure, unit-tested; reads only
-- config (Config/Shops, Config/Player, Config/Contracts, Config/Crafting,
-- Config/EarningRoutes). A MODEL for provisional prices, not live tuning:
-- final calibration is 0.65.
--
-- Question it answers: on a server with one player (no traders, no
-- criminals to arrest), after a death, how many runs of LEGAL earnings buy
-- back the starter-equivalent kit at Tavern prices? Only quiet legal routes
-- are counted, and only the contract board among them (quests pay once,
-- business income needs a house): a deliberately low estimate.
-- The free starter kit (Config/Player.FreeClaims.StarterKit, cooldown 0)
-- always lets a player re-enter at once; buying the unbound kit is the
-- "own your gear" path this model prices.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Shared.Config
local Shops = require(Config.Shops)
local PlayerConfig = require(Config.Player)
local Contracts = require(Config.Contracts)
local Crafting = require(Config.Crafting)
local EarningRoutes = require(Config.EarningRoutes)

local EconomyModel = {}

EconomyModel.RunsPerDay = 6 -- [DEFAULT] (0.47 autonomous design) quiet-server play session
EconomyModel.TargetRuns = 5 -- [DEFAULT] (0.47 autonomous design) re-buy within this many runs

-- Tavern price of the starter kit's templates bought unbound (nil if one
-- of them is not sold in the Tavern).
function EconomyModel.starterKitCost(): number?
	local total = 0
	for _, grant in PlayerConfig.FreeClaims.StarterKit.items do
		local offer = Shops.TavernById[grant.templateId]
		if not offer then
			return nil
		end
		total += offer.price
	end
	return total
end

local function meanGold(category: string, tier: number): number
	local sum, count = 0, 0
	for _, template in Contracts.List do
		if template.category == category and template.tier == tier and template.reward.gold > 0 then
			sum += template.reward.gold
			count += 1
		end
	end
	return if count > 0 then sum / count else 0
end

-- Legal gold per run on a quiet server at region tier 1: the expected
-- contract gold per day (daily offers + weekly offers / 7, mean reward of
-- the tier's templates) spread over RunsPerDay runs.
function EconomyModel.legalGoldPerRun(runsPerDay: number?): number
	local perDay = Contracts.Offers.Daily * meanGold("Daily", 1) + Contracts.Offers.Weekly * meanGold("Weekly", 1) / 7
	return perDay / (runsPerDay or EconomyModel.RunsPerDay)
end

-- Runs needed to afford `cost` from `startGold` at `perRun` gold per run.
function EconomyModel.runsToAfford(cost: number, perRun: number, startGold: number?): number
	local missing = cost - (startGold or 0)
	if missing <= 0 then
		return 0
	end
	if perRun <= 0 then
		return math.huge
	end
	return math.ceil(missing / perRun)
end

-- Gold-equivalent cost of crafting a template (recipe gold + materials at
-- Crafting.goldPerMaterial), the cheapest recipe making it; nil = no recipe.
function EconomyModel.craftCost(templateId: string): number?
	local best: number? = nil
	for _, recipe in Crafting.Recipes :: { [string]: any } do
		if recipe.output == templateId then
			local cost = recipe.gold or 0
			for _, count in recipe.materials or {} do
				cost += count * Crafting.goldPerMaterial
			end
			cost /= math.max(1, recipe.count or 1)
			if not best or cost < best then
				best = cost
			end
		end
	end
	return best
end

-- Gold-equivalent price of a shop offer (gold + its materials).
function EconomyModel.offerCost(offer: Shops.Offer): number
	local cost = offer.price
	local materials: { [string]: number } = offer.materials or {}
	for _, count in materials do
		cost += count * Crafting.goldPerMaterial
	end
	return cost
end

-- Routes by kind, optionally quiet-server only.
function EconomyModel.routes(kind: string, quietOnly: boolean?): { EarningRoutes.Route }
	local out = {}
	for _, route in EarningRoutes.List do
		if route.route == kind and (not quietOnly or route.quiet) then
			table.insert(out, route)
		end
	end
	return out
end

return EconomyModel
