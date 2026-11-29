--!strict
-- A crafting station window (display + intent only, CraftingService
-- decides): your materials, the recipes made here (Config/Crafting `where`),
-- and optionally a salvage list of the valuables in your stash with what
-- each gives (Util/Salvage). Used by the Tavern workbench and the home
-- Wand Workshop / Cauldron Hut.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local Crafting = require(Shared.Config.Crafting)
local Salvage = require(Shared.Util.Salvage)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Ui)
local ItemUi = require(script.Parent.ItemUi)

local CraftingWindow = {}

export type Options = {
	stationType: string,
	title: string,
	where: { string }, -- recipe `where` values shown here
	salvage: boolean, -- show the salvage list
	salvageBonus: number?, -- preview bonus (Wand Workshop)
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
	return table.concat(parts, " + ")
end

function CraftingWindow.build(stations: any, inventory: any, options: Options)
	local body = stations:window(options.stationType, options.title, Vector2.new(620, 440))
	local materialsLabel = Ui.label(body, "", UDim2.new(1, 0, 0, 34), UDim2.fromOffset(0, 0), 13, Ui.Colors.Gold)
	local recipeList =
		Ui.list(body, UDim2.new(if options.salvage then 0.55 else 1, -6, 1, -40), UDim2.fromOffset(0, 40))
	local salvageList: ScrollingFrame? = nil
	if options.salvage then
		ItemUi.header(body, "Salvage (from your stash)", 350, 40, 250)
		salvageList = Ui.list(body, UDim2.new(0.45, 0, 1, -66), UDim2.new(0.55, 0, 0, 66))
	end

	-- Recipes don't change; list them once, sorted by output name
	local ids: { string } = {}
	for id, recipe in Crafting.Recipes do
		if table.find(options.where, recipe.where) then
			table.insert(ids, id)
		end
	end
	table.sort(ids, function(a, b)
		return Items[Crafting.Recipes[a].output].displayName < Items[Crafting.Recipes[b].output].displayName
	end)
	for i, id in ids do
		local recipe = Crafting.Recipes[id]
		local output = Items[recipe.output]
		local level = if recipe.workshopLevel then `  ·  needs L{recipe.workshopLevel}` else ""
		local text =
			`{if recipe.count > 1 then `{recipe.count}x ` else ""}{output.displayName}  ·  {costText(recipe)}{level}`
		ItemUi.row(recipeList, i, text, ItemUi.colorOf(output), {
			{
				text = "Craft",
				onClick = function()
					Net.get("RequestCraft"):FireServer(id)
				end,
			},
		}, 60)
	end

	inventory:OnChanged(function(snapshot: any)
		local parts: { string } = {}
		for _, material in Crafting.Materials do
			table.insert(parts, `{material} {(snapshot.materials or {})[material] or 0}`)
		end
		materialsLabel.Text = "Materials: " .. table.concat(parts, "   ")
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
									Net.get("RequestSalvage"):FireServer(item.uid)
								end,
							},
						},
						64
					)
				end
			end
		end
	end)
end

return CraftingWindow
