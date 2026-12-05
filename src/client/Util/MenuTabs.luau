--!strict
-- Menu tabs added in 0.46 WP16 (MenuController draws them; display +
-- intent only, every list is a server snapshot):
--   Settings  : every saved setting by group (Config/Settings), key rebinding,
--               touch layout editor (FD42.42/43, IP.5, FDL R12.8/55, QOL.42-48)
--   Quests    : quests you can start now with their giver and where to find
--               them (QOL.36) + active quests with Pin / Unpin (FD42.21.b)
--   Grimoire  : the nine chapters (CC.8) with completion and milestone rewards
--               (M9.8), every entry's state (M9.7) and its page (FD42.44,
--               WS.49); GrimoireSnapshot (M13.2, QOL.39)
--   Atlas     : discovered sites with dates
--   Chronicle : personal records, lifetime totals, spell mastery ranks,
--               achievements and the last 50 expeditions (M9.21)
--   Professions: 0.47 F profession ranks + garden plantings (ProfessionSnapshot)
--   Grimoire also opens the 0.47 G03 collections page (Util/CollectionView)
--   Mastery   : 0.47 G02 spell mastery choices: rank, trial, the two choices
--               of each spell you use (what they change on the real spell or
--               why they are blocked) and Equip / Base (MasterySnapshot)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Settings = require(Shared.Config.Settings)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local SettingsRules = require(Shared.Util.SettingsRules)
local Cosmetics = require(Shared.Config.Cosmetics)
local Grimoire = require(Shared.Config.Grimoire)
local Lineages = require(Shared.Config.Lineages)
local GrimoireRules = require(Shared.Util.GrimoireRules)
local GrimoireLive = require(Shared.Util.GrimoireLive)
local GrimoireDetails = require(Shared.Util.GrimoireDetails)
local Quests = require(Shared.Config.Quests)
local Secrets = require(Shared.Config.Secrets)
local Progression03 = require(Shared.Config.Progression03)
local Mastery047 = require(Shared.Config.Mastery047)
local Spells = require(Shared.Config.Spells)
local MasteryRules = require(Shared.Util.MasteryRules)
local ProfessionOrders047 = require(Shared.Config.ProfessionOrders047)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local ItemsConfig = require(Shared.Config.Items) :: any
local Ui = require(script.Parent.Ui)
local MenuKit = require(script.Parent.MenuKit)
local DisplayNames = require(Shared.Util.DisplayNames)
local Achievements = require(Shared.Config.Achievements)
local CollectionView = require(script.Parent.CollectionView)
local InputKind = require(script.Parent.InputKind)
local AccessRules = require(Shared.Util.AccessRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local KnowledgeView = require(script.Parent.KnowledgeView)

local MenuTabs = {}

export type Ctx = {
	list: ScrollingFrame,
	row: (text: string, buttonText: string?, onClick: (() -> ())?) -> (),
	snapshots: { [string]: any },
	render: () -> (),
	settings: any,
	input: any,
	state: { [string]: any },
	close: () -> (),
	-- 0.48 (Ui048): the page kit, for card layouts; nil = the inherited rows
	kit: MenuKit.Kit?,
}

-- A row with several buttons (right-aligned).
local function buttons(ctx: Ctx, text: string, actions: { { string | () -> () } })
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, -8, 0, 26)
	frame.Parent = ctx.list
	local width = #actions * 54
	local label = Ui.label(frame, text, UDim2.new(1, -width - 4, 1, 0), UDim2.new(), 13)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	for i, action in actions do
		local button = Ui.button(frame, action[1] :: string, UDim2.fromOffset(50, 24), action[2] :: () -> ())
		button.Position = UDim2.new(1, -width + (i - 1) * 54, 0, 1)
	end
end

local function valueText(pref: Settings.Pref, value: any): string
	if pref.kind == "bool" then
		return if value then "on" else "off"
	elseif pref.kind == "number" then
		return tostring(value)
	end
	return tostring(value)
end

