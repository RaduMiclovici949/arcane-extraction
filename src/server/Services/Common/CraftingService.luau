--!strict
-- Owns crafting and salvaging (UPDATE_0.2 WP4, Config/Crafting). No saved
-- data of its own: materials and items belong to InventoryService, gold to
-- DataService; this service checks the rules and asks them.
--
-- Where:
--   Tavern       : the workbench (Tavern recipes) and salvage
--   Neighborhood : Workshop recipes need a Wand Workshop (level 2 for tier-3
--                  recipes), Cauldron recipes a Cauldron Hut; salvage there
--                  needs the Wand Workshop and gives +25%
-- Never during a run.
--
-- RequestCraft(recipeId) checks everything, then takes materials, then
-- valuables, then gold (refunding earlier steps if a later one fails), then
-- creates the items in the stash. RequestSalvage(uid) destroys one valuable
-- from your stash for materials (Util/Salvage).
--
-- 0.46 WP11: owner of the save's `Crafting`.
--   M8.22: an advanced recipe (Util/JobRules.isTimed: tier 2/3/4 at a home or
--   Community Hall facility) is paid when it starts and becomes a timed job
--   (Crafting.Jobs[facility] = { Recipe, EndsAt }, one per facility, running
--   offline too). RequestCraftClaim(facility) puts the output into the stash
--   once its time is up (a full stash keeps the job waiting).
--   CAT.nb.5: Community Hall regional facilities (Config/Crafting
--   RegionalFacilities) work only in their own neighborhood.
--   QOL.13: RequestTrackRecipe(recipeId, on) tracks up to MaxTracked recipes.
--   0.47 F housing (founder FA-0.47-10): a recipe tagged access "public"
--   with a `publicStation` may also be made at that public station
--   (Shared/Util/PublicStations: basic or mandatory content only, in its hub,
--   at its level gate, near its anchor; no house needed). Its timed job takes
--   the one public slot (Crafting.Jobs[PublicStations047.JobSlot]). A home
--   facility that can make it always comes first.
--   -> CraftJobs({ jobs = { [facility] = { recipe, endsAt } }, tracked, now })
--   Crafted furniture blueprints are recorded as unlocks at once (FDL.R7.41).
--   0.47 F recipes (Config/Recipes047F, bible F03 + OB-F-04 boss forges):
--   at home they also need the facility tier (Util/Relocation.facilityTier >=
--   recipe.facilityTier); everywhere their gates (Shared/Util/RecipeGates:
--   research known, extraction proof, boss catalogued, quest done, spell
--   inscription first-learning rules) and fee (first-learning vs known
--   replacement). Settlement: inputs + fee are one InventoryService
--   transaction; the output gets fresh UIDs; a full stash sends it to the
--   recovery inbox (InventoryService:Deliver, `overflow` recipes only), and
--   no output exists when the debit fails. The 36 canonical recipes keep
--   their exact 0.46 behaviour (no gate fields, no overflow).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Crafting = require(Shared.Config.Crafting)
local Text = require(Shared.Util.Text)
local Items = require(Shared.Config.Items)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Salvage = require(Shared.Util.Salvage)
local ItemRules = require(Shared.Util.ItemRules)
local Traits = require(Shared.Config.Traits)
local Net = require(Shared.Net)
local BulkQuote = require(Shared.Util.BulkQuote)
local JobRules = require(Shared.Util.JobRules)
local GearRarity = require(Shared.Util.GearRarity)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PublicStations = require(Shared.Util.PublicStations)
local PublicStationConfig = require(Shared.Config.PublicStations047)
local PublicStationReach = require(script.Parent.Parent.Parent.Util.PublicStationReach)
local RecipeGates = require(Shared.Util.RecipeGates)
local Relocation = require(Shared.Util.Relocation)
local Spellbook = require(script.Parent.Parent.Parent.Util.Spellbook)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)
local Clock = require(script.Parent.Parent.Parent.Util.Clock)

