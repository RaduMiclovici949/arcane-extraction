--!strict
-- A shop window listing Config/Shops offers, shared by the Tavern shop and
-- the home shop. `lockedReason(offer)` (optional) greys out offers the player
-- can't buy yet and says why; the server checks the same rules on purchase.
-- Returns the scrolling list (so a caller can append extra rows) and a
-- refresh function to call when the lock state may have changed.
-- 0.48 ED-0.48-02 (both profiles): a tome of a spell you already know is
-- labelled "Known · replacement copy" with the Spellbook's replacement quote
-- (SpellbookSnapshot.offers: the same server quote the shop charges); a known
-- spell whose copy you still hold says so and keeps the shop price.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local Spells = require(Shared.Config.Spells)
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
	-- ED-0.48-02: spell id -> replacement quote (number) or true (known, copy held)
	local known: { [string]: number | boolean } = {}
	local refresh: () -> ()

	local restock = Ui.label(body, "", UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 22), 12, Ui.Colors.Muted)
	restock.TextXAlignment = Enum.TextXAlignment.Right
	local shownWindow = -1
	function refresh()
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
				local price = offer.price
				local spellId = template.kind == "Spell" and template.spellId or nil
				local learned = if spellId then known[spellId] else nil
				if typeof(learned) == "number" then
					price = learned -- the Spellbook's replacement quote (the server charges the same)
					text ..= `  ·  {Text.get("Ui.ShopWindow.KnownReplacement")}`
				elseif learned == true then
					text ..= `  ·  {Text.get("Ui.ShopWindow.KnownHeld")}`
				end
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
						text = `{price} g`,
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
	-- ED-0.48-02: learned spells and their replacement quotes (Spellbook owner)
	local function applySpellbook(snapshot: any)
		if type(snapshot) ~= "table" or not list.Parent then
			return
		end
		table.clear(known)
		for _, spellId in (if type(snapshot.learned) == "table" then snapshot.learned else {}) :: { any } do
			if type(spellId) == "string" and (Spells :: any)[spellId] then
				known[spellId] = true
			end
		end
		for _, quote in (if type(snapshot.offers) == "table" then snapshot.offers else {}) :: { any } do
			if type(quote) == "table" and type(quote.spellId) == "string" and type(quote.price) == "number" then
				known[quote.spellId] = quote.price
			end
		end
		refresh()
	end
	Net.get("SpellbookSnapshot").OnClientEvent:Connect(applySpellbook)
	local asking = false
	Net.get("InventorySnapshot").OnClientEvent:Connect(function()
		-- a bought / lost copy changes the replacement quotes: ask again (debounced)
		if asking or not list.Parent then
			return
		end
		asking = true
		task.delay(0.6, function()
			asking = false
			Net.get("RequestSpellbook"):FireServer()
		end)
	end)
	Net.get("RequestSpellbook"):FireServer()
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
