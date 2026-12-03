--!strict
-- Pre-deploy preview (0.46 WP16; D.J12, FD42.32.a-c, QOL.23/24). Pure: the
-- map board (client Util/MapBoardWindow) shows it before Join; Lune tests
-- pin it. Display only: the server still decides admission and losses.
--   rows      every item you bring (equipped + packed) and what death does
--             to it: "free kit" (bound, reclaimable for free), "Sigil"
--             (an armed Restoration Sigil would restore it; same rule as
--             server Util/SigilRules: most valuable first within coverage)
--             or "at risk"
--   atRisk    gold value lost on death; covered = value a Sigil restores
--   warnings  empty spell slots, no wand / armor, no consumables, value at
--             stake, and the board's own refusal (gear score / level)

local Items = require(script.Parent.Parent.Config.Items)
local ItemRules = require(script.Parent.ItemRules)

local DeployPreview = {}

export type Row = { uid: string, name: string, value: number, status: "free kit" | "Sigil" | "at risk" }
export type Preview = { rows: { Row }, atRisk: number, covered: number, warnings: { string } }
export type Input = {
	equipped: { [string]: any },
	packed: { any },
	spellSlots: number,
	sigilArmed: boolean,
	sigilCredits: number,
	coverage: number,
	refusal: string?,
}

function DeployPreview.valueOf(item: any): number
	local price = ItemRules.sellPrice(item)
	if price then
		return price
	end
	local template = (Items :: any)[item.id]
	return if template and template.goldValue and not item.bound then template.goldValue else 0
end

local function nameOf(item: any): string
	local template = (Items :: any)[item.id]
	return if template then template.displayName else tostring(item.id)
end

function DeployPreview.compute(input: Input): Preview
	local brought: { any } = {}
	local emptySlots = 0
	local spells = input.equipped.Spells or {}
	for index = 1, input.spellSlots do
		local item = spells[index]
		if item then
			table.insert(brought, item)
		else
			emptySlots += 1
		end
	end
	for key, slot in input.equipped do
		if key ~= "Spells" and slot then
			table.insert(brought, slot)
		end
	end
	local consumables = 0
	for _, item in input.packed do
		table.insert(brought, item)
		local template = (Items :: any)[item.id]
		if template and template.kind == "Consumable" then
			consumables += 1
		end
	end
	-- Sigil cover: most valuable first while it fits (Util/SigilRules)
	local covered: { [string]: boolean } = {}
	local coveredValue = 0
	if input.sigilArmed and input.sigilCredits > 0 then
		local candidates = {}
		for _, item in brought do
			local value = DeployPreview.valueOf(item)
			if not item.bound and value > 0 then
				table.insert(candidates, { item = item, value = value })
			end
		end
		table.sort(candidates, function(a, b)
			if a.value ~= b.value then
				return a.value > b.value
			end
			return a.item.uid < b.item.uid
		end)
		local left = input.coverage
		for _, candidate in candidates do
			if candidate.value <= left then
				covered[candidate.item.uid] = true
				coveredValue += candidate.value
				left -= candidate.value
			end
		end
	end
	local rows: { Row } = {}
	local atRisk = 0
	for _, item in brought do
		local value = DeployPreview.valueOf(item)
		local status: "free kit" | "Sigil" | "at risk" = if item.bound
			then "free kit"
			elseif covered[item.uid] then "Sigil"
			else "at risk"
		if status == "at risk" then
			atRisk += value
		end
		table.insert(rows, { uid = item.uid, name = nameOf(item), value = value, status = status })
	end
	table.sort(rows, function(a, b)
		if a.value ~= b.value then
			return a.value > b.value
		end
		return a.uid < b.uid
	end)
	local warnings: { string } = {}
	if input.refusal then
		table.insert(warnings, input.refusal)
	end
	if emptySlots > 0 then
		table.insert(warnings, `{emptySlots} empty spell slot(s): equip a tome first`)
	end
	if not input.equipped.Wand then
		table.insert(warnings, "No wand equipped")
	end
	if not input.equipped.Armor then
		table.insert(warnings, "No armor equipped: you have no plates")
	end
	if consumables == 0 then
		table.insert(warnings, "No consumables packed (heal scrolls, potions)")
	end
	if atRisk > 0 then
		table.insert(warnings, `{atRisk} gold of gear and items at risk if you die`)
	end
	return { rows = rows, atRisk = atRisk, covered = coveredValue, warnings = warnings }
end

return table.freeze(DeployPreview)