local CraftingService = {}
CraftingService.Random = Random.new() -- 0.47 C02 secondary rerolls (tests may replace it)
local Enchantable = table.freeze({ Wand = true, Armor = true, Trinket = true })
local HttpService = game:GetService("HttpService")
-- Field recipes consume one labelled, non-tradeable commission input per output.
-- Both input and output belong to this particular accepted job.
function CraftingService:FinishFieldRecipe(active: any, requirement: any, input: string): any?
	local materials = active.custody
	local packet = materials and materials[requirement.id .. ".material"]
	if not packet or packet.recipe ~= requirement.recipeBinding or packet.label ~= input then
		return nil
	end
	local key = requirement.id .. ".output"
	local output = materials[key]
	if not output then
		output = {
			uid = HttpService:GenerateGUID(false),
			job = HttpService:GenerateGUID(false),
			recipe = packet.recipe,
			inputUid = packet.uid,
			label = requirement.label,
		}
		materials[key] = output
		materials[requirement.id .. ".material"] = nil
	end
	return output
end
-- Place-specific services this one uses when they exist (nil elsewhere). Loader enforces it.
CraftingService.OptionalDependencies = { "BuildingService" }

local DataService: any
local InventoryService: any
local RaidService: any
local UnlockService: any
local BuildingService: any -- Neighborhood only
local ProfessionService: any -- 0.47 F professions (Common)

-- 0.47 F professions: a committed craft is a verified outcome: a Cauldron
-- consumable credits Alchemy, a runestone recipe Runecrafting (once per
-- `actionKey`, ProfessionService caps it per recipe and day).
local function creditCraft(player: Player, recipeId: string, recipe: Crafting.Recipe, actionKey: string)
	local output = Items[recipe.output]
	if not ProfessionService or not output then
		return
	end
	if output.kind == "Runestone" then
		ProfessionService:Credit(player, "Rune", recipeId, actionKey)
	elseif recipe.where == "Cauldron" and output.kind == "Consumable" then
		ProfessionService:Credit(player, "Potion", recipeId, actionKey)
	end
end

local Notify = Net.get("Notify")
local CraftJobs = Net.get("CraftJobs")
local canRequest = RateLimit.new(0.3)

local function jobsOf(player: Player): any
	local data = DataService:GetData(player)
	return data and data.Crafting
end

-- Sends the player's timed jobs and tracked recipes (CraftJobs).
function CraftingService:PushJobs(player: Player)
	local crafting = jobsOf(player)
	if not crafting then
		return
	end
	local jobs = {}
	for facility, job in crafting.Jobs do
		jobs[facility] = { recipe = job.Recipe, endsAt = job.EndsAt }
	end
	CraftJobs:FireClient(player, { jobs = jobs, tracked = table.clone(crafting.Tracked), now = Clock.now() })
end

-- Unlock items (furniture blueprints) go straight into the unlocks.
local function collectUnlocks(player: Player, output: any)
	if output and output.kind == "Unlock" and UnlockService then
		UnlockService:CollectFromStash(player)
	end
end

-- Level of a home crafting building (0 = not built / not at home).
local function stationLevel(player: Player, where: string): number
	if PlaceInfo.kind() ~= "Neighborhood" or not BuildingService then
		return 0
	end
	local buildingType = Crafting.Stations[where]
	return if buildingType then BuildingService:GetLevel(player, buildingType) else 0
end

-- Why this player can't use this recipe at home / its fixed place (nil = allowed).
local function homeBlocked(player: Player, recipe: Crafting.Recipe): string?
	local kind = PlaceInfo.kind()
	if recipe.where == "Tavern" then
		return if kind == "Tavern" then nil else "Craft that at the Tavern workbench."
	end
	local site = Crafting.RegionalFacilities[recipe.where]
	if site then -- CAT.nb.5: a Community Hall facility of one neighborhood
		local here = if kind == "Neighborhood" then PlaceInfo.neighborhoodId() or "H.HOME" else nil
		return if here == site
			then nil
			else `Use the {Crafting.FacilityNames[recipe.where]} at its neighborhood's Community Hall.`
	end
	local level = stationLevel(player, recipe.where)
	if level <= 0 then
		return if recipe.where == "Workshop"
			then "Needs a Wand Workshop at your house."
			else "Needs a Cauldron Hut at your house."
	end
	if level < (recipe.workshopLevel or 1) then
		return `Needs a level {recipe.workshopLevel} {if recipe.where == "Workshop"
			then "Wand Workshop"
			else "Cauldron Hut"}.`
	end
	-- 0.47 F (M8.17): the home facility must reach the recipe's tier
	if recipe.facilityTier and Relocation.facilityTier(DataService:GetData(player)) < recipe.facilityTier then
		return Text.format("Recipes047.NeedsFacilityTier", { tier = recipe.facilityTier })
	end
	return nil
