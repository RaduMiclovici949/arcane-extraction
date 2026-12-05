--!strict
-- 0.48 founder amendment (Home lane): what a home is for and where the
-- player stands, from the HomeSnapshot (HouseService) only. Pure, display
-- facts only; HouseService / BuildingService / ResearchService decide.
--   HomeOverview.facilities(home) -> the home facilities (Workshop, Cauldron,
--       Library, Greenhouse, ...) with built / level / can build / why not
--   HomeOverview.steps(home)      -> the path from "no house" to a working
--       home (FA-0.47-11: house ownership unlocks crafting, gardening,
--       research and restoration), each done or not
--   HomeOverview.next(home)       -> the first step not done (nil = all done)
-- `home` nil = not at home (the Tavern / a map): no facts, nothing done.
-- Text is Strings keys + args.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Buildings = require(Shared.Config.Buildings) :: any
local Houses = require(Shared.Config.Houses)
local Housing = require(Shared.Config.Housing)
local FeatureFlags = require(Shared.Util.FeatureFlags)

export type Line = { key: string, args: { [string]: any } }
export type Facility = {
	building: string,
	name: string,
	what: string, -- Strings key: what it unlocks
	station: string, -- Strings key: where it stands / how you use it
	built: boolean,
	level: number,
	maxLevel: number,
	minTier: number,
	cost: number, -- build (level 1) or the next upgrade
	blocked: Line?, -- why it can't be built / upgraded now (nil = it can)
}
export type Step = { id: string, key: string, args: { [string]: any }, done: boolean }

local HomeOverview = {}

-- The facilities the Home page explains, in reading order: the four FA-0.47-11
-- home services first, then the other stations.
HomeOverview.Facilities = table.freeze({
	"WandWorkshop",
	"CauldronHut",
	"ArcaneLibrary",
	"HerbGarden",
	"EnchantingTable",
	"StorageCellar",
	"PracticeYard",
	"BroomShed",
	"TeleportCircle",
	"Observatory",
	"Treasury",
})

local function levelOf(home: any, building: string): number
	for _, view in (home and home.buildings) or {} do
		if view.type == building then
			return view.level or 1
		end
	end
	return 0
end

local function facilityTier(home: any): number
	if not home then
		return 0
	end
	return home.facilityTier or home.houseTier or 0
end

function HomeOverview.facilities(home: any): { Facility }
	local out: { Facility } = {}
	local tier = facilityTier(home)
	local houseTier = if home then home.houseTier or 0 else 0
	local used = if home then #(home.buildings or {}) else 0
	local slots = if home then home.buildingSlots or 0 else 0
	for _, id in HomeOverview.Facilities do
		local def = Buildings.ById[id]
		if not def or def.disabled or FeatureFlags.retired(def) then
			continue
		end
		local level = levelOf(home, id)
		local maxLevel = #def.levels
		local blocked: Line? = nil
		local cost = if level < maxLevel then def.levels[level + 1].cost else 0
		if houseTier <= 0 then
			blocked = { key = "Ui.Home.Reason.NeedHouse", args = {} }
		elseif level == 0 and tier < def.minHouseTier then
			blocked = { key = "Ui.Home.Gate.FacilityTier", args = { tier = def.minHouseTier } }
		elseif level == 0 and used >= slots then
			blocked = { key = "Ui.Home.Reason.NoSlot", args = {} }
		elseif level >= maxLevel and level > 0 then
			blocked = { key = "Ui.Home.Reason.MaxLevel", args = {} }
		end
		table.insert(out, {
			building = id,
			name = def.displayName,
			what = `Ui.Home.Facility.{id}`,
			station = `Ui.Home.FacilityUse.{id}`,
			built = level > 0,
			level = level,
			maxLevel = maxLevel,
			minTier = def.minHouseTier,
			cost = cost,
			blocked = blocked,
		})
	end
	return out
end

local function buildStep(home: any, building: string): Step
	local def = Buildings.ById[building]
	return {
		id = building,
		key = "Ui.Home.Step.Build",
		args = { name = def.displayName, cost = def.levels[1].cost },
		done = levelOf(home, building) > 0,
	}
end

function HomeOverview.steps(home: any): { Step }
	local houseTier = if home then home.houseTier or 0 else 0
	local first = Houses.Tiers[1]
	local steps: { Step } = {
		{
			id = "House",
			key = "Ui.Home.Step.House",
			args = { name = first.displayName, price = first.price },
			done = houseTier > 0,
		},
		buildStep(home, "WandWorkshop"),
		buildStep(home, "CauldronHut"),
		buildStep(home, "ArcaneLibrary"),
		buildStep(home, "HerbGarden"),
	}
	-- facility tier 2: a bigger house or a move to a higher neighborhood
	local nextHouse = Houses.Tiers[2]
	local nextHood = Housing.Neighborhoods[2]
	table.insert(steps, {
		id = "Tier2",
		key = "Ui.Home.Step.Tier",
		args = {
			house = nextHouse.displayName,
			price = nextHouse.price,
			hood = nextHood.id,
			level = nextHood.level,
			hoodPrice = nextHood.price,
		},
		done = facilityTier(home) >= 2,
	})
	return steps
end

function HomeOverview.next(home: any): Step?
	for _, step in HomeOverview.steps(home) do
		if not step.done then
			return step
		end
	end
	return nil
end

-- The next house tier (nil = the highest).
function HomeOverview.nextHouse(home: any): { displayName: string, price: number, buildingSlots: number }?
	local tier = if home then home.houseTier or 0 else 0
	local def = Houses.Tiers[tier + 1]
	return if def then { displayName = def.displayName, price = def.price, buildingSlots = def.buildingSlots } else nil
end

return table.freeze(HomeOverview)
