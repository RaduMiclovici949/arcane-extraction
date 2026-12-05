--!strict
-- A crafting station window (display + intent only, CraftingService
-- decides): your materials, the recipes made here (Config/Crafting `where`),
-- and optionally a salvage list of the valuables in your stash with what
-- each gives (Util/Salvage). Used by the Tavern workbench and the home
-- Wand Workshop / Cauldron Hut.
-- 0.46 WP11: advanced recipes show their job time (M8.22, Util/JobRules);
-- the facility's running job shows with its timer and a Claim button; every
-- recipe can be tracked (QOL.13, its ingredient status shows in the row and
-- on stash inspection). Community Hall regional facilities use it too.
-- 0.47 E OB-E-26: `attune` lists your boss Focuses / Wardcoats in the
-- salvage column with an Attune button (Witness attunement through
-- RequestGearProject("Attune", uid); GearProjectService decides), so the
-- Tavern workbench attunes like the home gear bench.
-- 0.47 F (founder FA-0.47-11): `restore` adds a Restoration button (flag
-- Professions047) that asks GardenService for the home Workshop's stash
-- restoration list (RequestGarden("Restore")); ServiceDeskController shows it.
-- 0.48 WP08 (Ui048, PX05-44 / PX06-27): a finished job offers "Claim +
-- start again" (one click, the same two requests the player would send with
-- two: RequestCraftClaim then RequestCraft; Shared/Util/UiRules.craftActions)
-- and every recipe row says why it can't start yet (busy facility, first
-- missing ingredient or gold). Recipes, costs, timers and station gates are
-- unchanged and the server still decides every request.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local BossGear = require(Shared.Config.BossGear047)
local BossGearRules = require(Shared.Util.BossGearRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local Crafting = require(Shared.Config.Crafting)
local Research = require(Shared.Config.Research)
local Salvage = require(Shared.Util.Salvage)
local JobRules = require(Shared.Util.JobRules)
local RecipeIndex = require(Shared.Util.RecipeIndex)
local ReleaseGates = require(Shared.Util.ReleaseGates)
local UiRules = require(Shared.Util.UiRules)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Ui)
local ItemUi = require(script.Parent.ItemUi)
local ItemCardView = require(script.Parent.ItemCardView)

local CraftingWindow = {}

export type Options = {
	stationType: string,
	title: string,
	where: { string }, -- recipe `where` values shown here
	salvage: boolean, -- show the salvage list
	salvageBonus: number?, -- preview bonus (Wand Workshop)
	attune: boolean?, -- 0.47 E: boss-piece Witness attunement rows (needs `salvage`)
	restore: boolean?, -- 0.47 F: the home Workshop's stash restoration (FA-0.47-11)
}

local function costText(recipe: Crafting.Recipe): string
	local parts: { string } = {}
	for material, count in recipe.materials do
		table.insert(parts, `{count} {material}`)
	end
	table.sort(parts)
	for templateId, count in (recipe.valuables or {}) :: { [string]: number } do
		local template = Items[templateId]
		table.insert(parts, `{count}x {if template then template.displayName else templateId}`)
	end
	if recipe.gold then
		table.insert(parts, `{recipe.gold}g`)
	end
	-- 0.47 F recipes: a first inscription costs more (Util/RecipeGates); a
	-- research recipe names the research that teaches it (the server checks)
	if recipe.inscription then
		table.insert(parts, Text.format("Ui.CraftingWindow.FirstLearning", { gold = recipe.inscription.firstGold }))
	end
	if recipe.research then
		local def = Research.ById[recipe.research]
		table.insert(
			parts,
			Text.format("Ui.CraftingWindow.Research", { name = if def then def.displayName else recipe.research })
		)
	end
	return table.concat(parts, " + ")
end