end

-- 0.47 F recipes: the gates and fee of this recipe for this player.
function CraftingService:Gate(player: Player, recipe: Crafting.Recipe): (string?, number)
	local data = DataService:GetData(player)
	local facts =
		RecipeGates.facts(data, if data then data.Level or 1 else 1, if data then Spellbook.list(data) else {})
	local why, args = RecipeGates.blocked(recipe, facts)
	local fee = RecipeGates.fee(recipe, facts)
	if why then
		return if args then Text.format(why, args) else Text.get(why), fee
	end
	return nil, fee
end

-- 0.47 F: the owner-overflow settlement. Takes the inputs + fee in one
-- transaction (nothing else), then delivers `count` fresh items: stash while
-- there is room, else the recovery inbox (FB.14). No output if the debit fails.
local function settleOverflow(player: Player, recipeId: string, recipe: Crafting.Recipe, tx: any?): boolean
	if tx and not InventoryService:Transact(player, tx) then
		return false
	end
	for _ = 1, recipe.count do
		local item = InventoryService:CreateItem(recipe.output)
		if item then
			InventoryService:Deliver(player, item, `Craft {recipeId}`)
		end
	end
	return true
end

-- Why this player can't use this recipe here (nil = allowed) and the job
-- facility it runs at (its home facility, or the one public slot).
local function recipeBlocked(player: Player, recipe: Crafting.Recipe): (string?, string)
	local home = homeBlocked(player, recipe)
	local here = if PlaceInfo.kind() == "Neighborhood" then PlaceInfo.neighborhoodId() or "H.HOME" else nil
	-- 0.47 F recipes: a basic recipe may be offered in several hubs; use this hub's station
	local stationId = PublicStations.stationIn(recipe, here)
	if not home or not stationId or recipe.where == "Tavern" then
		return home, recipe.where
	end
	local data = DataService:GetData(player)
	local why, args = PublicStations.blocked(stationId, recipe, JobRules.recipeTier(recipe), {
		here = here,
		level = if data then data.Level or 1 else 1,
		distance = PublicStationReach.distance(player, stationId),
	})
	if not why then
		return nil, PublicStationConfig.JobSlot
	end
	-- in the station's own hub the public refusal is the useful answer
	local station = PublicStationConfig.ById[stationId]
	if station and here == station.hub and why ~= "PublicStations.NotHere" then
		return if args then Text.format(why, args) else Text.get(why), recipe.where
	end
	return home, recipe.where
end