function MenuTabs.settings(ctx: Ctx)
	local s = ctx.settings
	local prefs = s:All()
	local group = ctx.state.settingsGroup or "Accessibility"
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, -8, 0, 54)
	frame.Parent = ctx.list
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(92, 24)
	grid.CellPadding = UDim2.fromOffset(4, 4)
	grid.Parent = frame
	for _, name in Settings.Groups do
		-- 0.48: a group with no live setting (e.g. Audio while Access048 is off) is not shown
		local live = false
		for _, pref in Settings.Prefs do
			if pref.group == name and SettingsRules.active(pref) then
				live = true
				break
			end
		end
		if not live then
			continue
		end
		Ui.button(frame, name, UDim2.fromOffset(92, 24), function()
			ctx.state.settingsGroup = name
			ctx.render()
		end, if name == group then Ui.Colors.Good else nil)
	end
	local names: { string } = {}
	for key, pref in Settings.Prefs do
		if pref.group == group and SettingsRules.active(pref) then
			table.insert(names, key)
		end
	end
	table.sort(names, function(a, b)
		return Settings.Prefs[a].label < Settings.Prefs[b].label
	end)
	for _, key in names do
		local pref = Settings.Prefs[key]
		local value = prefs[key]
		local text = `{pref.label}: {valueText(pref, value)}`
		if pref.kind == "bool" then
			ctx.row(text, "Toggle", function()
				s:Set(key, not value)
				ctx.render()
			end)
		elseif pref.kind == "number" then
			local step = pref.step or 1
			buttons(ctx, text, {
				{
					"-",
					function()
						s:Set(key, math.max(pref.min :: number, value - step))
						ctx.render()
					end,
				},
				{
					"+",
					function()
						s:Set(key, math.min(pref.max :: number, value + step))
						ctx.render()
					end,
				},
			})
		elseif pref.kind == "enum" then
			ctx.row(text, "Change", function()
				local options = pref.options :: { string }
				local at = table.find(options, value) or 1
				s:Set(key, options[at % #options + 1])
				ctx.render()
			end)
		elseif pref.kind == "key" then
			local waiting = ctx.state.rebinding == key
			buttons(ctx, if waiting then Text.format("Ui.MenuTabs.PressAKey", { label = pref.label }) else text, {
				{
					"Rebind",
					function()
						ctx.state.rebinding = key
						ctx.render()
						local connection
						connection = UserInputService.InputBegan:Connect(function(input)
							if input.UserInputType ~= Enum.UserInputType.Keyboard then
								return
							end
							connection:Disconnect()
							ctx.state.rebinding = nil
							local name = input.KeyCode.Name
							local ok = SettingsRules.validate(key, name, prefs)
							if ok then
								s:Set(key, name)
								ctx.state.settingsNote = nil
							else
								ctx.state.settingsNote =
									`{name} can't be used for {pref.label} (reserved or already bound).`
							end
							ctx.render()
						end)
					end,
				},
				{
					"Clear",
					function()
						s:Set(key, "None")
						ctx.render()
					end,
				},
			})
		end
	end
	if ctx.state.settingsNote then
		ctx.row(ctx.state.settingsNote)
	end
	local access = FeatureFlags.isEnabled("Access048")
	if group == "Touch" and access then
		-- 0.48 Access: the full layout editor (every control, buttons or drag)
		ctx.row(Text.get("Access.Menu.EditLayout"), Text.get("Access.Menu.Edit"), function()
			ctx.close()
			ctx.input:EditTouchLayout()
		end)
		ctx.state.resetConfirm = ctx.state.resetConfirm or AccessRules.newConfirm()
		local armed = AccessRules.armed(ctx.state.resetConfirm, "layout", os.clock())
		ctx.row(
			Text.get(if armed then "Access.Menu.ResetConfirm" else "Access.Menu.ResetLayout"),
			Text.get("Access.Menu.Reset"),
			function()
				if AccessRules.confirmTap(ctx.state.resetConfirm, "layout", os.clock()) then
					Net.get("RequestTouchLayout"):FireServer("Reset", nil, 0)
				end
				ctx.render()
			end
		)
	elseif group == "Touch" then
		ctx.row("Move and resize the Cast / Swap buttons", "Edit layout", function()
			ctx.close()
			ctx.input:EditTouchLayout()
		end)
	end
	if group == "Controls" and access then
		ctx.row(Text.get(`Access.Menu.Input{InputKind.current()}`))
		ctx.row(Text.get("Access.Menu.Gamepad"))
	elseif group == "Controls" then
		ctx.row(`Input: {if UserInputService.TouchEnabled then "touch" else "keyboard + mouse"}`)
		ctx.row("Gamepad: R2 cast · R1/L1 next/previous spell · D-pad slots 1-4 · Y menu · L3 map")
	end
	ctx.row("Reset this group to defaults", "Reset", function()
		for _, key in names do
			s:Set(key, Settings.Prefs[key].default)
		end
		ctx.render()
	end)
end

function MenuTabs.quests(ctx: Ctx)
	local s = ctx.settings
	local snapshot = ctx.snapshots.QuestSnapshot
	if not snapshot then
		ctx.row("Loading quests...")
		return
	end
	local pins = s:Pins()
	ctx.row(`Pinned: {#pins}/{Settings.MaxPins} (the tracker shows pinned quests)`)
	ctx.row("Active", nil, nil)
	for _, entry in snapshot.active or {} do
		local def = Quests.ById[entry.id]
		if def then
			local on = table.find(pins, def.id) ~= nil
			ctx.row(`  {def.displayName} ({entry.progress}/{entry.count})`, if on then "Unpin" else "Pin", function()
				s:SetPin(def.id, not on)
			end)
		end
	end
	for _, entry in snapshot.authored or {} do
		if entry.active then
			local on = table.find(pins, entry.id) ~= nil
			ctx.row(`  {entry.title} ({entry.progress}/{entry.required})`, if on then "Unpin" else "Pin", function()
				s:SetPin(entry.id, not on)
			end)
		end
	end
	ctx.row("Available to start")
	local count = 0
	for _, entry in snapshot.authored or {} do
		if not entry.active then
			count += 1
			ctx.row(`  {entry.title} · {entry.category or "quest"} · {entry.giver or "?"}, {entry.where or "?"}`)
		end
	end
	for _, questId in snapshot.available or {} do
		local def = Quests.ById[questId]
		if def then
			count += 1
			local giver = Quests.Givers[def.giver]
			ctx.row(`  {def.displayName} · {if giver then giver.displayName else def.giver}`)
		end
	end
	if count == 0 then
		ctx.row("  Nothing new right now. Finish a quest or reach a new level.")
	end
end

-- 0.46 M9.7 / M9.8 / CC.8 / FD42.44 / WS.49: the Grimoire. Chapters with
-- their catalogued share and milestone rewards; a chapter lists every entry
-- (Catalogued / Discovered / Unknown); an entry opens its page
-- (Shared/Util/GrimoireDetails). All from GrimoireSnapshot + config.
local MARK = { Catalogued = "[C]", Discovered = "[D]", Unknown = "[  ]" }

local function milestoneText(chapter: Grimoire.Chapter, milestone: Grimoire.Milestone, level: number): string
	local parts: { string } = {}
	if milestone.gold then
		table.insert(parts, `{GrimoireRules.goldFor(level)} gold`)
	end
	if milestone.emblem then
		table.insert(parts, "chapter emblem")
	end
	if milestone.cosmetic then
		table.insert(parts, Cosmetics[chapter.cosmetic].displayName)
	end
	if milestone.title then
		table.insert(parts, `title "{Cosmetics[chapter.title].displayName}"`)
	end
	if milestone.trophy then
		table.insert(parts, "trophy")
	end
	return table.concat(parts, " + ")
end

local function grimoireEntry(ctx: Ctx, s: any, key: string)
	local page = GrimoireDetails.page(key, s.entries, { dates = s.dates, mastery = s.mastery })
	ctx.row(`{page.title} · {page.state}`, "Back", function()
		ctx.state.grimoireEntry = nil
		ctx.render()
	end)
	if page.chapter ~= "" then
		ctx.row(`Chapter: {page.chapter}`)
	end
	for _, line in page.info do
		ctx.row(line)
	end
	if #page.hints > 0 then
		ctx.row("How to find it")
		for _, line in page.hints do
			ctx.row(`  {line}`)
		end
	end
	for _, line in page.history do
		ctx.row(line)
	end
end

local function grimoireChapter(ctx: Ctx, s: any, chapter: Grimoire.Chapter)
	local entries = s.entries or {}
	-- 0.48 ED-0.48-01: only live entries are listed and counted (the server's flag values)
	local isOn = GrimoireLive.fromTable(s.liveFlags)
	local progress = GrimoireRules.progress(entries, chapter, isOn)
	ctx.row(
		`{chapter.displayName}: {progress.catalogued}/{progress.total} catalogued ({progress.pct}%) · {progress.discovered} discovered`,
		"Back",
		function()
			ctx.state.grimoireChapter = nil
			ctx.render()
		end
	)
	ctx.row(`  {chapter.blurb} (edition {chapter.version})`)
	local paid = (s.paid and s.paid[chapter.id]) or {}
	for _, milestone in Grimoire.Milestones do
		local done = table.find(paid, milestone.pct) ~= nil
		ctx.row(
			`  {milestone.pct}%: {milestoneText(chapter, milestone, s.level or 1)} · {if done
				then "earned"
				else "locked"}`
		)
	end
	local missingOnly = ctx.state.grimoireMissing == true
	ctx.row(if missingOnly then "Showing entries not yet catalogued" else "Showing every entry", "Filter", function()
		ctx.state.grimoireMissing = not missingOnly
		ctx.render()
	end)
	local shown = 0
	for _, key in GrimoireRules.liveEntries(chapter, isOn) do
		local state = GrimoireRules.state(entries, key)
		if not (missingOnly and state == "Catalogued") then
			shown += 1
			if shown > 150 then
				ctx.row("  ... (filter to see the rest)")
				break
			end
			ctx.row(`  {MARK[state]} {GrimoireDetails.title(key, state)}`, "View", function()
				ctx.state.grimoireEntry = key
				ctx.render()
			end)
		end
	end
end

function MenuTabs.grimoire(ctx: Ctx)
	local s = ctx.snapshots.GrimoireSnapshot
	if not s then
		ctx.row("Loading...")
		return
	end
	if CollectionView.draw(ctx) then -- 0.47 G03 collections page
		return
	end
	if KnowledgeView.draw(ctx) then -- 0.48 WP03 knowledge / lessons pages (Discovery048)
		return
	end
	if ctx.state.grimoireEntry then
		grimoireEntry(ctx, s, ctx.state.grimoireEntry)
		return
	end
	local open = ctx.state.grimoireChapter and Grimoire.ById[ctx.state.grimoireChapter]
	if open then
		grimoireChapter(ctx, s, open)
		return
	end
	local kit = ctx.kit
	if kit then
		-- 0.48 founder reassessment: chapters as cards (what each holds, how it
		-- fills, the bar, the next reward), not a column of identical Open rows
		kit.heading(Text.get("Ui.Grimoire048.Heading"))
		kit.text(Text.get("Ui.Grimoire048.How"))
		local isOnCards = GrimoireLive.fromTable(s.liveFlags)
		for _, chapter in Grimoire.Chapters do
			local progress = GrimoireRules.progress(s.entries, chapter, isOnCards)
			if progress.total == 0 then
				continue -- ED-0.48-01: a chapter with no live entry is not shown
			end
			local paid = (s.paid and s.paid[chapter.id]) or {}
			local nextPct: number? = nil
			for _, milestone in Grimoire.Milestones do
				if progress.pct < milestone.pct then
					nextPct = milestone.pct
					break
				end
			end
			local how = GrimoireDetails.chapterHow(chapter.id)
			local lines = { if how ~= "" then how else chapter.blurb }
			table.insert(
				lines,
				if nextPct
					then Text.format("Ui.Grimoire048.NextReward", {
						pct = nextPct,
						count = math.ceil(progress.total * nextPct / 100),
						claimed = #paid,
						all = #Grimoire.Milestones,
					})
					else Text.get("Ui.Grimoire048.AllRewards")
			)
			kit.card({
				title = chapter.displayName,
				subtitle = Text.format(
					"Ui.Grimoire048.Counts",
					{ catalogued = progress.catalogued, discovered = progress.discovered, total = progress.total }
				),
				lines = lines,
				progress = {
					have = progress.catalogued,
					need = progress.total,
					label = Text.get("Ui.Grimoire048.Catalogued"),
				},
				actions = {
					{
						text = Text.get("Ui.Grimoire048.Open"),
						onClick = function()
							ctx.state.grimoireChapter = chapter.id
							ctx.state.grimoireMissing = nil
							ctx.render()
						end,
					},
				},
			})
		end
		kit.heading(Text.get("Ui.Grimoire048.More"))
		CollectionView.row(ctx)
		KnowledgeView.row(ctx)
		return
	end
	local lineage = Lineages.ById[s.lineage or ""]
	ctx.row(`Level {s.level or 1}{if lineage then ` · {lineage.displayName} lineage` else ""}`)
	ctx.row("[C] catalogued (extracted, defeated, completed) · [D] discovered · [  ] unknown")
	local isOn = GrimoireLive.fromTable(s.liveFlags)
	for _, chapter in Grimoire.Chapters do
		local progress = GrimoireRules.progress(s.entries, chapter, isOn)
		if progress.total == 0 then
			continue -- ED-0.48-01: a chapter with no live entry is not shown
		end
		local paid = (s.paid and s.paid[chapter.id]) or {}
		ctx.row(
			`{chapter.displayName}: {progress.catalogued}/{progress.total} ({progress.pct}%) · rewards {#paid}/{#Grimoire.Milestones}`,
			"Open",
			function()
				ctx.state.grimoireChapter = chapter.id
				ctx.state.grimoireMissing = nil
				ctx.render()
			end
		)
	end
	CollectionView.row(ctx) -- 0.47 G03: regional collections, achievements, journeys
	KnowledgeView.row(ctx) -- 0.48 WP03: searchable knowledge + lesson replay (Discovery048)
end

local function date(at: any): string
	return if typeof(at) == "number" and at > 0 then os.date("%Y-%m-%d", at) :: string else ""
end

function MenuTabs.atlas(ctx: Ctx)
	local s = ctx.snapshots.HistorySnapshot
	if not s then
		ctx.row("Loading...")
		return
	end
	local entries: { { name: string, at: number } } = {}
	for id, at in s.atlas or {} do
		if at then
			table.insert(entries, { name = (s.atlasTitles and s.atlasTitles[id]) or id, at = tonumber(at) or 0 })
		end
	end
	table.sort(entries, function(a, b)
		return a.at > b.at
	end)
	ctx.row(`Atlas: {#entries} sites recorded · {#Secrets.List} hidden secrets exist`)
	for _, entry in entries do
		ctx.row(`  {entry.name} · {date(entry.at)}`)
	end
	ctx.row("Open the map in an expedition (Map button / M) to see recorded sites.")
end

-- 0.47 G commissions (OB-F-51): a track's rank 3 service and rank 4
-- commission (Config/ProfessionOrders047): what they need, what they pay,
-- locked / done this cycle; Fulfil at a site service desk in an expedition
-- (the server checks the desk, the rank and the proof).
local function professionOrders(ctx: Ctx, track: any, done: { [string]: boolean })
	local orders = ProfessionOrders047.ByTrack[track.key]
	if not orders then
		return
	end
	local inMap = PlaceInfo.kind() == "Map"
	for _, kind in { "service", "commission" } do
		local order = orders[kind]
		if order then
			local status = if (track.rank or 1) < order.rank
				then Text.get("Ui.Professions.OrderLocked")
				elseif done[order.id] and kind == "service" then Text.get("Ui.Professions.OrderDoneToday")
				elseif done[order.id] then Text.get("Ui.Professions.OrderDoneWeek")
				else ""
			local text =
				Text.format(if kind == "service" then "Ui.Professions.Service" else "Ui.Professions.Commission", {
					rank = order.rank,
					title = Text.get(`ProfessionOrder.{order.id}`),
					need = Text.get(`ProfessionOrder.{order.id}.Need`),
					gold = order.gold,
					rep = order.reputation,
					xp = order.xp,
					status = status,
				})
			if status == "" and inMap then
				ctx.row(text, Text.get("Ui.Professions.OrderButton"), function()
					Net.get("RequestProfessionOrder"):FireServer(order.id)
				end)
			else
				ctx.row(text)
			end
		end
	end
end

-- 0.47 F professions: the seven profession tracks (ProfessionSnapshot,
-- ProfessionService). Ranks follow verified outcomes only; rewards are
-- information, service, commission or titles, never power.
function MenuTabs.professions(ctx: Ctx)
	local s = ctx.snapshots.ProfessionSnapshot
	if not s or type(s.tracks) ~= "table" then
		ctx.row(Text.get("Ui.Professions.Loading"))
		return
	end
	ctx.row(Text.get("Ui.Professions.Intro"))
	for _, track in s.tracks do
		ctx.row(Text.format("Ui.Professions.Track", {
			name = track.name,
			rank = track.rank,
			max = track.maxRank,
			xp = track.xp,
			next = if track.nextAt then tostring(track.nextAt) else "-",
		}))
		local reward = track.rewards[#track.rewards]
		if reward then
			ctx.row(Text.format("Ui.Professions.Reward", { reward = reward }))
		end
		if track.nextReward then
			ctx.row(Text.format("Ui.Professions.NextReward", { reward = track.nextReward }))
		end
		professionOrders(ctx, track, s.orders or {})
	end
	-- FA-0.47-15: the repeatable salvage commission (no rank gate)
	for _, entry in ProfessionOrders047.Salvage do
		local paid = (s.salvage or {})[entry.id] or 0
		local template = ItemsConfig[entry.item]
		local text = Text.format("Ui.Professions.Salvage", {
			title = Text.get(`ProfessionOrder.{entry.id}`),
			item = if template then template.displayName else entry.item,
			paid = paid,
			n = entry.perWeek,
		})
		if paid < entry.perWeek and PlaceInfo.kind() == "Map" then
			ctx.row(text, Text.get("Ui.Professions.OrderButton"), function()
				Net.get("RequestProfessionOrder"):FireServer(entry.id)
			end)
		else
			ctx.row(text)
		end
	end
	ctx.row(Text.get("Ui.Professions.OrderWhere"))
	for _, planting in s.garden or {} do
		ctx.row(Text.format("Ui.Professions.Planting", {
			slot = planting.slot,
			name = planting.name,
			time = if (planting.left or 0) > 0 then Ui.formatDuration(planting.left) else Text.get("Ui.Garden.Ripe"),
		}))
	end
	ctx.row(Text.get("Ui.Professions.Refresh"), Text.get("Ui.Professions.RefreshButton"), function()
		Net.get("RequestProfessionSnapshot"):FireServer()
	end)
end

-- "range +20%, speed -15%" for a choice's applied modifiers (bible keys).
local function modifierText(applied: { MasteryRules.Applied }): string
	local parts: { string } = {}
	for _, entry in applied do
		local key = entry.key
		if key == "behavioral_variant" then
			table.insert(parts, Text.get("Ui.Mastery.Variant"))
		elseif string.sub(key, -6) == "_studs" then
			table.insert(parts, `{string.gsub(string.gsub(key, "_[%a]+$", ""), "_", " ")} {entry.value}`)
		elseif string.sub(key, -5) == "_flag" then
			table.insert(parts, (string.gsub(string.gsub(key, "_[%a]+$", ""), "_", " ")))
		elseif key ~= "max_mana_saved_unchanged" then
			local unit = if string.sub(key, -4) == "_pct"
				then "%"
				elseif string.sub(key, -3) == "_pp" then " pp"
				elseif string.find(key, "seconds", 1, true) then " s"
				else ""
			local name = string.gsub(string.gsub(key, "_[%a]+$", ""), "_", " ")
			local sign = if entry.value > 0 then "+" else ""
			table.insert(parts, `{name} {sign}{entry.value}{unit}`)
		end
	end
	return table.concat(parts, ", ")
end

local function masteryRank(xp: number): number
	local rank = 1
	for i, need in Progression03.MasteryRanks do
		if xp >= need then
			rank = i
		end
	end
	return rank
end

function MenuTabs.mastery(ctx: Ctx)
	local s = ctx.snapshots.MasterySnapshot
	if not s then
		ctx.row(Text.get("Ui.Mastery.Loading"))
		return
	end
	if not s.enabled then
		ctx.row(Text.get("Ui.Mastery.Off"))
		return
	end
	ctx.row(Text.get(if s.safe then "Ui.Mastery.IntroSafe" else "Ui.Mastery.IntroRun"))
	local list: { { id: string, xp: number } } = {}
	for _, record in Mastery047.Records do
		local xp = tonumber((s.xp or {})[record.spell]) or 0
		-- Watch records (OB-G-16) show once Watch duty earned them XP
		if xp > 0 or (s.equipped or {})[record.spell] then
			table.insert(list, { id = record.spell, xp = xp })
		end
	end
	table.sort(list, function(a, b)
		return a.xp > b.xp or (a.xp == b.xp and a.id < b.id)
	end)
	if #list == 0 then
		ctx.row(Text.get("Ui.Mastery.None"))
	end
	for _, entry in list do
		local record = Mastery047.BySpell[entry.id]
		local spell = Spells[entry.id]
		local rank = masteryRank(entry.xp)
		local equipped = (s.equipped or {})[entry.id]
		local trial = (s.trials or {})[entry.id] == true
		ctx.row(Text.format("Ui.Mastery.Spell", {
			spell = if spell then spell.displayName else entry.id,
			rank = Progression03.MasteryNames[rank],
			xp = entry.xp,
			need = Progression03.MasteryNames[record.minRank],
		}))
		ctx.row(
			if trial
				then Text.get("Ui.Mastery.TrialDone")
				else Text.format("Ui.Mastery.Trial", { trial = record.trial, count = record.count })
		)
		if equipped then
			ctx.row(Text.get("Ui.Mastery.BackToBase"), Text.get("Ui.Mastery.BaseButton"), function()
				Net.get("RequestMasteryChoice"):FireServer(entry.id, "")
			end)
		end
		for _, choice in record.choices do
			local applied, why = MasteryRules.resolve(choice.id)
			local detail = if applied
				then modifierText(applied)
				else Text.format("Ui.Mastery.Blocked", { why = why or "" })
			local line =
				Text.format("Ui.Mastery.Choice", { letter = choice.letter, name = choice.name, detail = detail })
			if equipped == choice.id then
				ctx.row(Text.format("Ui.Mastery.Equipped", { line = line }))
			elseif applied and s.safe and trial and rank >= record.minRank then
				ctx.row(line, Text.get("Ui.Mastery.EquipButton"), function()
					Net.get("RequestMasteryChoice"):FireServer(entry.id, choice.id)
				end)
			else
				ctx.row(line)
			end
		end
	end
	ctx.row(Text.get("Ui.Mastery.Refresh"), Text.get("Ui.Mastery.RefreshButton"), function()
		Net.get("RequestMasterySnapshot"):FireServer()
	end)
end

function MenuTabs.chronicle(ctx: Ctx)
	local s = ctx.snapshots.HistorySnapshot
	if not s then
		ctx.row(Text.get("Ui.Chronicle.Loading"))
		return
	end
	local kit = ctx.kit
	local function masteryRankNext(xp: number): (number, number?)
		local rank = 1
		for i, need in Progression03.MasteryRanks do
			if xp >= need then
				rank = i
			end
		end
		return rank, Progression03.MasteryRanks[rank + 1]
	end
	local masteries: { { id: string, xp: number } } = {}
	for spellId, xp in s.mastery or {} do
		table.insert(masteries, { id = spellId, xp = tonumber(xp) or 0 })
	end
	table.sort(masteries, function(a, b)
		return a.xp > b.xp
	end)
	local function achievementName(id: string): string
		local def = Achievements.ById[id]
		return if def then def.displayName else DisplayNames.words(id)
	end
	local known = { Extracted = true, Died = true, Returned = true, Arrested = true }
	local function outcome(value: any): string
		return Text.get(if known[value] then `Ui.Chronicle.Outcome.{value}` else "Ui.Chronicle.Outcome.Other")
	end
	local records = if typeof(s.records) == "table" then s.records else nil
	if kit then
		-- 0.48 founder reassessment: records, mastery, achievements and the run
		-- log as cards with bars, not one long list of lines
		if records then
			local totals = records.Totals or {}
			kit.card({
				title = Text.get("Ui.Chronicle.Records"),
				lines = {
					Text.format("Ui.Chronicle.Lifetime", {
						runs = totals.Runs or 0,
						extracted = totals.Extracted or 0,
						died = totals.Died or 0,
						arrested = totals.Arrested or 0,
					}),
					Text.format("Ui.Chronicle.GoldTotal", { gold = totals.Gold or 0 }),
					Text.format("Ui.Chronicle.Best", { gold = records.BestValue or 0, items = records.MostItems or 0 }),
				},
			})
		end
		kit.heading(Text.get("Ui.Chronicle.Mastery"))
		if #masteries == 0 then
			kit.empty(Text.get("Ui.Chronicle.MasteryEmpty"))
		end
		for _, entry in masteries do
			local rank, nextNeed = masteryRankNext(entry.xp)
			kit.card({
				title = DisplayNames.spell(entry.id),
				subtitle = Progression03.MasteryNames[rank],
				progress = if nextNeed
					then { have = entry.xp, need = nextNeed, label = Text.get("Ui.Chronicle.ToNextRank") }
					else nil,
				lines = if nextNeed then nil else { Text.get("Ui.Chronicle.MaxRank") },
			})
		end
		kit.heading(Text.get("Ui.Chronicle.Achievements"))
		local any = false
		for id, at in s.achievements or {} do
			any = true
			kit.row(Text.format("Ui.Chronicle.AchievementRow", { name = achievementName(id), date = date(at) }))
		end
		for _, feat in s.collectionAchievements or {} do
			any = true
			kit.row(
				if type(feat.at) == "number"
					then Text.format(
						"Ui.Menu.CollectionAchievementAt",
						{ name = feat.displayName, date = date(feat.at) }
					)
					else Text.format("Ui.Menu.CollectionAchievement", { name = feat.displayName })
			)
		end
		if not any then
			kit.empty(Text.get("Ui.Chronicle.AchievementsEmpty"))
		end
		kit.heading(Text.format("Ui.Chronicle.Runs", { count = #(s.history or {}) }))
		if #(s.history or {}) == 0 then
			kit.empty(Text.get("Ui.Chronicle.RunsEmpty"))
		end
		for _, entry in s.history or {} do -- newest first
			kit.row(Text.format("Ui.Chronicle.RunRow", {
				outcome = outcome(entry.Outcome),
				place = DisplayNames.region(entry.MapId),
				items = entry.Items or 0,
				gold = entry.Value or entry.Gold or 0,
				date = date(entry.At),
			}))
		end
		return
	end
	if records then
		local totals = records.Totals or {}
		ctx.row(Text.format("Ui.Chronicle.Best", { gold = records.BestValue or 0, items = records.MostItems or 0 }))
		ctx.row(Text.format("Ui.Chronicle.Lifetime", {
			runs = totals.Runs or 0,
			extracted = totals.Extracted or 0,
			died = totals.Died or 0,
			arrested = totals.Arrested or 0,
		}) .. " · " .. Text.format("Ui.Chronicle.GoldTotal", { gold = totals.Gold or 0 }))
	end
	ctx.row(Text.get("Ui.Chronicle.Mastery"))
	for _, entry in masteries do
		local rank, nextNeed = masteryRankNext(entry.xp)
		ctx.row(Text.format(if nextNeed then "Ui.Chronicle.MasteryRowNext" else "Ui.Chronicle.MasteryRow", {
			name = DisplayNames.spell(entry.id),
			rank = Progression03.MasteryNames[rank],
			xp = entry.xp,
			next = nextNeed or 0,
		}))
	end
	ctx.row(Text.get("Ui.Chronicle.Achievements"))
	for id, at in s.achievements or {} do
		ctx.row(Text.format("Ui.Chronicle.AchievementRow", { name = achievementName(id), date = date(at) }))
	end
	-- 0.47 G seams (OB-G-27): earned collection completion achievements
	for _, feat in s.collectionAchievements or {} do
		ctx.row(
			if type(feat.at) == "number"
				then Text.format("Ui.Menu.CollectionAchievementAt", { name = feat.displayName, date = date(feat.at) })
				else Text.format("Ui.Menu.CollectionAchievement", { name = feat.displayName })
		)
	end
	ctx.row(Text.format("Ui.Chronicle.Runs", { count = #(s.history or {}) }))
	for _, entry in s.history or {} do -- newest first
		ctx.row(Text.format("Ui.Chronicle.RunRow", {
			outcome = outcome(entry.Outcome),
			place = DisplayNames.region(entry.MapId),
			items = entry.Items or 0,
			gold = entry.Value or entry.Gold or 0,
			date = date(entry.At),
		}))
	end
end

return MenuTabs
