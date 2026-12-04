--!strict
-- Recipe lookups for item inspection and tracked recipes (0.46 WP11,
-- QOL.13). Pure: the stash inspection strip and the crafting windows show
-- which recipes make / use an item and, for tracked recipes, how many of
-- each ingredient you have.

local Crafting = require(script.Parent.Parent.Config.Crafting)
local Items = require(script.Parent.Parent.Config.Items)
local ReleaseGates = require(script.Parent.ReleaseGates)

export type Need = { name: string, have: number, need: number }
export type Status = { recipeId: string, label: string, needs: { Need }, ready: boolean }

local RecipeIndex = {}

local function sorted(list: { string }): { string }
	table.sort(list)
	return list
end

-- Recipe ids whose output is this item.
function RecipeIndex.making(templateId: string): { string }
	local out: { string } = {}
	for id, recipe in Crafting.Recipes do
		if recipe.output == templateId then
			table.insert(out, id)
		end
	end
	return sorted(out)
end

-- Recipe ids that take this item (valuable) or this material.
function RecipeIndex.using(templateIdOrMaterial: string): { string }
	local out: { string } = {}
	for id, recipe in Crafting.Recipes do
		if (recipe.valuables and recipe.valuables[templateIdOrMaterial]) or recipe.materials[templateIdOrMaterial] then
			table.insert(out, id)
		end
	end
	return sorted(out)
end

function RecipeIndex.label(recipeId: string): string
	local recipe = Crafting.Recipes[recipeId]
	local output = recipe and Items[recipe.output]
	if not recipe or not output then
		return recipeId
	end
	return (if recipe.count > 1 then `{recipe.count}x ` else "") .. output.displayName
end

-- Template id -> count, from a stash list.
function RecipeIndex.counts(stash: { any }): { [string]: number }
	local counts: { [string]: number } = {}
	for _, item in stash do
		if type(item) == "table" and type(item.id) == "string" then
			counts[item.id] = (counts[item.id] or 0) + 1
		end
	end
	return counts
end

-- Have / need for every ingredient of a recipe (materials, valuables, gold).
function RecipeIndex.status(
	recipeId: string,
	materials: { [string]: number },
	stashCounts: { [string]: number },
	gold: number
): Status?
	local recipe = Crafting.Recipes[recipeId]
	if not recipe then
		return nil
	end
	local needs: { Need } = {}
	for material, count in recipe.materials do
		table.insert(needs, { name = material, have = materials[material] or 0, need = count })
	end
	for templateId, count in (recipe.valuables or {}) :: { [string]: number } do
		local template = Items[templateId]
		table.insert(needs, {
			name = if template then template.displayName else templateId,
			have = stashCounts[templateId] or 0,
			need = count,
		})
	end
	table.sort(needs, function(a, b)
		return a.name < b.name
	end)
	if (recipe.gold or 0) > 0 then
		table.insert(needs, { name = "gold", have = gold, need = recipe.gold :: number })
	end
	local ready = true
	for _, n in needs do
		ready = ready and n.have >= n.need
	end
	return { recipeId = recipeId, label = RecipeIndex.label(recipeId), needs = needs, ready = ready }
end

function RecipeIndex.statusText(status: Status): string
	local parts: { string } = {}
	for _, n in status.needs do
		table.insert(parts, `{n.name} {math.min(n.have, n.need)}/{n.need}`)
	end
	return `{status.label}{if status.ready then " (ready)" else ""}: {table.concat(parts, ", ")}`
end

-- The inspection text for an item: recipes that make it, recipes that use
-- it, and the status of every tracked recipe that needs it.
function RecipeIndex.inspect(
	templateId: string,
	tracked: { string },
	materials: { [string]: number },
	stashCounts: { [string]: number },
	gold: number
): string
	local parts: { string } = {}
	-- 0.47 H release: recipes a flag holds back (Shared/Util/ReleaseGates) are not shown
	local making: { string } = {}
	for _, id in RecipeIndex.making(templateId) do
		local recipe = Crafting.Recipes[id]
		if ReleaseGates.recipeLive(id, recipe) then
			table.insert(making, `{id} ({Crafting.FacilityNames[recipe.where] or recipe.where})`)
		end
	end
	if #making > 0 then
		table.insert(parts, "Made by: " .. table.concat(making, ", "))
	end
	local using: { string } = {}
	for _, id in RecipeIndex.using(templateId) do
		if ReleaseGates.recipeLive(id, Crafting.Recipes[id]) then
			table.insert(using, RecipeIndex.label(id))
		end
	end
	if #using > 0 then
		table.insert(parts, "Used in: " .. table.concat(using, ", "))
	end
	for _, recipeId in tracked do
		local recipe = Crafting.Recipes[recipeId]
		if recipe and recipe.valuables and recipe.valuables[templateId] then
			local status = RecipeIndex.status(recipeId, materials, stashCounts, gold)
			if status then
				table.insert(parts, "Tracked " .. RecipeIndex.statusText(status))
			end
		end
	end
	return if #parts > 0 then table.concat(parts, ". ") else "Not used by any recipe."
end

return RecipeIndex