local function onRequestCraft(player: Player, recipeId: unknown)
	if typeof(recipeId) ~= "string" or #(recipeId :: string) > 40 then
		return
	end
	local recipe = Crafting.Recipes[recipeId :: string]
	local output = recipe and Items[recipe.output]
	if not recipe or not output or not canRequest(player) then
		return
	end
	if not DataService:IsLoaded(player) or RaidService:IsInRun(player) then
		return
	end
	local reason, facility = recipeBlocked(player, recipe)
	if reason then
		Notify:FireClient(player, reason, "bad")
		return
	end
	local gate, gold = CraftingService:Gate(player, recipe)
	if gate then
		Notify:FireClient(player, gate, "bad")
		return
	end
	-- Stash room is decided by InventoryService:Transact (an overflowing stash
	-- may still craft when the craft doesn't grow it: 0.25 corrective M01)
	-- Check everything first, so nothing is taken for a craft that can't finish
	local have = InventoryService:GetMaterials(player)
	for material, count in recipe.materials do
		if (have[material] or 0) < count then
			Notify:FireClient(
				player,
				Text.format(
					"Crafting.NeedsYouHave",
					{ count = count, material = material, value = have[material] or 0 }
				),
				"bad"
			)
			return
		end
	end
	local valuables: { { templateId: string, count: number } } = {}
	for templateId, count in (recipe.valuables or {}) :: { [string]: number } do
		if InventoryService:CountInStash(player, templateId) < count then
			local template = Items[templateId]
			Notify:FireClient(
				player,
				Text.format(
					"Crafting.NeedsXInYour",
					{ count = count, displayName = if template then template.displayName else templateId }
				),
				"bad"
			)
			return
		end
		table.insert(valuables, { templateId = templateId, count = count })
	end
	if gold > DataService:GetGold(player) then
		Notify:FireClient(player, Text.format("Crafting.NeedsGold", { gold = gold }), "bad")
		return
	end
	-- M8.22: advanced recipes become a timed job (paid now, claimed later)
	if JobRules.isTimed(recipe) then
		local crafting = jobsOf(player)
		local busy = if crafting then JobRules.facilityBusy(crafting.Jobs, facility) else Text.get("Crafting.NotLoaded")
		if busy then
			Notify:FireClient(player, busy, "bad")
			return
		end
		local paid = InventoryService:Transact(player, {
			reason = `CraftJob:{recipeId}`,
			spendGold = if gold > 0 then gold else nil,
			takeMaterials = if next(recipe.materials) then recipe.materials else nil,
			takeFromStash = if #valuables > 0 then valuables else nil,
		})
		if not paid then
			Notify:FireClient(player, Text.get("Crafting.CouldntStartThatCraft"), "bad")
			return
		end
		local seconds = JobRules.craftSeconds(recipe)
		crafting.Jobs[facility] = { Recipe = recipeId :: string, EndsAt = Clock.now() + seconds }
		Notify:FireClient(
			player,
			Text.format(
				"Crafting.CraftingReadyInMin",
				{ displayName = output.displayName, value = math.ceil(seconds / 60) }
			),
			"good"
		)
		CraftingService:PushJobs(player)
		return
	end
	-- Take materials + valuables + gold and grant the output in one
	-- all-or-nothing step (0.25 WP3; 0.2 refunded valuables as NEW items,
	-- which changed their UIDs and conditions).
	local tx: any = {
		reason = `Craft:{recipe.output}`,
		spendGold = if gold > 0 then gold else nil,
		takeMaterials = if next(recipe.materials) then recipe.materials else nil,
		takeFromStash = if #valuables > 0 then valuables else nil,
		grantToStash = { { templateId = recipe.output, count = recipe.count } },
	}
	local ok, failure, result = InventoryService:Transact(player, tx)
	if not ok and failure == "stash full" and recipe.overflow then
		tx.grantToStash = nil
		ok = settleOverflow(player, recipeId :: string, recipe, tx)
	end
	if not ok then
		Notify:FireClient(
			player,
			if failure == "stash full"
				then Text.get("Crafting.YourStashIsFull")
				else Text.get("Crafting.CouldntCraftThatRight"),
			"bad"
		)
		return
	end
	Notify:FireClient(
		player,
		Text.format(
			"Crafting.Crafted",
			{ value = if recipe.count > 1 then `{recipe.count}x ` else "", displayName = output.displayName }
		),
		"good"
	)
	RaidService:CountStat(player, "Crafts") -- M9.9
	collectUnlocks(player, output)
	creditCraft(
		player,
		recipeId :: string,
		recipe,
		`craft:{recipeId}:{if result and result.opId then result.opId else Clock.now()}`
	)
end

-- M8.22: claim a finished timed job into the stash (all or nothing).
local function onRequestClaim(player: Player, facility: unknown)
	if typeof(facility) ~= "string" or #(facility :: string) > 24 or not canRequest(player) then
		return
	end
	if not DataService:IsLoaded(player) or RaidService:IsInRun(player) then
		return
	end
	local crafting = jobsOf(player)
	local job = crafting and crafting.Jobs[facility :: string]
	local recipe = job and Crafting.Recipes[job.Recipe]
	if not crafting or not job then
		return
	end
	if not JobRules.claimable(job, Clock.now()) then
		Notify:FireClient(player, Text.get("Crafting.ThatJobIsntFinished"), "info")
		return
	end
	if not recipe or not Items[recipe.output] then
		crafting.Jobs[facility :: string] = nil -- the recipe was removed: nothing left to make
		CraftingService:PushJobs(player)
		return
	end
	local ok = InventoryService:Transact(player, {
		reason = `CraftClaim:{job.Recipe}`,
		grantToStash = { { templateId = recipe.output, count = recipe.count } },
	})
	if not ok and recipe.overflow then
		ok = settleOverflow(player, job.Recipe, recipe, nil) -- already paid: owner overflow
	end
	if not ok then
		Notify:FireClient(player, Text.get("Crafting.YourStashIsFull2"), "bad")
		return
	end
	crafting.Jobs[facility :: string] = nil
	local output = Items[recipe.output]
	Notify:FireClient(
		player,
		Text.format("Crafting.Claimed", { recipeLabel = JobRules.recipeLabel(job.Recipe) }),
		"good"
	)
	RaidService:CountStat(player, "Crafts")
	collectUnlocks(player, output)
	creditCraft(player, job.Recipe, recipe, `craftjob:{facility}:{job.Recipe}:{job.EndsAt}`)
	CraftingService:PushJobs(player)
end

-- QOL.13: track / untrack a recipe (its ingredients show on item inspection).
local function onRequestTrack(player: Player, recipeId: unknown, on: unknown)
	if typeof(recipeId) ~= "string" or #(recipeId :: string) > 40 or typeof(on) ~= "boolean" then
		return
	end
	if not Crafting.Recipes[recipeId :: string] or not canRequest(player) then
		return
	end
	local crafting = jobsOf(player)
	if not crafting then
		return
	end
	local index = table.find(crafting.Tracked, recipeId)
	if on and not index then
		if #crafting.Tracked >= Crafting.MaxTracked then
			Notify:FireClient(
				player,
				Text.format("Crafting.YouCanTrackRecipes", { MaxTracked = Crafting.MaxTracked }),
				"bad"
			)
			return
		end
		table.insert(crafting.Tracked, recipeId)
	elseif not on and index then
		table.remove(crafting.Tracked, index)
	end
	CraftingService:PushJobs(player)
end

-- 0.47 C02 (GearProgression flag): the Enchanting Table rerolls only the
-- SECONDARY modifiers of a wand / armor / trinket that has rolled ones
-- (Util/GearRarity: same rarity budget, same per-attribute cap). The fixed
-- primary trait never changes (a legacy per-item trait stays as it is).
-- Payment and the new secondaries are one InventoryService transaction.
local function rerollSecondaries(player: Player, uid: string, item: any, template: any)
	if not Enchantable[template.kind] then
		Notify:FireClient(player, Text.get("Crafting.EnchantOnlyGear"), "bad")
		return
	end
	local rarity = item.r
	if type(rarity) ~= "string" or (GearRarity.Budget[rarity] or 0) <= 0 then
		Notify:FireClient(player, Text.get("Crafting.NoSecondariesToReroll"), "info")
		return
	end
	local cost = Crafting.Enchant
	local gold = cost.goldPerTier * template.tier
	local secondaries = GearRarity.roll(CraftingService.Random, template.kind, rarity)
	local ok = InventoryService:Transact(player, {
		reason = `Enchant:{uid}`,
		spendGold = if gold > 0 then gold else nil,
		takeMaterials = { Essence = cost.essence, Gem = cost.gem },
		setFields = { uid = uid, fields = { s = secondaries } },
	})
	if not ok then
		Notify:FireClient(
			player,
			Text.format("Crafting.RerollNeeds", { essence = cost.essence, gem = cost.gem, gold = gold }),
			"bad"
		)
		return
	end
	local parts: { string } = {}
	for attribute, points in secondaries do
		table.insert(parts, `{attribute} +{points}`)
	end
	table.sort(parts)
	Notify:FireClient(
		player,
		Text.format("Crafting.SecondariesNow", { name = template.displayName, list = table.concat(parts, ", ") }),
		"good"
	)
end

-- Enchanting Table: a new random trait of the same slot and tier for an
-- armor or trinket in your stash. Costs Crafting.Enchant per item tier.
-- 0.47 C02: with GearProgression on, rerollSecondaries instead.
local function onRequestEnchant(player: Player, uid: unknown)
	if typeof(uid) ~= "string" or #(uid :: string) > 64 or not canRequest(player) then
		return
	end
	if
		RaidService:IsInRun(player)
		or not BuildingService
		or BuildingService:GetLevel(player, "EnchantingTable") <= 0
	then
		Notify:FireClient(player, Text.get("Crafting.EnchantAtYourEnchanting"), "bad")
		return
	end
	local item: any = nil
	for _, stashItem in InventoryService:GetStash(player) do
		if stashItem.uid == uid then
			item = stashItem
		end
	end
	local template = item and Items[item.id]
	if template and FeatureFlags.isEnabled("GearProgression") then
		rerollSecondaries(player, uid :: string, item, template)
		return
	end
	if not template or (template.kind ~= "Armor" and template.kind ~= "Trinket") then
		return
	end
	-- 0.47 E closure (FA-0.47-06): a boss piece keeps its boss trait
	-- 0.47 F: so does a crafted piece (its bible fixed trait, Config/CraftedGear047F)
	local fixed = template.trait and Traits[template.trait]
	if fixed and (fixed.boss or fixed.crafted) then
		Notify:FireClient(player, Text.get(if fixed.boss then "BossGear.NoReroll" else "CraftedGear.NoReroll"), "info")
		return
	end
	local current = ItemRules.traitOf(item)
	local options: { string } = {}
	for traitId, trait in Traits do
		if
			trait.slot == template.kind
			and trait.tier == template.tier
			and traitId ~= current
			and not trait.boss
			and not trait.crafted
		then
			table.insert(options, traitId)
		end
	end
	table.sort(options)
	if #options == 0 then
		Notify:FireClient(player, Text.get("Crafting.NoOtherTraitsFor"), "info")
		return
	end
	local cost = Crafting.Enchant
	local materials = { Essence = cost.essence, Gem = cost.gem }
	local gold = cost.goldPerTier * template.tier
	if DataService:GetGold(player) < gold then
		Notify:FireClient(player, Text.format("Crafting.NeedsGold", { gold = gold }), "bad")
		return
	end
	local ok = InventoryService:Transact(player, {
		reason = `Enchant:{uid}`,
		spendGold = if gold > 0 then gold else nil,
		takeMaterials = materials,
	})
	if not ok then
		Notify:FireClient(
			player,
			Text.format("Crafting.NeedsEssenceAndGem", { essence = cost.essence, gem = cost.gem }),
			"bad"
		)
		return
	end
	local newTrait = options[math.random(1, #options)]
	InventoryService:SetTrait(player, uid :: string, newTrait)
	Notify:FireClient(
		player,
		Text.format("Crafting.IsNow", {
			displayName = template.displayName,
			value = Traits[newTrait].displayName,
			value2 = Traits[newTrait].description,
		}),
		"good"
	)
end

local function onRequestSalvage(player: Player, uid: unknown)
	if typeof(uid) ~= "string" or #(uid :: string) > 64 or not canRequest(player) then
		return
	end
	if not DataService:IsLoaded(player) or RaidService:IsInRun(player) then
		return
	end
	local kind = PlaceInfo.kind()
	local workshop = stationLevel(player, "Workshop")
	if kind ~= "Tavern" and workshop <= 0 then
		Notify:FireClient(player, Text.get("Crafting.SalvageAtTheTavern"), "bad")
		return
	end
	local item: any = nil
	for _, stashItem in InventoryService:GetStash(player) do
		if stashItem.uid == uid then
			item = stashItem
		end
	end
	if item and ItemRules.isLocked(item) then
		Notify:FireClient(player, Text.get("Crafting.ThatItemIsLocked"), "bad")
		return
	end
	local yield = item and Salvage.yield(item, if workshop > 0 then Crafting.workshopBonus else 0)
	if not item or not yield then
		return
	end
	local gained: { [string]: number } = {}
	for material, count in yield do
		if count > 0 then
			gained[material] = count
		end
	end
	-- Item out + materials in, all-or-nothing (0.25 WP3)
	if
		not InventoryService:Transact(player, { reason = "Salvage", takeUid = uid :: string, grantMaterials = gained })
	then
		return
	end
	local parts: { string } = {}
	for material, count in yield do
		table.insert(parts, `{count} {material}`)
	end
	table.sort(parts)
	Notify:FireClient(player, Text.format("Crafting.SalvagedInto", { concat = table.concat(parts, ", ") }), "good")
end

-- 0.46 FD42.27.b / QOL.8: bulk salvage quote (exact materials) and commit
-- (one InventoryService transaction, so it's all or nothing).
local function salvageAllowed(player: Player): (boolean, number)
	if not DataService:IsLoaded(player) or RaidService:IsInRun(player) then
		return false, 0
	end
	local workshop = stationLevel(player, "Workshop")
	return PlaceInfo.kind() == "Tavern" or workshop > 0, workshop
end

function CraftingService:QuoteSalvage(
	player: Player,
	uids: { string },
	questItems: { [string]: boolean }?
): BulkQuote.Quote?
	local ok, workshop = salvageAllowed(player)
	if not ok then
		return nil
	end
	local bonus = if workshop > 0 then Crafting.workshopBonus else 0
	local materials: { [string]: number } = {}
	local options: BulkQuote.Options = {
		value = function(item: any): number?
			local yield = Salvage.yield(item, bonus)
			if not yield then
				return nil
			end
			local n = 0
			for _, count in yield do
				n += count
			end
			return n
		end,
		reason = "can't be salvaged",
		questItems = questItems,
	}
	local stash = InventoryService:GetStash(player)
	local first = BulkQuote.build("Salvage", stash, uids, options)
	for _, line in first.lines do
		for _, item in stash do
			if item.uid == line.uid then
				for material, count in pairs((Salvage.yield(item, bonus) or {}) :: { [string]: number }) do
					if count > 0 then
						materials[material] = (materials[material] or 0) + count
					end
				end
			end
		end
	end
	return BulkQuote.build("Salvage", stash, uids, options, { materials = materials })
end

function CraftingService:SalvageSelected(
	player: Player,
	uids: { string },
	version: string,
	questItems: { [string]: boolean }?
): (boolean, BulkQuote.Quote?)
	local quote = CraftingService:QuoteSalvage(player, uids, questItems)
	if not quote or quote.version ~= version or quote.blocked then
		return false, quote
	end
	local take: { string } = {}
	for _, line in quote.lines do
		table.insert(take, line.uid)
	end
	local ok = InventoryService:Transact(player, {
		reason = "BulkSalvage",
		takeUids = take,
		grantMaterials = quote.extra.materials,
	})
	if not ok then
		return false, nil
	end
	local parts: { string } = {}
	for material, count in pairs(quote.extra.materials :: { [string]: number }) do
		table.insert(parts, `{count} {material}`)
	end
	table.sort(parts)
	Notify:FireClient(
		player,
		Text.format("Crafting.SalvagedItemSInto", { takeCount = #take, concat = table.concat(parts, ", ") }),
		"good"
	)
	return true, nil
end

function CraftingService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
	UnlockService = registry.UnlockService
	BuildingService = registry.BuildingService
	ProfessionService = registry.ProfessionService
end

function CraftingService:Start()
	local kind = PlaceInfo.kind()
	if kind == "Tavern" or kind == "Neighborhood" then
		Net.get("RequestCraft").OnServerEvent:Connect(onRequestCraft)
		Net.get("RequestSalvage").OnServerEvent:Connect(onRequestSalvage)
		Net.get("RequestEnchant").OnServerEvent:Connect(onRequestEnchant)
		Net.get("RequestCraftClaim").OnServerEvent:Connect(onRequestClaim)
		Net.get("RequestTrackRecipe").OnServerEvent:Connect(onRequestTrack)
		DataService:OnLoaded(function(player: Player)
			CraftingService:PushJobs(player)
		end)
	end
end

return CraftingService
