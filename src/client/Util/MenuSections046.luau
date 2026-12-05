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
local FeatureFlags = require(Shared.Util.FeatureFlags)
local UiRules = require(Shared.Util.UiRules)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Ui)
local IdentityView047 = require(script.Parent.IdentityView047)
local SocialView047 = require(script.Parent.SocialView047)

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
			row(`  {entry.sku} · {entry.result} · {entry.price}`)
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
		local function factions047()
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
		local pendingIndex = nil
		for index, entry in s.archive do
			local l = Lineages.ById[entry.lineage]
			local label = `  {l and l.displayName or entry.lineage} ({l and l.rarity or "?"})`
			if entry.pending then
				pendingIndex = index
				row(label .. " · PENDING: choose a slot it replaces, or discard it", "Discard", function()
					Net.get("RequestArchiveResolve"):FireServer(0)
				end)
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
		if pendingIndex then
			for index, entry in s.archive do
				if not entry.pending then
					row(`  Replace {entry.lineage} with the pending lineage`, "Replace", function()
						Net.get("RequestArchiveResolve"):FireServer(index)
					end)
				end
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

	sections.Social = function()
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
