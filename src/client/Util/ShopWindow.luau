--!strict
-- A shop window listing Config/Shops offers, shared by the Tavern shop and
-- the home shop. `lockedReason(offer)` (optional) greys out offers the player
-- can't buy yet and says why; the server checks the same rules on purchase.
-- Returns the scrolling list (so a caller can append extra rows) and a
-- refresh function to call when the lock state may have changed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local ShopRotation = require(Shared.Util.ShopRotation)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Ui)
local ItemUi = require(script.Parent.ItemUi)

local ShopWindow = {}

local RequestBuy = Net.get("RequestBuy")

export type Options = {
	stationType: string,
	title: string,
	note: string,
	offers: { any },
	lockedReason: ((offer: any) -> string?)?,
}

function ShopWindow.build(stations: any, options: Options): (ScrollingFrame, () -> ())
	local body = stations:window(options.stationType, options.title, Vector2.new(540, 420))
	Ui.label(body, options.note, UDim2.new(1, 0, 0, 34), UDim2.fromOffset(0, 0), 13, Ui.Colors.Muted)
	local list = Ui.list(body, UDim2.new(1, 0, 1, -40), UDim2.fromOffset(0, 40))
	local rows: { Frame } = {}

	local restock = Ui.label(body, "", UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 22), 12, Ui.Colors.Muted)
	restock.TextXAlignment = Enum.TextXAlignment.Right
	local shownWindow = -1
	local function refresh()
		for _, row in rows do
			row:Destroy()
		end
		table.clear(rows)
		-- 0.46 M6.7: only this window's stock (the server checks the same rule)
		local now = workspace:GetServerTimeNow()
		shownWindow = ShopRotation.window(now)
		local inStock = ShopRotation.list(options.offers, function(offer: any)
			local template = Items[offer.templateId]
			return offer.templateId, if template then template.tier else nil
		end, now)
		for i, offer in inStock do
			local template = Items[offer.templateId]
			if template then
				local detail = ItemUi.detail(offer.templateId)
				local text = if detail ~= "" then `{template.displayName}  ·  {detail}` else template.displayName
				-- 0.47 C04: crafting materials an offer also takes (material sink)
				if offer.materials then
					local parts: { string } = {}
					for material, count in offer.materials do
						table.insert(parts, `{material} {count}`)
					end
					table.sort(parts)
					text ..= Text.format("Ui.ShopWindow.AlsoMaterials", { materials = table.concat(parts, ", ") })
				end
				local locked = if options.lockedReason then options.lockedReason(offer) else nil
				local actions: { ItemUi.Action } = {}
				if locked then
					text ..= `  ·  {locked}`
				else
					table.insert(actions, {
						text = `{offer.price} g`,
						onClick = function()
							RequestBuy:FireServer(offer.templateId)
						end,
					})
				end
				table.insert(rows, ItemUi.row(list, i, text, template.tier, actions, 72))
			end
		end
	end
	refresh()
	task.spawn(function()
		while list.Parent do
			local now = workspace:GetServerTimeNow()
			local window, nextAt = ShopRotation.window(now)
			if window ~= shownWindow then
				refresh()
			end
			restock.Text =
				Text.format("Ui.ShopWindow.NewStockInEssentials", { formatDuration = Ui.formatDuration(nextAt - now) })
			task.wait(1)
		end
	end)
	return list, refresh
end

return ShopWindow
