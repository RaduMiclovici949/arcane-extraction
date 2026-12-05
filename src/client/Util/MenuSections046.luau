--!strict
-- 0.46 WP16 menu sections (display + intent only; the server decides):
--   Market (extends the existing tab): price context for the selected item,
--     saved searches (QOL.40), buy orders (GC.F.5): place / cancel / sell to
--     the oldest order at your price.
--   Shop (extends the MOCK shop): purchase history + 30-day spending limit
--     (M12.13), boosts / club state, the Arcane Chronicle season (A22).
--   Social (new tab): privacy for invites, trades, duels, inspect, emotes
--     (FD42.55), recent players (QOL.50), players nearby and friends here
--     (QOL.51) with Inspect / Invite / Trade / Duel.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local Lineages = require(Shared.Config.Lineages)
local Factions = require(Shared.Config.Factions)
local Regions = require(Shared.Config.Regions)
local Text = require(Shared.Util.Text)
local IdentityStats = require(Shared.Util.IdentityStats)
local StatNames = require(Shared.Util.StatNames)
local LineageOdds = require(Shared.Util.LineageOdds)
local IdentityPreview = require(Shared.Util.IdentityPreview)
local IdentityLore047 = require(Shared.Config.IdentityLore047)
local Nav = require(script.Parent.Nav)
local DisplayNames = require(Shared.Util.DisplayNames)
local MenuKit = require(script.Parent.MenuKit)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local UiRules = require(Shared.Util.UiRules)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Ui)
local IdentityView047 = require(script.Parent.IdentityView047)
local SocialView047 = require(script.Parent.SocialView047)
local LineageViewport = require(script.Parent.LineageViewport)
local EntryRules = require(Shared.Util.EntryRules)

local LocalPlayer = Players.LocalPlayer

local MenuSections046 = {}

export type Context = {
	row: (text: string, buttonText: string?, onClick: (() -> ())?) -> (),
	snapshots: { [string]: any },
	rerender: () -> (),
	marketTemplate: () -> string?,
	marketSearch: () -> string,
	priceText: () -> string,
	list: ScrollingFrame,
	kit: () -> MenuKit.Kit, -- 0.48 redesign: the current page's building blocks
}

MenuSections046.Remotes = {
	"PriceContext",
	"OrderBook",
	"PurchaseHistory",
	"SeasonSnapshot",
	"RecentPlayers",
	"PresetQuote",
	"IdentitySnapshot",
	"ExhibitionList", -- 0.47 H02 (Util/SocialView047)
	"CommunityStatus047",
}

local PRIVACY = { "Invites", "Trades", "Duels", "Inspect", "Emotes" }
local NEXT = { Everyone = "Friends", Friends = "Nobody", Nobody = "Everyone" }

local function name(templateId: string): string
	local template = Items[templateId]
	return if template then template.displayName else templateId
end

-- FD42.30.b: under each preset, "Buy missing" asks for a quote; the quote
-- lists every piece and its price, and Buy sends back the quote's version.
function MenuSections046.presetQuote(
	row: (string, string?, (() -> ())?) -> (),
	snapshots: { [string]: any },
	index: number
)
	local answer = snapshots.PresetQuote
	local quote = answer and answer.index == index and answer.quote
	local refill = answer and answer.refill == true
	if not quote then
		row("", "Buy missing", function()
			Net.get("RequestPreset"):FireServer(index, "Quote")
		end)
		-- FD42.31: refill the consumables this preset was saved with
		row("", "Refill consumables", function()
			Net.get("RequestPreset"):FireServer(index, "RefillQuote")
		end)
		return
	end
	if refill then
		row("    Refill: owned copies are packed first; the rest is bought.")
		for _, line in quote.lines do
			row(`    buy {name(line.templateId)} · {line.price} gold`)
		end
		for _, templateId in quote.unavailable do
			row(`    {name(templateId)}: not sold in the Tavern right now`)
		end
		row(
			if #quote.lines > 0
				then `    Total {quote.total} gold, then pack`
				else "    Nothing to buy: pack owned copies",
			"Confirm",
			function()
				snapshots.PresetQuote = nil
				Net.get("RequestPreset"):FireServer(index, "Refill", quote.version)
			end
		)
		row("", "Cancel", function()
			snapshots.PresetQuote = nil
		end)
		return
	end
	for _, line in quote.lines do
		row(`    buy {name(line.templateId)} · {line.price} gold`)
	end
	for _, templateId in quote.unavailable do
		row(`    {name(templateId)}: not sold in the Tavern right now`)
	end
	if #quote.lines == 0 then
		row("    Nothing missing can be bought here.")
	else
		row(`    Total {quote.total} gold`, "Buy all", function()
			snapshots.PresetQuote = nil
			Net.get("RequestPreset"):FireServer(index, "Buy", quote.version)
		end)
	end
end