function CraftingWindow.build(stations: any, inventory: any, options: Options)
	local body = stations:window(options.stationType, options.title, Vector2.new(620, 440))
	local restore = options.restore == true and FeatureFlags.isEnabled("Professions047")
	local materialsLabel =
		Ui.label(body, "", UDim2.new(1, if restore then -100 else 0, 0, 34), UDim2.fromOffset(0, 0), 13, Ui.Colors.Gold)
	if restore then
		local button = Ui.button(body, Text.get("Ui.CraftingWindow.Restore"), UDim2.fromOffset(92, 26), function()
			Net.get("RequestGarden"):FireServer("Restore")
		end)
		button.Position = UDim2.new(1, -92, 0, 4)
	end
	local jobLabel = Ui.label(body, "", UDim2.new(1, -100, 0, 26), UDim2.fromOffset(0, 36), 13, Ui.Colors.Info)
	local claim = Ui.button(
		body,
		Text.get("Ui.CraftingWindow.Claim"),
		UDim2.fromOffset(92, 26),
		function() end,
		Color3.fromRGB(60, 120, 70)
	)
	claim.Position = UDim2.new(1, -92, 0, 36)
	claim.Visible = false
	local ui048 = FeatureFlags.isEnabled("Ui048")
	local againCalls: { UiRules.Call } = {}
	local again = Ui.button(body, Text.get("Ui.Craft048.ClaimAgain"), UDim2.fromOffset(150, 26), function()
		for _, call in againCalls do
			Net.get(call.remote):FireServer(table.unpack(call.args))
		end
	end, Color3.fromRGB(60, 120, 70))
	again.Position = UDim2.new(1, -248, 0, 36)
	again.Visible = false
	if ui048 then
		jobLabel.Size = UDim2.new(1, -252, 0, 26)
	end
	local recipeList =
		Ui.list(body, UDim2.new(if options.salvage then 0.55 else 1, -6, 1, -68), UDim2.fromOffset(0, 68))
	local salvageList: ScrollingFrame? = nil
	if options.salvage then
		ItemUi.header(body, "Salvage (from your stash)", 350, 68, 250)
		salvageList = Ui.list(body, UDim2.new(0.45, 0, 1, -94), UDim2.new(0.55, 0, 0, 94))
	end
	local jobs: any = { jobs = {}, tracked = {}, now = 0 }
	local jobsAt = 0
	local latestInventory: any = nil
	local claimFacility: string? = nil
	claim.Activated:Connect(function()
		if claimFacility then
			Net.get("RequestCraftClaim"):FireServer(claimFacility)
		end
	end)

	-- Recipes don't change; list them once, sorted by output name (0.47 H
	-- release: without the recipes a flag holds back, Shared/Util/ReleaseGates)
	local ids: { string } = {}
	for id, recipe in Crafting.Recipes do
		if table.find(options.where, recipe.where) and ReleaseGates.recipeLive(id, recipe) then
			table.insert(ids, id)
		end
	end
	table.sort(ids, function(a, b)
		return Items[Crafting.Recipes[a].output].displayName < Items[Crafting.Recipes[b].output].displayName
	end)
	local function renderRecipes()
		Ui.clearRows(recipeList)
		local tracked = jobs.tracked or {}
		local counts = if latestInventory then RecipeIndex.counts(latestInventory.stash) else {}
		local materials = if latestInventory then latestInventory.materials or {} else {}
		local gold = Players.LocalPlayer:GetAttribute("Gold") or 0
		for i, id in ids do
			local recipe = Crafting.Recipes[id]
			local output = Items[recipe.output]
			local level = if recipe.workshopLevel then `  ·  needs L{recipe.workshopLevel}` else ""
			local seconds = JobRules.craftSeconds(recipe)
			local timed = if seconds > 0 then `  ·  {Ui.formatDuration(seconds)} job` else ""
			local isTracked = table.find(tracked, id) ~= nil
			local status = if isTracked then RecipeIndex.status(id, materials, counts, gold :: number) else nil
			local trackText = if status then (if status.ready then "  ·  TRACKED: ready" else "  ·  TRACKED") else ""
			local text = `{if recipe.count > 1 then `{recipe.count}x ` else ""}{output.displayName}  ·  {costText(
				recipe
			)}{level}{timed}{trackText}`
			if ui048 then
				-- PX06-27: why it can't start yet (the server still decides)
				local busy = seconds > 0 and (jobs.jobs or {})[recipe.where] ~= nil
				local reason =
					UiRules.craftReason(status or RecipeIndex.status(id, materials, counts, gold :: number), busy)
				if reason then
					text ..= `  ·  {Text.format(reason.key, reason.args)}`
				end
			end
			ItemUi.row(recipeList, i, text, ItemUi.colorOf(output), {
				{
					text = if seconds > 0 then "Start" else "Craft",
					onClick = function()
						Net.get("RequestCraft"):FireServer(id)
					end,
				},
				{
					text = if isTracked then "Untrack" else "Track",
					onClick = function()
						Net.get("RequestTrackRecipe"):FireServer(id, not isTracked)
					end,
				},
			}, 60)
		end
	end
	renderRecipes()

	-- The facility's timed job (M8.22): timer, then Claim
	local function tickJob()
		local now = jobs.now + (os.clock() - jobsAt)
		claimFacility = nil
		for _, where in options.where do
			local job = (jobs.jobs or {})[where]
			if job then
				claimFacility = where
				local ready = now >= job.endsAt
				jobLabel.Text = `{Crafting.FacilityNames[where] or where}: {JobRules.recipeLabel(job.recipe)} `
					.. (if ready then "is ready to claim." else `ready in {Ui.formatDuration(job.endsAt - now)}.`)
				claim.Visible = ready
				if ui048 then
					local actions = UiRules.craftActions(where, job, now, ids)
					againCalls = {}
					for _, action in actions do
						if action.id == "ClaimAgain" then
							againCalls = action.calls
						end
					end
					again.Visible = #againCalls > 0
				end
				return
			end
		end
		claim.Visible = false
		again.Visible = false
		jobLabel.Text = Text.get("Ui.CraftingWindow.AdvancedRecipesTier2")
	end
	Net.get("CraftJobs").OnClientEvent:Connect(function(snapshot: any)
		jobs = snapshot
		jobsAt = os.clock()
		tickJob()
		renderRecipes()
	end)
	task.spawn(function()
		while body.Parent do
			task.wait(0.5)
			if (body.Parent :: Frame).Visible then
				tickJob()
			end
		end
	end)

	inventory:OnChanged(function(snapshot: any)
		latestInventory = snapshot
		renderRecipes()
		local parts: { string } = {}
		for _, material in Crafting.Materials do
			table.insert(parts, `{material} {(snapshot.materials or {})[material] or 0}`)
		end
		materialsLabel.Text = Text.format("Ui.CraftingWindow.Materials", { concat = table.concat(parts, "   ") })
		local list = salvageList
		if list then
			Ui.clearRows(list)
			local order = 0
			for _, item in snapshot.stash do
				local yield = Salvage.yield(item, options.salvageBonus)
				if yield then
					order += 1
					local parts2: { string } = {}
					for material, count in yield do
						table.insert(parts2, `{count} {material}`)
					end
					table.sort(parts2)
					ItemUi.row(
						list,
						order,
						`{ItemUi.name(item)} → {table.concat(parts2, ", ")}`,
						ItemUi.colorOf(item),
						{
							{
								text = "Salvage",
								onClick = function()
									-- 0.48 WP06 (PX02-53, Loot048): favorite / valuable / irreplaceable
									-- items ask first; others salvage at once (flag off: always at once)
									ItemCardView.confirm(
										list.Parent or list,
										item,
										"Salvage",
										ItemCardView.ctx(snapshot, "Stash"),
										function()
											Net.get("RequestSalvage"):FireServer(item.uid)
										end
									)
								end,
							},
						},
						64
					)
				end
			end
			if options.attune and FeatureFlags.isEnabled("Bosses047") then
				local gold = (Players.LocalPlayer:GetAttribute("Gold") :: number?) or 0
				local attuneOrder = -100
				for _, item in snapshot.stash do
					local def = BossGearRules.traitOf(item)
					if def and not def.witnessed and not item.bound then
						attuneOrder += 1
						local blocked = BossGearRules.attuneBlocked(item, snapshot.stash, gold)
						local seal = Items[BossGear.Seals[def.boss]]
						ItemUi.row(
							list,
							attuneOrder,
							Text.format("Ui.CraftingWindow.AttuneRow", {
								item = ItemUi.name(item),
								trait = def.displayName,
								seal = if seal then seal.displayName else "",
								gold = BossGear.AttuneGold[def.tier],
								status = Text.get(blocked or "Ui.CraftingWindow.AttuneReady"),
							}),
							ItemUi.colorOf(item),
							{
								{
									text = Text.get("Ui.CraftingWindow.Attune"),
									onClick = function()
										Net.get("RequestGearProject"):FireServer("Attune", item.uid)
									end,
								},
							},
							64
						)
					end
				end
			end
		end
	end)
end

return CraftingWindow
