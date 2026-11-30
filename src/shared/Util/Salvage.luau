--!strict
-- What salvaging a valuable gives (UPDATE_0.2 §4.2). Pure function shared by
-- the server (CraftingService does it) and the client (preview), and
-- unit-tested. Rules and numbers: Config/Crafting.

local Config = script.Parent.Parent.Config
local Items = require(Config.Items)
local Crafting = require(Config.Crafting)
local Rarity = require(Config.Rarity)
local ItemRules = require(script.Parent.ItemRules)

local Salvage = {}

-- Materials from one valuable (nil if it can't be salvaged). `bonus` is
-- the Wand Workshop's extra share (0.25 = +25%).
function Salvage.yield(item: { id: string, c: string? }, bonus: number?): { [string]: number }?
	local template = Items[item.id]
	if not template or template.kind ~= "Valuable" then
		return nil
	end
	local kinds = Crafting.SalvageByTheme[template.theme or ""] or { "Metal" }
	local total = math.max(1, math.floor(template.goldValue / Crafting.goldPerMaterial))
	total = math.max(1, math.floor(total * (1 + (bonus or 0)) + 0.5))
	local result: { [string]: number } = {}
	for i = 1, total do
		local kind = kinds[(i - 1) % #kinds + 1]
		result[kind] = (result[kind] or 0) + 1
	end
	local rarity = ItemRules.rarityOf(template)
	-- Epic and above (0.3: includes Mythical and Divine)
	if (table.find(Rarity.Order, rarity) or 1) >= (table.find(Rarity.Order, "Epic") :: number) then
		result.Essence = (result.Essence or 0) + 1
	end
	return result
end

return Salvage