function MenuSections046.install(sections: { [string]: () -> () }, ctx: Context)
	local row = ctx.row
	local snapshots = ctx.snapshots
	local asked: { [string]: boolean } = {}

	local baseMarket = sections.Market
	sections.Market = function()
		baseMarket()
		local templateId = ctx.marketTemplate()
		-- saved searches
		local history = snapshots.MarketHistory
		local query = string.match(ctx.marketSearch(), "^%s*(.-)%s*$") or ""
		if query ~= "" then
			row(`Save the search "{query}"`, "Save", function()
				Net.get("RequestSaveSearch"):FireServer(query)
			end)
		end
		for _, saved in history and history.searches or {} do
			row(`Saved: {saved.Query}{if saved.Rarity then ` ({saved.Rarity})` else ""}`, "Remove", function()
				Net.get("RequestSaveSearch"):FireServer(saved.Query, saved.Rarity, true)
			end)
		end
		-- buy orders
		local book = snapshots.OrderBook
		if templateId then
			if not asked[templateId] then
				asked[templateId] = true
				Net.get("RequestPriceContext"):FireServer(templateId)
				Net.get("RequestOrders"):FireServer(templateId)
			end
			local context = snapshots.PriceContext
			if context and context.templateId == templateId then
				local parts = {}
				if context.shop then
					table.insert(parts, `shop {context.shop}`)
				end
				if context.merchant then
					table.insert(parts, `merchants pay {context.merchant}`)
				end
				if context.cheapest then
					table.insert(parts, `cheapest listing {context.cheapest}`)
				end
				row(`Price context: {if #parts > 0 then table.concat(parts, " · ") else "no reference prices"}`)
			end
			local price = tonumber(ctx.priceText())
			if price and price > 0 and price % 1 == 0 then
				row(`Place a buy order: {name(templateId)} for {price} gold (held until it fills)`, "Order", function()
					Net.get("RequestBuyOrder"):FireServer(templateId, nil, price)
				end)
			else
				row("Type a price above to place a buy order for this item.")
			end
			if book and book.templateId == templateId then
				row(`Open buy orders: {#book.open}`)
				for i = 1, math.min(5, #book.open) do
					local order = book.open[i]
					row(
						`  wants {name(order.templateId)}{if order.rarity then ` ({order.rarity})` else ""} for {order.price} gold`
					)
				end
				local inventory = snapshots.InventorySnapshot
				for _, item in inventory and inventory.stash or {} do
					if item.id == templateId and #book.open > 0 then
						row(
							`Sell your {name(item.id)} to the oldest order paying at least {price or 1}`,
							"Sell",
							function()
								Net.get("RequestFillOrder"):FireServer(item.uid, price or 1)
							end
						)
						break
					end
				end
			end
		end
		if book then
			for _, order in book.mine do
				local text = `Your order: {name(order.templateId)} for {order.price} gold · {order.state}`
				if order.state == "Open" then
					row(text, "Cancel", function()
						Net.get("RequestCancelOrder"):FireServer(order.id)
					end)
				else
					row(text)
				end
			end
		else
			Net.get("RequestOrders"):FireServer(nil)
			snapshots.OrderBook = { mine = {}, open = {} }
		end
	end

	local baseShop = sections.Shop
	sections.Shop = function()
		local history = snapshots.PurchaseHistory
		if not history then
			Net.get("RequestPurchaseHistory"):FireServer()
			Net.get("RequestSeason"):FireServer()
			snapshots.PurchaseHistory = { rows = {}, spent30 = 0, limit = 0, paidGoldWeek = 0 }
			history = snapshots.PurchaseHistory
		end
		row(
			`Spent in the last 30 days: {history.spent30} (mock) · limit: {if history.limit > 0
				then history.limit
				else "none"}`
		)
		for _, limit in { 0, 500, 2000 } do
			if history.limit ~= limit then
				row(`  Set the 30-day limit to {if limit == 0 then "none" else limit}`, "Set", function()
					Net.get("RequestSetSpendLimit"):FireServer(limit)
				end)
			end
		end
		row(`Paid gold this week: {history.paidGoldWeek} / 10000`)
		if (history.boostXP or 0) > 0 then
			row(`XP boost: {math.ceil(history.boostXP / 60)} active minutes left`)
		end
		if (history.boostMastery or 0) > 0 then
			row(`Mastery boost: {math.ceil(history.boostMastery / 60)} active minutes left`)
		end
		if history.club then
			row("Archmage Club active: +10 % XP, +5 % mastery, +10 % research speed, 3 more presets")
		end
		local season = snapshots.SeasonSnapshot
		if season then
			row(
				`Arcane Chronicle {season.id}: level {season.level} / 30 · {season.xp} season XP{if season.premium
					then " · premium"
					else ""}`
			)
			local claimed: { [string]: boolean } = {}
			for _, key in season.claimed do
				claimed[key] = true
			end
			for level = 1, season.level do
				for _, track in { "Free", "Premium" } do
					local reward = (if track == "Free" then season.free else season.premiumRewards)[level]
						or (if track == "Free" then season.free else season.premiumRewards)[tostring(level)]
					if reward and not claimed[`{level}:{track}`] and (track == "Free" or season.premium) then
						row(`  Level {level} {track} reward`, "Claim", function()
							Net.get("RequestSeasonClaim"):FireServer(level, track)
						end)
					end
				end
			end
		end
		row("Purchase history (mock)")
		for i = 1, math.min(10, #history.rows) do
			local entry = history.rows[i]
			row(
				`  {DisplayNames.product(entry.sku)} · {Text.get("Language.Purchase.Result." .. tostring(entry.result))} · {entry.price}`
			)
		end
		baseShop()
	end

	-- M9.10 / CC.6: faction standings on the Chronicle tab
	local baseChronicle = sections.Chronicle
	if baseChronicle then
		-- 0.47 D04 (server attribute Factions047): seven identities, rivals
		-- shown (never enforced), and per-region standing
		local function repOf(key: string): number
			local points = LocalPlayer:GetAttribute(`Rep_{key}`)
			return if typeof(points) == "number" then points else 0
		end
		-- 0.48 founder reassessment: one card per faction with a standing bar,
		-- and a bar per region, instead of two screens of indented lines
		local function factionCards(kit: any)
			kit.heading(Text.get("Ui.Factions047.Header"))
			kit.text(Text.get("Ui.Factions048.How"), true)
			local all = table.clone(Factions.List)
			for _, faction in Factions.List047 do
				table.insert(all, faction)
			end
			for _, faction in all do
				local value = repOf(faction.key)
				local _, standing = Factions.standing(value)
				local toNext = Factions.toNext(value)
				local lines = { faction.blurb }
				local rival = Factions.Rivals[faction.id]
				local rivalFaction = if rival then Factions.byId(rival) else nil
				if faction.key == "Scholar" then
					table.insert(lines, Text.get("Ui.Factions047.EarnScholar"))
				elseif faction.key == "Explorer" then
					table.insert(lines, Text.get("Ui.Factions047.EarnExplorer"))
				end
				if rivalFaction then
					local rivalLine = string.gsub(
						Text.format("Ui.Factions047.Rival", { rival = rivalFaction.displayName }),
						"^%s+",
						""
					)
					table.insert(lines, rivalLine)
				end
				kit.card({
					title = faction.displayName,
					subtitle = standing,
					lines = lines,
					progress = if toNext
						then { have = value, need = value + toNext, label = Text.get("Ui.Factions048.ToNext") }
						else nil,
				})
			end
			kit.heading(Text.get("Ui.Factions047.RegionsHeader"))
			kit.text(Text.get("Ui.Factions048.RegionsHow"), true)
			for _, region in Regions.List do
				local value = repOf(Factions.Regional.KeyPrefix .. region.id)
				local _, standing = Factions.regionalStanding(value)
				local toNext = Factions.regionalToNext(value)
				if toNext then
					kit.progress(
						Text.format("Ui.Factions048.RegionBar", { region = region.displayName, standing = standing }),
						value,
						value + toNext
					)
				else
					kit.row(
						Text.format("Ui.Factions048.RegionBar", { region = region.displayName, standing = standing })
					)
				end
			end
		end
		local function factions047()
			if FeatureFlags.isEnabled("Ui048") then
				factionCards(ctx.kit())
				return
			end
			row(Text.get("Ui.Factions047.Header"))
			local all = table.clone(Factions.List)
			for _, faction in Factions.List047 do
				table.insert(all, faction)
			end
			for _, faction in all do
				local value = repOf(faction.key)
				local _, standing = Factions.standing(value)
				local toNext = Factions.toNext(value)
				row(Text.format("Ui.Factions047.Row", {
					name = faction.displayName,
					standing = standing,
					points = value,
					toNext = if toNext then Text.format("Ui.Factions047.ToNext", { points = toNext }) else "",
					blurb = faction.blurb,
				}))
				local rival = Factions.Rivals[faction.id]
				local rivalFaction = if rival then Factions.byId(rival) else nil
				if rivalFaction then
					row(Text.format("Ui.Factions047.Rival", { rival = rivalFaction.displayName }))
				elseif faction.key == "Scholar" then
					row(Text.get("Ui.Factions047.EarnScholar"))
				elseif faction.key == "Explorer" then
					row(Text.get("Ui.Factions047.EarnExplorer"))
				end
			end
			row(Text.get("Ui.Factions047.RegionsHeader"))
			for _, region in Regions.List do
				local value = repOf(Factions.Regional.KeyPrefix .. region.id)
				local _, standing = Factions.regionalStanding(value)
				local toNext = Factions.regionalToNext(value)
				row(Text.format("Ui.Factions047.RegionRow", {
					region = region.displayName,
					standing = standing,
					points = value,
					toNext = if toNext then Text.format("Ui.Factions047.ToNext", { points = toNext }) else "",
				}))
			end
		end
		sections.Chronicle = function()
			if LocalPlayer:GetAttribute("Factions047") == true then
				factions047()
				baseChronicle()
				return
			end
			row("Factions")
			for _, faction in Factions.List do
				local points = LocalPlayer:GetAttribute(`Rep_{faction.key}`)
				local value = if typeof(points) == "number" then points else 0
				local _, standing = Factions.standing(value)
				local toNext = Factions.toNext(value)
				row(
					`  {faction.displayName}: {standing} ({value}{if toNext then `, {toNext} to next` else ""}) · {faction.blurb}`
				)
			end
			baseChronicle()
		end
	end

	-- 0.46 WP16 identity: Paths, Essence Archive, tickets, shards, switching
	local function statLine(lineageId: string?, pathId: string?, level: number): string
		local parts = {}
		for _, modifier in IdentityStats.modifiers(lineageId, pathId, level) do
			table.insert(parts, `{StatNames.label(modifier.stat)} +{math.floor(modifier.value * 1000 + 0.5) / 10}%`)
		end
		return if #parts > 0 then table.concat(parts, ", ") else "no bonuses"
	end
	sections.Identity = function()
		local s = snapshots.IdentitySnapshot
		if not s then
			if not asked.Identity then
				asked.Identity = true
				Net.get("RequestIdentity"):FireServer()
			end
			row("Loading...")
			return
		end
		-- 0.48 WP08 (Ui048, PX04-41 / 42): who you are before any number
		local loreFirst = FeatureFlags.isEnabled("Ui048")
		if loreFirst then
			for _, line in UiRules.identityLines(s.lineage, if s.path ~= "" then s.path else nil) do
				row(Text.format(line.key, line.args))
			end
			row(Text.get("Ui.Identity048.Numbers"))
		end
		local lineage = Lineages.ById[s.lineage]
		row(
			`Lineage: {lineage and lineage.displayName or "?"} ({lineage and lineage.rarity or "?"}) · Path: {s.path ~= "" and s.path or "none"} (mastery {s.pathLevel})`
		)
		row(`  Now: {statLine(s.lineage, if s.path ~= "" then s.path else nil, s.pathLevel)}`)
		if not s.hub then
			row("Identity changes happen in the Tavern or at home.")
		end
		-- Paths
		row("Your Paths")
		for pathId, level in s.paths do
			row(
				`  {pathId} (mastery {level}) · {statLine(s.lineage, pathId, level)}`,
				`Switch ({s.switchCost}g)`,
				function()
					Net.get("RequestIdentitySwitch"):FireServer({ path = pathId })
				end
			)
		end
		if s.pathChosen then
			row(`Learn another Path: {s.pathCost} gold each (or mock: random 49, chosen 199)`)
			for _, pathId in s.unowned do
				row(`  {pathId} · {statLine(s.lineage, pathId, 1)}`, "Unlock", function()
					Net.get("RequestUnlockPath"):FireServer(pathId) -- the server answers with a fresh snapshot
				end)
			end
			if #s.unowned > 0 then
				row(
					`  Random Path (mock): each unowned Path 1/{#s.unowned} = {math.floor(1000 / #s.unowned) / 10}%`,
					"Mock buy",
					function()
						Net.get("RequestMockPurchase"):FireServer("PathRandom")
					end
				)
			end
		end
		-- Essence Archive
		local saved = 0
		for _, entry in s.archive do
			if not entry.pending then
				saved += 1
			end
		end
		row(`Essence Archive ({saved}/{s.capacity})`)
		local pendingId = nil
		for _, entry in s.archive do
			if entry.pending then
				pendingId = entry.lineage
			end
		end
		if pendingId then
			-- 0.48 final corrections: a full preview before choosing what the
			-- new lineage replaces (who it is, what it gives, how it compares)
			local lore = IdentityLore047.Lineages[pendingId]
			row(Text.format("Ui.IdentityPreview.Waiting", { title = IdentityPreview.title(pendingId) }))
			if lore then
				row(Text.format("Ui.Identity048.Lore", { text = lore.lore }))
			end
			row(Text.format("Ui.IdentityPreview.Gives", { list = IdentityPreview.describe(pendingId) }))
			local active = Lineages.ById[s.lineage]
			row(Text.format("Ui.IdentityPreview.VsActive", {
				name = active and active.displayName or "",
				list = IdentityPreview.compare(pendingId, s.lineage),
			}))
			row(Text.get("Ui.IdentityPreview.HowItWorks"))
			for index, entry in s.archive do
				if not entry.pending then
					local old = Lineages.ById[entry.lineage]
					row(
						Text.format("Ui.IdentityPreview.ReplaceRow", {
							name = old and old.displayName or "",
							rarity = old and old.rarity or "",
							lose = IdentityPreview.describe(entry.lineage),
						}),
						Text.get("Ui.IdentityPreview.Replace"),
						function()
							Net.get("RequestArchiveResolve"):FireServer(index)
						end
					)
				end
			end
			row(
				Text.format("Ui.IdentityPreview.DiscardRow", { name = IdentityPreview.title(pendingId) }),
				Text.get("Ui.IdentityPreview.Discard"),
				function()
					Net.get("RequestArchiveResolve"):FireServer(0)
				end
			)
		end
		for index, entry in s.archive do
			local l = Lineages.ById[entry.lineage]
			local label = `  {l and l.displayName or entry.lineage} ({l and l.rarity or "?"})`
			if entry.pending then
				continue
			else
				row(
					`{label} · {statLine(entry.lineage, if s.path ~= "" then s.path else nil, s.pathLevel)}`,
					`Switch ({s.switchCost}g)`,
					function()
						Net.get("RequestIdentitySwitch"):FireServer({ lineage = index })
					end
				)
			end
		end
		-- tickets, paid rolls, shards
		row(`Lineage tickets: {s.tickets} (weekly contracts, levels 10/35/60/100, Ascension)`, "Roll", function()
			Net.get("RequestLineageRoll"):FireServer(false)
		end)
		-- the chances of a ticket roll, shown with the button (A07)
		for _, odds in LineageOdds.rows(false) do
			row(Text.format("Ui.Menu.OddsEach", {
				rarity = odds.rarity,
				percent = odds.percent,
				each = LineageOdds.format(odds.each),
				names = table.concat(odds.names, ", "),
			}))
		end
		if s.paidRolls > 0 then
			row(`Paid lineage rolls (mock): {s.paidRolls}`, "Roll", function()
				Net.get("RequestLineageRoll"):FireServer(true)
			end)
		end
		row(`Aether Shards: {s.shards} · redeem a chosen lineage`)
		for _, l in Lineages.List do
			local cost = s.shardCost[l.rarity]
			if cost and l.rarity ~= "Common" and s.shards >= cost then
				row(`  {l.displayName} ({l.rarity}) · {cost} shards`, "Redeem", function()
					Net.get("RequestRedeemLineage"):FireServer(l.id)
				end)
			end
		end
		-- 0.47 G01: lore, lineage evolution and Path journeys
		IdentityView047.rows(row, s, ctx.rerender, loreFirst)
	end

	-- 0.48 redesign (Ui048): Character › Overview / Lineage / Paths. The same
	-- identity snapshot and remotes as the inherited Identity page (kept for
	-- the flag-off build), laid out as headed cards that say what each thing
	-- is, what it gives and what you can do with it now.
	local function identity(): any?
		local s = snapshots.IdentitySnapshot
		if not s then
			if not asked.Identity then
				asked.Identity = true
				Net.get("RequestIdentity"):FireServer()
			end
			ctx.kit().empty(Text.get("Ui.Character.Loading"))
		end
		return s
	end
	local function pathOf(s: any): string?
		return if s.path ~= "" then s.path else nil
	end
	local function gold(n: number): string
		return Text.format("Ui.Character.Gold", { n = n })
	end
	local open: { [string]: true? } = {}

	-- 0.48 founder amendment (Entry048, Entry lane): lineage slots = the
	-- active lineage + the Essence Archive (3 for a new character), each
	-- owned lineage shown on a small stage (Util/LineageViewport).
	local function entryOn(): boolean
		return FeatureFlags.isEnabled("Entry048") and FeatureFlags.isEnabled("Identities")
	end
	local function ownedLineages(s: any): { string }
		local owned = {}
		if s.lineage ~= "" then
			table.insert(owned, s.lineage)
		end
		for _, entry in s.archive do
			if not entry.pending then
				table.insert(owned, entry.lineage)
			end
		end
		return owned
	end
	local function slotLine(s: any): string
		local owned = #ownedLineages(s)
		return Text.format("Ui.Entry.Slots.Line", {
			used = owned,
			total = EntryRules.lineageSlots(s.capacity),
			saved = s.capacity,
		})
	end
	-- a strip of lineage slots: owned ones on a small stage, then empty ones
	local function slotStrip(kit: MenuKit.Kit, s: any)
		local total = EntryRules.lineageSlots(s.capacity)
		local owned = ownedLineages(s)
		local tile = if kit.width() < 420 then 104 else 124
		local perRow = math.max(1, math.floor(kit.width() / (tile + 8)))
		local rows = math.ceil(total / perRow)
		local canvas = kit.canvas(rows * (tile + 44) + 4)
		for index = 1, total do
			local column = (index - 1) % perRow
			local rowIndex = math.floor((index - 1) / perRow)
			local x, y = column * (tile + 8), rowIndex * (tile + 44)
			local id = owned[index]
			if id then
				local view = LineageViewport.new(canvas, UDim2.fromOffset(tile, tile), UDim2.fromOffset(x, y), nil)
				view.showLineage(id)
				local lineage = Lineages.ById[id]
				local caption = Ui.label(
					canvas,
					Text.format(if index == 1 then "Ui.Entry.Slots.Active" else "Ui.Entry.Slots.Saved", {
						name = lineage and lineage.displayName or "",
						rarity = lineage and lineage.rarity or "",
					}),
					UDim2.fromOffset(tile, 40),
					UDim2.fromOffset(x, y + tile + 2),
					11,
					lineage and Ui.rarityColor(lineage.rarity) or nil
				)
				caption.TextXAlignment = Enum.TextXAlignment.Center
				caption.TextYAlignment = Enum.TextYAlignment.Top
			else
				local empty = Ui.panel(canvas, UDim2.fromOffset(tile, tile), UDim2.fromOffset(x, y), nil)
				empty.BackgroundColor3 = Ui.Colors.PanelLight
				local label =
					Ui.label(empty, Text.get("Ui.Entry.Slots.Empty"), UDim2.fromScale(1, 1), nil, 12, Ui.Colors.Muted)
				label.TextXAlignment = Enum.TextXAlignment.Center
			end
		end
	end

	sections.IdentityOverview = function()
		local s = identity()
		if not s then
			return
		end
		local kit = ctx.kit()
		if entryOn() and s.lineage ~= "" then
			-- 0.48 founder amendment: the active lineage on a stage, the slot count
			local canvas = kit.canvas(190)
			local view = LineageViewport.new(canvas, UDim2.fromOffset(150, 190), UDim2.new(), { spin = true })
			view.showLineage(s.lineage)
			local about = Ui.label(
				canvas,
				Text.format("Ui.Entry.Slots.Overview", {
					title = IdentityPreview.title(s.lineage),
					gives = IdentityPreview.describe(s.lineage),
					slots = slotLine(s),
				}),
				UDim2.new(1, -162, 1, 0),
				UDim2.fromOffset(162, 0),
				14
			)
			about.TextYAlignment = Enum.TextYAlignment.Top
		end
		local lines = {}
		for index, line in UiRules.identityLines(s.lineage, pathOf(s)) do
			if index > 1 then
				table.insert(lines, Text.format(line.key, line.args))
			end
		end
		kit.card({
			title = IdentityPreview.title(s.lineage),
			lines = lines,
			accent = Ui.Colors.Gold,
			actions = {
				{
					text = Text.get("Ui.Character.SeeLineage"),
					onClick = function()
						Nav.open("Character", "Lineage")
					end,
				},
				{
					text = Text.get("Ui.Character.SeePaths"),
					onClick = function()
						Nav.open("Character", "Paths")
					end,
				},
			},
		})
		kit.card({
			title = Text.get("Ui.Character.GivesTitle"),
			lines = {
				statLine(s.lineage, pathOf(s), s.pathLevel),
				if pathOf(s)
					then Text.format("Ui.Character.PathMastery", { path = s.path, level = s.pathLevel })
					else Text.get("Ui.Character.NoPathYet"),
			},
			actions = {
				{
					text = Text.get("Ui.Character.FullSheet"),
					onClick = function()
						Net.get("RequestStatSheet"):FireServer()
					end,
				},
			},
		})
		if not s.hub then
			kit.text(Text.get("Ui.Character.HubOnly"), true)
		end
	end

	sections.IdentityLineage = function()
		local s = identity()
		if not s then
			return
		end
		local kit = ctx.kit()
		kit.text(Text.get("Ui.Character.LineageHow"), true)
		if entryOn() then
			-- 0.48 founder amendment: the lineage slots, each owned lineage's look,
			-- and where more lineages and more slots come from
			kit.heading(Text.format("Ui.Entry.Slots.Heading", { total = EntryRules.lineageSlots(s.capacity) }))
			kit.text(slotLine(s), true)
			slotStrip(kit, s)
			kit.card({
				title = Text.get("Ui.Entry.Slots.MoreTitle"),
				lines = { Text.get("Ui.Entry.Slots.MoreHow"), Text.get("Ui.Entry.Slots.PricePending") },
				actions = {
					{
						text = Text.get("Ui.Entry.Slots.OpenStore"),
						onClick = function()
							Nav.open("Items", "Trade")
						end,
					},
				},
			})
		end
		-- a new lineage waiting for a slot comes first: it blocks other gains
		local pendingId = nil
		for _, entry in s.archive do
			if entry.pending then
				pendingId = entry.lineage
			end
		end
		local active = Lineages.ById[s.lineage]
		if pendingId then
			local lore = IdentityLore047.Lineages[pendingId]
			local lines = {
				Text.format("Ui.IdentityPreview.Gives", { list = IdentityPreview.describe(pendingId) }),
				Text.format("Ui.IdentityPreview.VsActive", {
					name = active and active.displayName or "",
					list = IdentityPreview.compare(pendingId, s.lineage),
				}),
				Text.get("Ui.IdentityPreview.HowItWorks"),
			}
			if lore then
				table.insert(lines, 1, lore.lore)
			end
			local actions = {}
			for index, entry in s.archive do
				if not entry.pending then
					local old = Lineages.ById[entry.lineage]
					table.insert(actions, {
						text = Text.format("Ui.Character.ReplaceName", { name = old and old.displayName or "" }),
						onClick = function()
							Net.get("RequestArchiveResolve"):FireServer(index)
						end,
					})
				end
			end
			table.insert(actions, {
				text = Text.get("Ui.IdentityPreview.Discard"),
				onClick = function()
					Net.get("RequestArchiveResolve"):FireServer(0)
				end,
			})
			kit.card({
				title = Text.format("Ui.IdentityPreview.Waiting", { title = IdentityPreview.title(pendingId) }),
				lines = lines,
				accent = Ui.Colors.Gold,
				actions = actions,
			})
			for _, entry in s.archive do
				if not entry.pending then
					kit.text(
						Text.format("Ui.IdentityPreview.ReplaceRow", {
							name = Lineages.ById[entry.lineage] and Lineages.ById[entry.lineage].displayName or "",
							rarity = Lineages.ById[entry.lineage] and Lineages.ById[entry.lineage].rarity or "",
							lose = IdentityPreview.describe(entry.lineage),
						}),
						true
					)
				end
			end
		end
		kit.heading(Text.get("Ui.Character.ActiveLineage"))
		kit.card({
			title = IdentityPreview.title(s.lineage),
			lines = { Text.format("Ui.IdentityPreview.Gives", { list = IdentityPreview.describe(s.lineage) }) },
		})
		local saved = 0
		for _, entry in s.archive do
			if not entry.pending then
				saved += 1
			end
		end
		kit.heading(Text.format("Ui.Character.Archive", { saved = saved, capacity = s.capacity }))
		if saved == 0 then
			kit.empty(Text.get("Ui.Character.ArchiveEmpty"))
		end
		for index, entry in s.archive do
			if not entry.pending then
				kit.card({
					title = IdentityPreview.title(entry.lineage),
					lines = {
						Text.format("Ui.IdentityPreview.Gives", { list = IdentityPreview.describe(entry.lineage) }),
						Text.format("Ui.Character.SwitchChanges", {
							list = IdentityPreview.compare(entry.lineage, s.lineage),
						}),
					},
					actions = if s.hub
						then {
							{
								text = Text.format("Ui.Character.SwitchFor", { cost = gold(s.switchCost) }),
								onClick = function()
									Net.get("RequestIdentitySwitch"):FireServer({ lineage = index })
								end,
							},
						}
						else nil,
				})
			end
		end
		kit.heading(Text.get("Ui.Character.GetLineage"))
		local ticketActions = if s.tickets > 0
			then {
				{
					text = Text.get("Ui.Character.RollTicket"),
					onClick = function()
						Net.get("RequestLineageRoll"):FireServer(false)
					end,
				},
			}
			else {}
		table.insert(ticketActions, {
			text = Text.get(if open.ticketOdds then "Ui.Character.HideOdds" else "Ui.Character.ShowOdds"),
			onClick = function()
				open.ticketOdds = not open.ticketOdds or nil
				ctx.rerender()
			end,
		})
		kit.card({
			title = Text.format("Ui.Character.Tickets", { n = s.tickets }),
			lines = if s.tickets == 0
				then {
					Text.get("Ui.Character.TicketsHow"),
					Text.get("Ui.Character.TicketsChances"),
					Text.get("Ui.Character.TicketsNone"),
				}
				else { Text.get("Ui.Character.TicketsHow"), Text.get("Ui.Character.TicketsChances") },
			actions = ticketActions,
		})
		if open.ticketOdds then
			for _, odds in LineageOdds.rows(false) do
				kit.text(
					Text.format("Ui.Menu.OddsEach", {
						rarity = odds.rarity,
						percent = odds.percent,
						each = LineageOdds.format(odds.each),
						names = table.concat(odds.names, ", "),
					}),
					true
				)
			end
		end
		if s.paidRolls > 0 then
			kit.card({
				title = Text.format("Ui.Character.PaidRolls", { n = s.paidRolls }),
				lines = { Text.get("Ui.Character.PaidRollsHow") },
				actions = {
					{
						text = Text.get("Ui.Character.RollPaid"),
						onClick = function()
							Net.get("RequestLineageRoll"):FireServer(true)
						end,
					},
				},
			})
		end
		local costs = {}
		for _, rarity in { "Uncommon", "Rare", "Epic", "Legendary", "Mythical", "Divine" } do
			if s.shardCost[rarity] then
				table.insert(costs, `{rarity} {s.shardCost[rarity]}`)
			end
		end
		kit.card({
			title = Text.format("Ui.Character.Shards", { n = s.shards }),
			lines = {
				Text.get("Ui.Character.ShardsHow"),
				Text.format("Ui.Character.ShardsCosts", { list = table.concat(costs, " · ") }),
			},
			actions = {
				{
					text = Text.get(if open.shards then "Ui.Character.HideChoices" else "Ui.Character.ChooseLineage"),
					onClick = function()
						open.shards = not open.shards or nil
						ctx.rerender()
					end,
				},
			},
		})
		if open.shards then
			local any = false
			for _, l in Lineages.List do
				local cost = s.shardCost[l.rarity]
				if cost and l.rarity ~= "Common" and s.shards >= cost then
					any = true
					kit.row(
						Text.format(
							"Ui.Character.RedeemRow",
							{ title = IdentityPreview.title(l.id), list = IdentityPreview.describe(l.id), cost = cost }
						),
						Text.get("Ui.Character.Redeem"),
						function()
							Net.get("RequestRedeemLineage"):FireServer(l.id)
						end
					)
				end
			end
			if not any then
				kit.empty(Text.get("Ui.Character.ShardsShort"))
			end
		end
		kit.heading(Text.get("Ui.Character.Evolution"))
		IdentityView047.lineageRows(row, s, ctx.rerender)
	end

	sections.IdentityPaths = function()
		local s = identity()
		if not s then
			return
		end
		local kit = ctx.kit()
		kit.text(Text.format("Ui.Character.PathsHow", { cost = gold(s.pathCost) }), true)
		if not s.pathChosen then
			kit.card({
				title = Text.get("Ui.Character.FirstPathTitle"),
				lines = { Text.get("Ui.Character.FirstPathHow") },
				accent = Ui.Colors.Gold,
			})
		end
		kit.heading(Text.get("Ui.Character.YourPaths"))
		local owned = {}
		for pathId in s.paths do
			table.insert(owned, pathId)
		end
		table.sort(owned)
		if #owned == 0 then
			kit.empty(Text.get("Ui.Character.NoPaths"))
		end
		for _, pathId in owned do
			local level = s.paths[pathId]
			local isActive = pathId == s.path
			local lore = IdentityLore047.Paths[pathId]
			kit.card({
				title = Text.format("Ui.Character.PathTitle", { path = pathId, level = level }),
				subtitle = if isActive then Text.get("Ui.Character.ActivePath") else nil,
				lines = {
					if lore then (UiRules.playstyle(lore.use) or lore.use) else "",
					Text.format("Ui.IdentityPreview.Gives", { list = statLine(nil, pathId, level) }),
				},
				accent = if isActive then Ui.Colors.Good else nil,
				actions = if not isActive and s.hub
					then {
						{
							text = Text.format("Ui.Character.SwitchFor", { cost = gold(s.switchCost) }),
							onClick = function()
								Net.get("RequestIdentitySwitch"):FireServer({ path = pathId })
							end,
						},
					}
					else nil,
			})
		end
		if s.pathChosen and #s.unowned > 0 then
			kit.heading(Text.format("Ui.Character.LearnPath", { cost = gold(s.pathCost) }))
			for _, pathId in s.unowned do
				kit.row(
					Text.format("Ui.Character.UnownedPath", { path = pathId, list = statLine(nil, pathId, 1) }),
					Text.format("Ui.Character.Unlock", { cost = gold(s.pathCost) }),
					function()
						Net.get("RequestUnlockPath"):FireServer(pathId)
					end
				)
			end
		end
		kit.heading(Text.get("Ui.Character.Journeys"))
		IdentityView047.pathRows(row, s, ctx.rerender)
	end

	-- 0.48 founder reassessment: Social › Players with the people first (a
	-- card per player with every action), recent players, community
	-- activities, and privacy last as plain choices
	local function socialCards(kit: any)
		local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local others = {}
		for _, other in Players:GetPlayers() do
			if other ~= LocalPlayer then
				local theirs = other.Character and other.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local distance = if root and theirs then (root.Position - theirs.Position).Magnitude else math.huge
				table.insert(others, { player = other, distance = distance })
			end
		end
		table.sort(others, function(a, b)
			return a.distance < b.distance
		end)
		kit.heading(Text.format("Ui.Social048.Here", { count = #others }))
		if #others == 0 then
			kit.empty(Text.get("Ui.Social048.NobodyHere"))
		end
		for _, entry in others do
			local userId = entry.player.UserId
			local friend = false
			pcall(function()
				friend = LocalPlayer:IsFriendsWith(userId)
			end)
			local actions = {}
			for _, spec in
				{
					{ "Inspect", "RequestInspect" },
					{ "Invite", "RequestSquadInvite" },
					{ "Trade", "RequestTradeOpen" },
					{ "Duel", "RequestDuel" },
					{ "TeamDuel", "RequestTeamDuel" },
					{ "Gift", "" },
				}
			do
				table.insert(actions, {
					text = Text.get(`Ui.Social048.Action.{spec[1]}`),
					onClick = function()
						if spec[2] == "" then
							-- the trade window picks the item (client-only attribute, never sent)
							LocalPlayer:SetAttribute("GiftTarget", userId)
						else
							Net.get(spec[2]):FireServer(userId)
						end
					end,
				})
			end
			kit.card({
				title = entry.player.DisplayName,
				subtitle = Text.format(if friend then "Ui.Social048.FriendNear" else "Ui.Social048.Near", {
					distance = if entry.distance < math.huge then math.floor(entry.distance) else "?",
				}),
				actions = actions,
			})
		end
		local recent = snapshots.RecentPlayers
		if not recent then
			Net.get("RequestRecentPlayers"):FireServer()
		else
			kit.heading(Text.format("Ui.Social048.Recent", { count = #recent }))
			if #recent == 0 then
				kit.empty(Text.get("Ui.Social048.RecentNone"))
			end
			for _, entry in recent do
				kit.row(Text.format(if entry.here then "Ui.Social048.RecentRowHere" else "Ui.Social048.RecentRow", {
					name = entry.name,
					how = entry.how,
				}))
			end
		end
		kit.heading(Text.get("Ui.Social048.Together"))
		SocialView047.rows(row, snapshots, ctx.rerender)
		kit.heading(Text.get("Ui.Social048.Privacy"))
		kit.text(Text.get("Ui.Social048.PrivacyHow"), true)
		for _, key in PRIVACY do
			local value = LocalPlayer:GetAttribute(`Privacy{key}`) or "Everyone"
			kit.row(
				Text.format("Ui.Social048.PrivacyRow", {
					what = Text.get(`Ui.Social048.Privacy.{key}`),
					who = Text.get(`Ui.Social048.Who.{value}`),
				}),
				Text.get("Ui.Social048.Change"),
				function()
					Net.get("RequestSetPrivacy"):FireServer(key, NEXT[value] or "Everyone")
					task.delay(0.3, ctx.rerender)
				end
			)
		end
	end
	sections.Social = function()
		if FeatureFlags.isEnabled("Ui048") then
			socialCards(ctx.kit())
			return
		end
		row("Privacy: tap to change who may ...")
		for _, key in PRIVACY do
			local value = LocalPlayer:GetAttribute(`Privacy{key}`) or "Everyone"
			row(`  {key}: {value}`, "Change", function()
				Net.get("RequestSetPrivacy"):FireServer(key, NEXT[value] or "Everyone")
				task.delay(0.3, ctx.rerender)
			end)
		end
		-- one row per player: name + Inspect / Invite / Trade / Duel buttons
		local function actions(userId: number, label: string)
			local frame = Instance.new("Frame")
			frame.BackgroundTransparency = 1
			frame.Size = UDim2.new(1, -8, 0, 26)
			frame.Parent = ctx.list
			local text = Ui.label(frame, label, UDim2.new(1, -444, 1, 0), UDim2.fromOffset(0, 0), 13)
			text.TextXAlignment = Enum.TextXAlignment.Left
			text.TextTruncate = Enum.TextTruncate.AtEnd
			local buttons = {
				{ "Inspect", "RequestInspect" },
				{ "Invite", "RequestSquadInvite" },
				{ "Trade", "RequestTradeOpen" },
				{ "Duel", "RequestDuel" },
				{ "Team duel", "RequestTeamDuel" }, -- 0.46 M11.3 (squad leaders)
				{ "Gift", "" },
			}
			for i, spec in buttons do
				local button = Ui.button(frame, spec[1], UDim2.fromOffset(70, 24), function()
					if spec[2] == "" then
						-- the trade window picks the item (client-only attribute, never sent)
						LocalPlayer:SetAttribute("GiftTarget", userId)
					else
						Net.get(spec[2]):FireServer(userId)
					end
				end)
				button.Position = UDim2.new(1, -444 + (i - 1) * 74, 0, 1)
			end
		end
		-- nearby players and friends in this server (QOL.51)
		local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local others = {}
		for _, other in Players:GetPlayers() do
			if other ~= LocalPlayer then
				local theirs = other.Character and other.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local distance = if root and theirs then (root.Position - theirs.Position).Magnitude else math.huge
				table.insert(others, { player = other, distance = distance })
			end
		end
		table.sort(others, function(a, b)
			return a.distance < b.distance
		end)
		row(`Players here: {#others}`)
		for _, entry in others do
			local friend = false
			pcall(function()
				friend = LocalPlayer:IsFriendsWith(entry.player.UserId)
			end)
			local distance = if entry.distance < math.huge then ` · {math.floor(entry.distance)} studs` else ""
			actions(entry.player.UserId, `{entry.player.DisplayName}{if friend then " (friend)" else ""}{distance}`)
		end
		-- recent players (QOL.50)
		local recent = snapshots.RecentPlayers
		if not recent then
			Net.get("RequestRecentPlayers"):FireServer()
		else
			row(`Recent players: {#recent}`)
			for _, entry in recent do
				row(`  {entry.name} · {entry.how}{if entry.here then " · here now" else ""}`)
			end
		end
		-- 0.47 H02: unranked cups, exhibitions, community restorations
		SocialView047.rows(row, snapshots, ctx.rerender)
	end
end

return MenuSections046
