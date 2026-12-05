--!strict
-- The main menu (0.3 completion, WP8): one functional placeholder window for
-- the 0.3 systems (final look is 0.5). Display + intent only: every action
-- is a Request* remote the server validates; every list is a server
-- snapshot. A section appears only after its snapshot arrives, which the
-- server only sends while that feature's flag is on, so with 0.3 flags off
-- the menu shows just Settings.
--   Contracts  : ContractSnapshot -> accept / reroll
--   Storage    : StorageSnapshot (+ InventorySnapshot) -> pouch / eternal /
--                presets
--   Enhance    : InventorySnapshot stash wands / armor / trinkets
--   Ascension  : RequestAscension Preview -> AscensionPreview -> Confirm
--   Journal    : 0.46 adds a "since you were away" summary of recent
--                expeditions + the next goal (FD42.60), and the quest
--                journal: finished quests, prerequisites, main-story scene
--                replay (QuestJournal / QuestScene; read-only, no rewards)
--   Directory  : DirectorySnapshot + PropertyDirectory (0.46 FD42.40.b showcased
--                estates) (Tavern / Neighborhood) -> search the
--                NPC directory (Shared/Util/DirectoryView), 0.46
--   Settings   : 0.46 WP16 saved settings (Util/MenuTabs.settings;
--                SettingsController / SettingsService)
--   Quests, Grimoire, Atlas, Chronicle : 0.46 WP16 tabs (Util/MenuTabs);
--                the Grimoire tab reads GrimoireSnapshot (Util/GrimoireState)
-- Toggle() opens / closes the menu (Menu button, Key_Menu, gamepad Y).
-- The 0.4 offline selectors (Codex qol_views: filter / sort of authorized
-- snapshots) plug into these lists at integration.
-- 0.48 WP08 (Ui048; PX06-21..29, PX02-71/73/74; docs/audits/0.48/UI.md):
--   * one root, eight groups (Config/MenuGroups048: Character, Magic,
--     Possessions, Adventure, Progression, Home, Social, Settings), each with
--     its tabs and the actions that open another surface (stat sheet,
--     Adventure Guide, Recovery status); a tab still shows only once its
--     snapshot arrived, so nothing new is unlocked and nothing is lost
--   * Back (top left: the previous tab, or close) and Close (top right) in
--     the same place as every window; the last tab per group and each tab's
--     scroll offset come back when you return or reopen (Shared/Util/UiRules)
--   * the menu is a modal surface (Util/Modal): opening a window or sheet
--     closes it, and death / teleport / run end close it; a state change
--     closes it on a tab that moves items or gold
--   * rows wrap instead of cutting text; touch rows are 34 px tall
--   * the spellbook (learned spells, study, replacement tomes) is its own
--     Magic tab instead of the Journal's middle
-- Flag off: the old single tab strip, unchanged.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local LineageOdds = require(Shared.Util.LineageOdds)
local Expedition = require(Shared.Config.Expedition)
local KitTemplates = require(Shared.Config.KitTemplates)
local ItemRules = require(Shared.Util.ItemRules)
local Contracts = require(Shared.Config.Contracts)
local Housing = require(Shared.Config.Housing)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local EstateRules = require(Shared.Util.EstateRules)
local DirectoryView = require(Shared.Util.DirectoryView)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local Stations = require(script.Parent.Parent.Parent.Util.Stations)
local MenuSections046 = require(script.Parent.Parent.Parent.Util.MenuSections046)
local MenuTabs = require(script.Parent.Parent.Parent.Util.MenuTabs)
local GrimoireState = require(script.Parent.Parent.Parent.Util.GrimoireState)
local Modal = require(script.Parent.Parent.Parent.Util.Modal)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local UiRules = require(Shared.Util.UiRules)
local MenuGroups048 = require(Shared.Config.MenuGroups048)
local UserInputService = game:GetService("UserInputService")
local LeaderboardConfig = require(game:GetService("ReplicatedStorage").Shared.Config.Leaderboards)

local LocalPlayer = Players.LocalPlayer

local MenuController = {}
MenuController.OptionalDependencies = { "GuideController", "RecoveryController" }

local snapshots: { [string]: any } = {}
local kitChoice: { [number]: number } = {} -- 0.47 B05: kit template picked per preset slot
local SettingsController: any
local InputController: any
local GuideController: any
local RecoveryController: any
local toggleMenu: (() -> ())? = nil

function MenuController:Init(registry)
	SettingsController = registry.SettingsController
	InputController = registry.InputController
	GuideController = registry.GuideController
	RecoveryController = registry.RecoveryController
end

function MenuController:Toggle()
	if toggleMenu then
		toggleMenu()
	end
end

local function itemName(item: any): string
	local template = Items[item.id]
	local name = if template then template.displayName else item.id
	return if item.e then `{name} +{item.e}` else name
end

function MenuController:Start()
	local gui = Ui.screen("Menu", 9)
	local toggle = Ui.button(gui, Text.get("Ui.Menu.Menu"), UDim2.fromOffset(70, 30), function() end)
	toggle.Position = UDim2.new(0, 10, 1, -40)
	local panel = Ui.panel(gui, UDim2.new(1, -20, 1, -20), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	local panelLimit = Instance.new("UISizeConstraint")
	panelLimit.MaxSize = Vector2.new(420, 460)
	panelLimit.Parent = panel
	panel.Visible = false
	local tabs = Instance.new("ScrollingFrame")
	tabs.BorderSizePixel = 0
	tabs.CanvasSize = UDim2.fromOffset(0, 0)
	tabs.AutomaticCanvasSize = Enum.AutomaticSize.X
	tabs.ScrollingDirection = Enum.ScrollingDirection.X
	tabs.ScrollBarThickness = 4
	tabs.BackgroundTransparency = 1
	tabs.Size = UDim2.new(1, -20, 0, 34)
	tabs.Position = UDim2.fromOffset(10, 8)
	tabs.Parent = panel
	Ui.clipSelection(tabs)
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 4)
	tabLayout.Parent = tabs
	local list = Ui.list(panel, UDim2.new(1, -20, 1, -52), UDim2.fromOffset(10, 44))
	-- 0.48 WP08: groups on top, the group's tabs under them, Back / Close
	local ui048 = FeatureFlags.isEnabled("Ui048")
	local touch = UserInputService.TouchEnabled
	local nav = UiRules.newNav()
	local subTabs: ScrollingFrame? = nil
	local hidePanel: () -> ()
	local goBack: () -> ()
	if ui048 then
		panelLimit.MaxSize = Vector2.new(460, 520)
		tabs.Position = UDim2.fromOffset(48, 8)
		tabs.Size = UDim2.new(1, -96, 0, 34)
		local back = Ui.button(panel, "<", UDim2.fromOffset(32, 32), function()
			goBack()
		end)
		back.Name = "Back"
		back.Position = UDim2.fromOffset(8, 8)
		local close = Ui.button(panel, "X", UDim2.fromOffset(32, 32), function()
			hidePanel()
		end)
		close.Name = "Close"
		close.AnchorPoint = Vector2.new(1, 0)
		close.Position = UDim2.new(1, -8, 0, 8)
		local sub = Instance.new("ScrollingFrame")
		sub.Name = "GroupTabs"
		sub.BorderSizePixel = 0
		sub.CanvasSize = UDim2.fromOffset(0, 0)
		sub.AutomaticCanvasSize = Enum.AutomaticSize.X
		sub.ScrollingDirection = Enum.ScrollingDirection.X
		sub.ScrollBarThickness = 4
		sub.BackgroundTransparency = 1
		sub.Size = UDim2.new(1, -20, 0, 34)
		sub.Position = UDim2.fromOffset(10, 46)
		sub.Parent = panel
		Ui.clipSelection(sub)
		local subLayout = Instance.new("UIListLayout")
		subLayout.FillDirection = Enum.FillDirection.Horizontal
		subLayout.Padding = UDim.new(0, 4)
		subLayout.Parent = sub
		subTabs = sub
		list.Position = UDim2.fromOffset(10, 86)
		list.Size = UDim2.new(1, -20, 1, -94)
	end
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	local current = "Settings"
	local selectedChest = 1
	local marketTemplate: string? = nil
	local marketSearch = ""
	local marketPrice = ""
	local directorySearch = ""
	local render: () -> ()
	local leaderboardPeriod = "Lifetime"

	local function row(text: string, buttonText: string?, onClick: (() -> ())?)
		local frame = Instance.new("Frame")
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.new(1, -8, 0, 26)
		frame.Parent = list
		local label = Ui.label(
			frame,
			text,
			UDim2.new(1, if buttonText and onClick then -110 else -4, 1, 0),
			UDim2.fromOffset(0, 0),
			13
		)
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextTruncate = Enum.TextTruncate.AtEnd
		local height = if ui048 and touch then 34 else 26
		if ui048 then
			-- 0.48 WP08 (PX02-73): wrap instead of cutting; touch-sized rows
			frame.Size = UDim2.new(1, -8, 0, height)
			frame.AutomaticSize = Enum.AutomaticSize.Y
			label.Size = UDim2.new(1, if buttonText and onClick then -110 else -4, 0, height)
			label.AutomaticSize = Enum.AutomaticSize.Y
			label.TextTruncate = Enum.TextTruncate.None
			label.TextYAlignment = Enum.TextYAlignment.Center
		end
		if buttonText and onClick then
			local button = Ui.button(frame, buttonText, UDim2.fromOffset(100, height - 2), onClick)
			button.Position = UDim2.new(1, -100, 0, 1)
		end
	end

	local sections: { [string]: () -> () } = {}
	-- Contract difficulty = the approved tier names (DESIGN: Apprentice,
	-- Adept, Master, Archmage; 0.3 M9.12), shown on every offer (0.46).
	local DIFFICULTY = { "Apprentice", "Adept", "Master", "Archmage" }
	local function difficulty(tier: any): string
		return DIFFICULTY[if typeof(tier) == "number" then math.clamp(tier, 1, 4) else 1]
	end
	sections.Contracts = function()
		local s = snapshots.ContractSnapshot
		local categories: { string } = { "Daily", "Weekly" }
		if s.fieldBoards then
			table.insert(categories, "Grand")
			table.insert(categories, "Career")
		end
		for _, category in categories do
			if category == "Daily" or category == "Weekly" then
				row(Text.format("Ui.Menu.Board", { category = category }), Text.get("Ui.Menu.Reroll"), function()
					Net.get("RequestContractReroll"):FireServer(category)
				end)
			else
				row(Text.format("Ui.Menu.Contracts", { category = category }))
			end
			for _, offer in (s.fieldBoards and s.fieldBoards[category]) or {} do
				local template = Contracts.ById[offer.id]
				local label = if template and template.mapId
					then Text.format("Ui.Menu.Extractions", { title = offer.title, count = template.count })
					else offer.title
				label ..= ` · {difficulty(offer.tier or (template and template.tier))}`
				row(label, Text.get("Ui.Menu.Accept"), function()
					Net.get("RequestContractAccept"):FireServer(offer.key)
				end)
			end
			for _, id in (s.boards and s.boards[category]) or {} do
				local t = Contracts.ById[id]
				row(
					Text.format(
						"Ui.Menu.Gold",
						{ id = id, difficulty = difficulty(t and t.tier), value = t and t.reward.gold or 0 }
					),
					Text.get("Ui.Menu.Accept"),
					function()
						Net.get("RequestContractAccept"):FireServer(id)
					end
				)
			end
		end
		row(Text.format("Ui.Menu.Active", { activeCount = #s.active, max = s.max }))
		for _, active in s.active do
			local t = Contracts.ById[active.Template]
			if active.Authored then
				row(Text.format("Ui.Menu.TrackInQuests", { Title = active.Title }))
			else
				row(`  {active.Title or active.Template}: {active.Progress}/{t and t.count or "?"}`)
			end
		end
		-- 0.47 G04 (Endgame047): veteran contracts, earned shards and the
		-- optional expedition ladders (server snapshot, display only)
		local endgame = snapshots.EndgameSnapshot
		if endgame then
			row(Text.format("Ui.Menu.EndgameVeteran", {
				state = Text.get(
					if endgame.veteran.eligible then "Ui.Menu.EndgameVeteranOn" else "Ui.Menu.EndgameVeteranOff"
				),
				level = endgame.veteran.minLevel,
				rank = endgame.veteran.minAscension,
			}))
			row(Text.format("Ui.Menu.EndgameShards", {
				balance = endgame.shards.balance,
				per = endgame.shards.perContract,
				used = endgame.shards.weekUsed,
				cap = endgame.shards.weekCap,
			}))
			row(Text.get("Ui.Menu.EndgameLadders"), Text.get("Ui.Menu.EndgameStatus"), function()
				Net.get("RequestEndgame"):FireServer("Status")
			end)
			for _, ladder in endgame.ladders do
				local state = if ladder.state == "done"
					then Text.get("Ui.Menu.EndgameDone")
					elseif ladder.state == "open" then Text.get("Ui.Menu.EndgameOpen")
					else Text.format(
						"Ui.Menu.EndgameLocked",
						{ why = Text.get(ladder.why or "Endgame.WhySystemsOff") }
					)
				row(Text.format("Ui.Menu.EndgameLadder", { name = ladder.name, region = ladder.region, state = state }))
				row(Text.format("Ui.Menu.EndgameLadderDetail", {
					rank = ladder.ascensionMin,
					route = ladder.route,
					stages = ladder.stagesNeeded,
					modifier = ladder.modifier or "",
					window = if ladder.modifierActive
						then Text.get("Ui.Menu.EndgameModifierNow")
						else Text.format("Ui.Menu.EndgameModifierNext", {
							time = Ui.formatDuration(math.max(0, (ladder.modifierNextAt or endgame.now) - endgame.now)),
						}),
				}))
			end
		end
	end
	sections.Storage = function()
		local s = snapshots.StorageSnapshot
		row(Text.format("Ui.Menu.SoulboundPouch", { pouchCount = #s.pouch, pouchSlots = s.pouchSlots }))
		for _, item in s.pouch do
			row(`  {itemName(item)}`, Text.get("Ui.Menu.TakeOut"), function()
				Net.get("RequestPouch"):FireServer(item.uid, false)
			end)
		end
		row(Text.format("Ui.Menu.EternalVault", { eternalCount = #s.eternal, eternalSlots = s.eternalSlots }))
		for _, item in s.eternal do
			row(`  {itemName(item)}`, Text.get("Ui.Menu.ToStash"), function()
				Net.get("RequestEternal"):FireServer(item.uid, false)
			end)
		end
		local inventory = snapshots.InventorySnapshot
		for _, item in inventory and inventory.stash or {} do
			if not item.bound then
				row(Text.format("Ui.Menu.Stash", { itemName = itemName(item) }), Text.get("Ui.Menu.ToVault"), function()
					Net.get("RequestEternal"):FireServer(item.uid, true)
				end)
			end
		end
		local lastAt, lastIndex = -1, nil
		for key, preset in s.presets or {} do
			if (tonumber(preset.LastUsed) or -1) > lastAt then
				lastAt, lastIndex = tonumber(preset.LastUsed) or -1, tonumber(key)
			end
		end
		if lastIndex then
			row(Text.get("Ui.Menu.LastUsedPreset"), Text.get("Ui.Menu.ReEquip"), function()
				Net.get("RequestPreset"):FireServer(1, "ApplyLast")
			end)
		end
		for index = 1, s.presetSlots or 3 do
			local preset = (s.presets or {})[tostring(index)]
			local label = Text.format("Ui.Menu.Preset", {
				index = index,
				value = if preset and preset.Name then `: {preset.Name}` else "",
				value2 = if index == lastIndex then " (last used)" else "",
			})
			row(label, Text.get("Ui.Menu.Save"), function()
				Net.get("RequestPreset"):FireServer(index, "Save")
			end)
			if preset then
				-- QOL.17: cycle through the fixed name list
				local names = Expedition.PresetNames
				local at = table.find(names, preset.Name or "") or 0
				row("", Text.get("Ui.Menu.Name"), function()
					Net.get("RequestPreset"):FireServer(index, "Name", names[at % #names + 1])
				end)
			end
			row("", Text.get("Ui.Menu.Apply"), function()
				Net.get("RequestPreset"):FireServer(index, "Apply")
			end)
			-- 0.47 B05: exploration kit templates fill this slot's wish list
			local kits = KitTemplates.List
			local kit = kits[kitChoice[index] or 1]
			row(Text.format("Ui.Menu.KitTemplate", { name = kit.name }), Text.get("Ui.Menu.KitNext"), function()
				kitChoice[index] = (kitChoice[index] or 1) % #kits + 1
				render()
			end)
			row("", Text.get("Ui.Menu.KitUse"), function()
				Net.get("RequestPreset"):FireServer(index, "Template", kit.id)
			end)
			MenuSections046.presetQuote(row, snapshots, index)
		end
	end
	sections.Enhance = function()
		local inventory = snapshots.InventorySnapshot
		row(Text.get("Ui.Menu.EnhanceAtTheTavern"))
		for _, item in inventory and inventory.stash or {} do
			local template = Items[item.id]
			local kind = template and template.kind
			if (kind == "Wand" or kind == "Armor" or kind == "Trinket") and not item.bound then
				local nextLevel = (item.e or 0) + 1
				row(
					itemName(item),
					if nextLevel <= 5
						then Text.format("Ui.Menu.To", { nextLevel = nextLevel })
						else Text.get("Ui.Menu.Max"),
					function()
						Net.get("RequestEnhance"):FireServer(item.uid)
					end
				)
			end
		end
	end
	sections.Ascension = function()
		local s = snapshots.AscensionPreview
		row(Text.get("Ui.Menu.AscensionPreviewFirstConfirming"), Text.get("Ui.Menu.Preview"), function()
			Net.get("RequestAscension"):FireServer("Preview")
		end)
		if s and s.preview.gains then
			-- 0.48 WP06 (Loot048, PX04-49 / 50): readable resets, what stays, the
			-- marks and displays affected and what the next rank changes
			local keys: { string } = {}
			for key in s.preview.lose do
				table.insert(keys, key)
			end
			table.sort(keys)
			row(Text.get("Loot.Ascension.Resets"))
			for _, key in keys do
				row(Text.format("Loot.Ascension.Reset", { what = key, value = tostring(s.preview.lose[key]) }))
			end
			if (s.preview.favoritesReset or 0) > 0 then
				row(Text.format("Loot.Ascension.Favorites", { count = s.preview.favoritesReset }))
			end
			if (s.preview.displaysReset or 0) > 0 then
				row(Text.format("Loot.Ascension.Displays", { count = s.preview.displaysReset }))
			end
			row(Text.format("Loot.Ascension.Kept", { kept = table.concat(s.preview.keep, ", ") }))
			row(Text.format("Loot.Ascension.Gains", {
				rank = s.preview.nextRank,
				hp = math.floor((s.preview.gains.maxHealthPct or 0) * 100 + 0.5),
				mp = math.floor((s.preview.gains.maxManaPct or 0) * 100 + 0.5),
				xp = math.floor((s.preview.gains.xpBonus or 0) * 100 + 0.5),
			}))
		elseif s then
			for key, value in s.preview.lose do
				row(Text.format("Ui.Menu.Lose", { key = key, value = value }))
			end
			row(Text.format("Ui.Menu.Keep", { concat = table.concat(s.preview.keep, ", ") }))
		end
		if s then
			if s.preview.blocked then
				row(Text.format("Ui.Menu.Blocked", { blocked = s.preview.blocked }))
			else
				row(
					Text.format("Ui.Menu.NextRank", { nextRank = s.preview.nextRank }),
					Text.get("Ui.Menu.Confirm"),
					function()
						Net.get("RequestAscension"):FireServer("Confirm", s.token)
					end
				)
			end
		end
	end
	sections.Journal = function()
		local s = snapshots.HistorySnapshot
		row(Text.get("Ui.Menu.DailyReward"), Text.get("Ui.Menu.Claim"), function()
			Net.get("RequestLoginReward"):FireServer()
		end)
		row(Text.get("Ui.Menu.RefreshJournal"), Text.get("Ui.Menu.Refresh"), function()
			Net.get("RequestHistory"):FireServer()
		end)
		-- 0.46 M9.20: categories x Lifetime / Weekly / Seasonal
		row(
			Text.format("Ui.Menu.Leaderboards", { leaderboardPeriod = leaderboardPeriod }),
			Text.get("Ui.Menu.Period"),
			function()
				local index = table.find(LeaderboardConfig.Periods, leaderboardPeriod) or 1
				leaderboardPeriod = LeaderboardConfig.Periods[index % #LeaderboardConfig.Periods + 1]
				render()
			end
		)
		for _, category in LeaderboardConfig.Categories do
			row(`  {category}`, Text.get("Ui.Menu.Show"), function()
				Net.get("RequestLeaderboard"):FireServer(category, leaderboardPeriod)
			end)
		end
		local board = snapshots.LeaderboardSnapshot
		if board then
			if #board.top == 0 then
				row(
					Text.format(
						"Ui.Menu.NoEntriesYet",
						{ category = board.category, value = board.period or "Lifetime" }
					)
				)
			end
			for rank, entry in board.top do
				local who = Players:GetPlayerByUserId(entry.userId)
				row(
					`  {board.category} ({board.period or "Lifetime"}) #{rank}: {if who
						then who.DisplayName
						else `user {entry.userId}`} - {entry.value}`
				)
			end
		end
		local goal = LocalPlayer:GetAttribute("NextGoal")
		if typeof(goal) == "string" and goal ~= "" then
			row(Text.format("Ui.Menu.SuggestedNextGoal", { goal = goal }))
		end
		if s and #s.history > 0 then
			local extracted, died, arrested, gold = 0, 0, 0, 0
			for _, entry in s.history do
				if entry.Outcome == "Extracted" then
					extracted += 1
					gold += entry.Gold or 0
				elseif entry.Outcome == "Arrested" then
					arrested += 1
				elseif entry.Outcome == "Died" then
					died += 1
				end
			end
			row(
				Text.format(
					"Ui.Menu.RecentExpeditionsExtractedDied",
					{ historyCount = #s.history, extracted = extracted, died = died, arrested = arrested, gold = gold }
				)
			)
		end
		if not ui048 then
			sections.Spellbook() -- 0.48 WP08: its own Magic tab with Ui048 on
		end
		row(Text.get("Ui.Menu.QuestJournalFinishedQuests"), Text.get("Ui.Menu.Open"), function()
			Net.get("RequestQuestJournal"):FireServer()
		end)
		local scene = snapshots.QuestScene
		if scene then
			row(Text.format("Ui.Menu.Scene", { title = scene.title }))
			for _, line in scene.lines do
				row(`  {line}`)
			end
		end
		local journal = snapshots.QuestJournal
		-- 0.47 B05: treasure trails in the same journal (evidence, never places)
		local trails = journal and journal.trails
		if trails then
			row(Text.format("Ui.Menu.TrailsCompleted", { count = #trails.completed }))
			for _, trail in trails.completed do
				row(Text.format("Ui.Menu.TrailDone", { name = trail.name, district = trail.district }))
			end
			for _, trail in trails.active do
				row(Text.format("Ui.Menu.TrailActive", { name = trail.name, found = trail.found, total = trail.total }))
				for _, text in trail.read do
					row(Text.format("Ui.Menu.TrailClue", { text = text }))
				end
			end
		end
		if journal then
			row(Text.format("Ui.Menu.FinishedQuests", { entriesCount = #journal.entries }))
			for _, entry in journal.entries do
				local label = `  {entry.title} ({entry.section or entry.category})`
				if #entry.prerequisites > 0 then
					label ..= ` · after {table.concat(entry.prerequisites, ", ")}`
				end
				if entry.replayable then
					row(label, Text.get("Ui.Menu.Replay"), function()
						Net.get("RequestQuestReplay"):FireServer(entry.id)
					end)
				else
					row(label .. " · " .. entry.text)
				end
			end
		end
		if not s then
			return
		end
		local rep = {}
		for kind, value in s.reputation do
			table.insert(rep, `{kind} {value}`)
		end
		row(Text.format("Ui.Menu.Reputation", { concat = table.concat(rep, ", ") }))
		row(Text.get("Ui.Menu.GrimoireAtlasAndYour"))
	end
	sections.Spellbook = function()
		local book = snapshots.SpellbookSnapshot
		if book then
			row(Text.format("Ui.Menu.SpellbookSpellsLearnedKnowledge", { learnedCount = #book.learned }))
			for _, tome in book.studyable or {} do
				row(Text.format("Ui.Menu.StudyTome", { name = tome.name }), Text.get("Ui.Menu.Study"), function()
					Net.get("RequestStudyTome"):FireServer(tome.uid)
				end)
			end
			for _, offer in book.offers do
				row(
					Text.format("Ui.Menu.ReplacementTomeGold", { name = offer.name, price = offer.price }),
					Text.get("Ui.Menu.Buy"),
					function()
						Net.get("RequestReplacementTome"):FireServer(offer.spellId)
					end
				)
			end
		end
	end
	sections.Home = function()
		local s = snapshots.PropertySnapshot
		-- 0.46 CAT.nb.2: Public -> Friends -> Private (previews at the Property Row)
		row(
			Text.format("Ui.Menu.InVisits", { property = s.property, neighborhood = s.neighborhood, visits = s.visits }),
			Text.get("Ui.Menu.Change"),
			function()
				local modes = EstateRules.VisitModes
				local index = table.find(modes, s.visits) or 0
				Net.get("RequestVisitPrivacy"):FireServer(modes[index % #modes + 1])
			end
		)
		row(Text.format("Ui.Menu.Chests", { chestsCount = #s.chests, spots = s.spots }))
		if #s.chests < s.spots then
			for index, size in Housing.ChestSizes do
				row(
					Text.format("Ui.Menu.SlotsGold", { size = size, value = Housing.ChestPrices[index] }),
					Text.get("Ui.Menu.Buy"),
					function()
						Net.get("RequestBuyChest"):FireServer(index)
					end
				)
			end
		end
		if not s.chests[selectedChest] then
			selectedChest = 1
		end
		for index, chest in s.chests do
			local label = Text.format("Ui.Menu.Chest", { index = index, ItemsCount = #chest.Items, Size = chest.Size })
			if index == selectedChest then
				row(Text.format("Ui.Menu.Open2", { label = label }))
			else
				row(label, Text.get("Ui.Menu.Open"), function()
					selectedChest = index
					render()
				end)
			end
		end
		local chestIndex = selectedChest
		local chest = s.chests[chestIndex]
		if chest then
			for _, item in chest.Items do
				row(itemName(item), Text.get("Ui.Menu.ToStash"), function()
					Net.get("RequestChest"):FireServer(chestIndex, item.uid, false)
				end)
			end
			local inventory = snapshots.InventorySnapshot
			if #chest.Items < chest.Size then
				for _, item in inventory and inventory.stash or {} do
					row(
						Text.format("Ui.Menu.Stash2", { itemName = itemName(item) }),
						Text.get("Ui.Menu.ToChest"),
						function()
							Net.get("RequestChest"):FireServer(chestIndex, item.uid, true)
						end
					)
				end
			end
		end
		for _, other in Players:GetPlayers() do
			if other ~= LocalPlayer then
				row(
					Text.format("Ui.Menu.Visit", { DisplayName = other.DisplayName }),
					Text.get("Ui.Menu.Visit2"),
					function()
						Net.get("RequestVisit"):FireServer(other.UserId)
					end
				)
			end
		end
	end
	local function marketInput(hint: string, value: string, onEdit: (string) -> ())
		local input = Instance.new("TextBox")
		input.Size = UDim2.new(1, -8, 0, 30)
		input.BackgroundColor3 = Ui.Colors.PanelLight
		input.TextColor3 = Ui.Colors.Text
		input.TextSize = 14
		input.PlaceholderText = hint
		input.Text = value
		input.ClearTextOnFocus = false
		input.Parent = list
		input.FocusLost:Connect(function(enterPressed)
			onEdit(input.Text)
			if enterPressed then
				render()
			end
		end)
		return input
	end

	local function rarityTag(rarity: any): string
		return if typeof(rarity) == "string" then ` ({rarity})` else ""
	end
	local function ago(at: any): string
		if typeof(at) ~= "number" then
			return ""
		end
		local seconds = math.max(0, workspace:GetServerTimeNow() - at)
		if seconds < 3600 then
			return `{math.max(1, math.floor(seconds / 60))} min ago`
		elseif seconds < 86400 then
			return `{math.floor(seconds / 3600)} h ago`
		end
		return `{math.floor(seconds / 86400)} d ago`
	end
	sections.Market = function()
		local search = marketInput(Text.get("Ui.Menu.ItemName"), marketSearch, function(value)
			marketSearch = value
		end)
		row(Text.get("Ui.Menu.FindAListingBy"), Text.get("Ui.Menu.Find"), function()
			marketSearch = search.Text
			render()
		end)
		local query = string.lower(string.match(marketSearch, "^%s*(.-)%s*$") or "")
		if query ~= "" then
			local candidates: { string } = {}
			for id, item in Items do
				if string.find(string.lower(item.displayName), query, 1, true) then
					table.insert(candidates, id)
				end
			end
			table.sort(candidates)
			for index = 1, math.min(8, #candidates) do
				local id = candidates[index]
				row(Items[id].displayName, Text.get("Ui.Menu.Listings"), function()
					if marketTemplate ~= id then
						snapshots.MarketResults = nil
					end
					marketTemplate = id
					Net.get("RequestMarketSearch"):FireServer(id)
					render()
				end)
			end
			if #candidates == 0 then
				row(Text.get("Ui.Menu.NoMatchingItems"))
			elseif #candidates > 8 then
				row(Text.get("Ui.Menu.NarrowTheSearchTo"))
			end
		end
		local templateId = marketTemplate
		if templateId then
			row(Items[templateId].displayName, Text.get("Ui.Menu.Refresh"), function()
				Net.get("RequestMarketSearch"):FireServer(templateId)
			end)
			local count = 0
			for _, entry in snapshots.MarketResults or {} do
				if entry.templateId == templateId and entry.expiresAt > workspace:GetServerTimeNow() then
					count += 1
					local label =
						Text.format("Ui.Menu.Gold2", { value = entry.rarity or "Listing", price = entry.price })
					if entry.seller == LocalPlayer.UserId then
						row(Text.format("Ui.Menu.Yours", { label = label }))
					else
						row(label, Text.get("Ui.Menu.Buy"), function()
							Net.get("RequestMarketBuy"):FireServer(entry.tradeId, templateId)
						end)
					end
				end
			end
			if count == 0 and snapshots.MarketResults then
				row(Text.get("Ui.Menu.NoActiveListings"))
			end
			-- 0.45: what this item actually sold for (anonymous market sales)
			local history = snapshots.MarketHistory
			if history and history.templateId == templateId and history.summary then
				local summary = history.summary
				if summary.sales > 0 then
					row(
						Text.format(
							"Ui.Menu.RecentSalesGoldTypical",
							{ sales = summary.sales, low = summary.low, high = summary.high, median = summary.median }
						)
					)
					for index = 1, math.min(5, #history.sales) do
						local sale = history.sales[index]
						row(
							Text.format(
								"Ui.Menu.SoldForGold",
								{ price = sale.price, rarityTag = rarityTag(sale.rarity), ago = ago(sale.at) }
							)
						)
					end
				else
					row(Text.get("Ui.Menu.NoRecentMarketSales"))
				end
			end
		end
		row(Text.get("Ui.Menu.PricesAreSetBy"))
		local mine = snapshots.MarketHistory and snapshots.MarketHistory.mine
		if mine and #mine > 0 then
			row(Text.get("Ui.Menu.YourRecentTrades"))
			for index = 1, math.min(8, #mine) do
				local trade = mine[index]
				local name = if Items[trade.templateId] then Items[trade.templateId].displayName else trade.templateId
				local money = if trade.side == "Sold" then `+{trade.net} gold (after tax)` else `-{trade.price} gold`
				row(`  {trade.side} {name}{rarityTag(trade.rarity)} · {money} · {ago(trade.at)}`)
			end
		end
		local inventory = snapshots.InventorySnapshot
		local level = LocalPlayer:GetAttribute("Level")
		local minimum = LocalPlayer:GetAttribute("MarketListingLevel")
		if PlaceInfo.kind() == "Tavern" and inventory and not inventory.inRun and typeof(minimum) == "number" then
			if typeof(level) ~= "number" or level < minimum then
				row(Text.format("Ui.Menu.ListingUnlocksAtLevel", { minimum = minimum }))
				return
			end
			local priceBox = marketInput(Text.get("Ui.Menu.ListingPriceInGold"), marketPrice, function(value)
				marketPrice = value
			end)
			for _, item in inventory.stash do
				-- same rule the server enforces (F02): ordinary loot sells to map merchants
				if ItemRules.tradeBlockReason(item) == nil then
					row(itemName(item), Text.get("Ui.Menu.List"), function()
						local price = tonumber(priceBox.Text)
						if price and price > 0 and price % 1 == 0 then
							marketPrice = priceBox.Text
							Net.get("RequestMarketList"):FireServer(item.uid, price)
						else
							priceBox.Text = ""
							priceBox.PlaceholderText = Text.get("Ui.Menu.EnterAPositiveWhole")
						end
					end)
				end
			end
		end
	end
	sections.Shop = function()
		row(Text.get("Ui.Menu.MOCKShopStudioOnly"))
		local Products = require(Shared.Config.Products)
		for _, product in Products.List do
			row(
				Text.format(
					"Ui.Menu.Mock",
					{ sku = product.sku, kind = product.kind, displayPrice = product.displayPrice }
				),
				Text.get("Ui.Menu.MockBuy"),
				function()
					Net.get("RequestMockPurchase"):FireServer(product.sku)
				end
			)
			if product.kind == "Random" then
				-- every outcome's exact chance before buying (A08 / M12.3)
				for _, odds in LineageOdds.rows(true) do
					row(Text.format("Ui.Menu.OddsEach", {
						rarity = odds.rarity,
						percent = odds.percent,
						each = LineageOdds.format(odds.each),
						names = table.concat(odds.names, ", "),
					}))
				end
			end
		end
	end
	sections.Directory = function()
		local s = snapshots.DirectorySnapshot
		local frame = Instance.new("Frame")
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.new(1, -8, 0, 28)
		frame.Parent = list
		local box = Instance.new("TextBox")
		box.PlaceholderText = Text.get("Ui.Menu.SearchNameJobPlace")
		box.Text = directorySearch
		box.ClearTextOnFocus = false
		box.Font = Enum.Font.Gotham
		box.TextSize = 14
		box.TextColor3 = Color3.new(1, 1, 1)
		box.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
		box.Size = UDim2.new(1, -110, 1, -2)
		box.Parent = frame
		local find = Ui.button(frame, Text.get("Ui.Menu.Search"), UDim2.fromOffset(100, 26), function()
			directorySearch = box.Text
			render()
		end)
		find.Position = UDim2.new(1, -100, 0, 0)
		box.FocusLost:Connect(function(enter)
			if enter then
				directorySearch = box.Text
				render()
			end
		end)
		local found = DirectoryView.filter(s.rows, directorySearch)
		row(Text.format("Ui.Menu.OfPeople", { foundCount = #found, rowsCount = #s.rows }))
		for index = 1, math.min(60, #found) do
			local person = found[index]
			row(`{person.name}, {person.role} · {person.site} · {person.hours}`)
			if #person.services > 0 then
				row(`    {table.concat(person.services, ", ")}`)
			end
		end
		-- 0.46 FD42.40.b: showcased estates (opt-in, fixed facts); visit from the Property Row
		local properties = snapshots.PropertyDirectory
		if properties then
			local estates = EstateRules.filterDirectory(properties.rows, directorySearch)
			row(Text.format("Ui.Menu.ShowcasedEstateS", { estatesCount = #estates }))
			for index = 1, math.min(40, #estates) do
				local estate = estates[index]
				row(Text.format("Ui.Menu.RecVisits", {
					name = estate.name,
					neighborhood = estate.neighborhood,
					house = estate.house,
					exterior = estate.exterior,
					interior = estate.interior,
					recommends = estate.recommends,
					visits = estate.visits,
				}))
			end
		end
	end
	local tabState: { [string]: any } = {}
	local function ctx(): MenuTabs.Ctx
		return {
			list = list,
			row = row,
			snapshots = snapshots,
			render = render,
			settings = SettingsController,
			input = InputController,
			state = tabState,
			close = function()
				hidePanel()
			end,
		}
	end
	sections.Quests = function()
		MenuTabs.quests(ctx())
	end
	sections.Grimoire = function()
		MenuTabs.grimoire(ctx())
	end
	sections.Atlas = function()
		MenuTabs.atlas(ctx())
	end
	sections.Chronicle = function()
		MenuTabs.chronicle(ctx())
	end
	sections.Professions = function() -- 0.47 F professions
		MenuTabs.professions(ctx())
	end
	sections.Mastery = function() -- 0.47 G02 spell mastery choices
		MenuTabs.mastery(ctx())
	end
	sections.Settings = function()
		MenuTabs.settings(ctx())
		local filling = LocalPlayer:GetAttribute("AutoFill") == true
		row(
			Text.format("Ui.Menu.SquadAutoFill", { value = if filling then "searching" else "off" }),
			Text.get("Ui.Menu.Toggle"),
			function()
				Net.get("RequestAutoFill"):FireServer(not filling)
			end
		)
	end

	-- 0.46 WP16: market extras, shop history/season, Social tab (Util/MenuSections046)
	MenuSections046.install(sections, {
		row = row,
		snapshots = snapshots,
		rerender = function()
			if panel.Visible then
				render()
			end
		end,
		marketTemplate = function()
			return marketTemplate
		end,
		marketSearch = function()
			return marketSearch
		end,
		priceText = function()
			return marketPrice
		end,
		list = list,
	})
	local order = {
		"Journal",
		"Quests",
		"Grimoire",
		"Atlas",
		"Chronicle",
		"Professions",
		"Mastery",
		"Contracts",
		"Storage",
		"Home",
		"Market",
		"Enhance",
		"Ascension",
		"Identity",
		"Shop",
		"Social",
		"Directory",
		"Settings",
	}
	local needs = {
		Contracts = "ContractSnapshot",
		Storage = "StorageSnapshot",
		Enhance = "EnhanceReady",
		Journal = "RestedReady",
		Shop = "MockShop",
		Home = "PropertySnapshot",
		Market = "MarketReady",
		Directory = "DirectorySnapshot",
		Quests = "QuestSnapshot",
		Grimoire = "GrimoireSnapshot",
		Atlas = "HistorySnapshot",
		Chronicle = "HistorySnapshot",
		Professions = "ProfessionSnapshot",
		Mastery = "MasterySnapshot",
		Ascension = nil,
		Settings = nil,
		Spellbook = "SpellbookSnapshot", -- 0.48 WP08 (Ui048 only; not in `order`)
	}

	-- 0.48 WP08: which tab is shown (keeps the Back stack and per-group memory)
	local function selectTab(name: string)
		current = name
		if ui048 then
			UiRules.go(nav, name)
		end
	end

	local function available(): { [string]: boolean }
		local out: { [string]: boolean } = {}
		for _, group in MenuGroups048.Groups do
			for _, tab in group.tabs do
				local need = needs[tab]
				if sections[tab] and (need == nil or snapshots[need] ~= nil) then
					out[tab] = true
				end
			end
		end
		out.Stats = true
		out.Guide = GuideController ~= nil and GuideController:Available()
		out.Status = RecoveryController ~= nil and RecoveryController:Available()
		return out
	end

	local function runAction(name: string)
		if name == "Stats" then
			Net.get("RequestStatSheet"):FireServer() -- the sheet opens and closes the menu
		elseif name == "Guide" and GuideController then
			GuideController:OpenBrowse()
		elseif name == "Status" and RecoveryController then
			RecoveryController:Toggle()
		end
	end

	local renderedTab: string? = nil
	local unavailableNote: string? = nil
	local function saveScroll()
		if renderedTab then
			nav.scroll[renderedTab] = list.CanvasPosition.Y
		end
	end

	local function groupButton(parent: Instance, text: string, selected: boolean, color: Color3?, onClick: () -> ())
		local button = Ui.button(
			parent,
			if selected then `> {text}` else text, -- non-colour cue for the selection (PX02-73)
			UDim2.fromOffset(0, if touch then 32 else 28),
			onClick,
			if selected then Ui.Colors.Good else color
		)
		button.AutomaticSize = Enum.AutomaticSize.X
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 8)
		pad.PaddingRight = UDim.new(0, 8)
		pad.Parent = button
	end

	local function renderGrouped()
		saveScroll()
		Ui.clearRows(list)
		for _, frame in { tabs, subTabs :: ScrollingFrame } do
			for _, child in frame:GetChildren() do
				if child:IsA("GuiButton") then
					child:Destroy()
				end
			end
		end
		local live = available()
		if not live[current] then
			current = "Settings"
		end
		local views = UiRules.groups(live)
		local groupId = UiRules.groupOf(current) or "Settings"
		for _, view in views do
			groupButton(tabs, Text.get(`Ui.Menu048.Group.{view.id}`), view.id == groupId, nil, function()
				local entry = UiRules.entryFor(nav, view)
				if entry and UiRules.isAction(entry) then
					runAction(entry)
				elseif entry then
					selectTab(entry)
					render()
				end
			end)
		end
		for _, view in views do
			if view.id == groupId then
				for _, entry in view.entries do
					local action = UiRules.isAction(entry)
					groupButton(
						subTabs :: ScrollingFrame,
						Text.get(if action then `Ui.Menu048.Action.{entry}` else `Ui.Menu048.Tab.{entry}`),
						entry == current,
						if action then Ui.Colors.Panel else nil,
						function()
							if action then
								runAction(entry)
							else
								selectTab(entry)
								render()
							end
						end
					)
				end
			end
		end
		-- PX06-27: a hub-only tab on an expedition says why instead of vanishing
		if PlaceInfo.kind() == "Map" then
			for _, tab in UiRules.hubOnlyIn(groupId) do
				if not live[tab] then
					local name = Text.get(`Ui.Menu048.Tab.{tab}`)
					groupButton(
						subTabs :: ScrollingFrame,
						Text.format("Ui.Menu048.Unavailable", { name = name }),
						false,
						Ui.Colors.Panel,
						function()
							unavailableNote = name
							render()
						end
					)
				end
			end
		end
		if unavailableNote then
			row(Text.format("Ui.Menu048.HubOnly", { name = unavailableNote }))
			unavailableNote = nil
		end
		sections[current]()
		renderedTab = current
		local saved = nav.scroll[current]
		task.defer(function()
			list.CanvasPosition =
				Vector2.new(0, UiRules.restoreScroll(saved, list.AbsoluteCanvasSize.Y, list.AbsoluteWindowSize.Y))
		end)
	end

	render = function()
		if ui048 then
			renderGrouped()
			return
		end
		Ui.clearRows(list)
		for _, child in tabs:GetChildren() do
			if child:IsA("GuiButton") then
				child:Destroy()
			end
		end
		for _, name in order do
			local need = needs[name]
			if need == nil or snapshots[need] ~= nil then
				Ui.button(tabs, name, UDim2.fromOffset(78, 26), function()
					current = name
					render()
				end, if name == current then Ui.Colors.Good else nil)
			end
		end
		local need = needs[current]
		if need ~= nil and snapshots[need] == nil then
			current = "Settings"
		end
		sections[current]()
	end

	for _, remote in
		{
			"ContractSnapshot",
			"StorageSnapshot",
			"InventorySnapshot",
			"AscensionPreview",
			"HistorySnapshot",
			"LeaderboardSnapshot",
			"PropertySnapshot",
			"MarketResults",
			"MarketHistory",
			"DirectorySnapshot",
			"PropertyDirectory",
			"QuestJournal",
			"QuestScene",
			"SpellbookSnapshot",
			"QuestSnapshot",
			"ProfessionSnapshot",
			"EndgameSnapshot",
			"MasterySnapshot",
			table.unpack(MenuSections046.Remotes),
		}
	do
		Net.get(remote).OnClientEvent:Connect(function(snapshot)
			snapshots[remote] = snapshot
			if remote == "AscensionPreview" then
				selectTab("Ascension")
			end
			if panel.Visible then
				render()
			end
		end)
	end
	-- 0.46 M9.7: the Grimoire tab (every place, no flag) follows GrimoireState
	GrimoireState.onChanged(function(snapshot)
		snapshots.GrimoireSnapshot = snapshot
		if panel.Visible then
			render()
		end
	end)
	GrimoireState.get()

	-- Enhance shows once the server says the feature exists (it answers the
	-- request with a Notify); the stash list comes from InventorySnapshot.
	snapshots.EnhanceReady = if LocalPlayer:GetAttribute("EnhanceEnabled") then true else nil
	LocalPlayer:GetAttributeChangedSignal("EnhanceEnabled"):Connect(function()
		snapshots.EnhanceReady = if LocalPlayer:GetAttribute("EnhanceEnabled") then true else nil
	end)

	-- Journal shows once the server runs progression extras (RestedXP attribute set)
	local function refreshJournal()
		snapshots.RestedReady = if LocalPlayer:GetAttribute("RestedXP") ~= nil then true else nil
	end
	LocalPlayer:GetAttributeChangedSignal("RestedXP"):Connect(refreshJournal)
	refreshJournal()
	local function refreshShop()
		snapshots.MockShop = if LocalPlayer:GetAttribute("MockShop") then true else nil
	end
	LocalPlayer:GetAttributeChangedSignal("MockShop"):Connect(refreshShop)
	refreshShop()
	local function refreshMarket()
		snapshots.MarketReady = if LocalPlayer:GetAttribute("MarketEnabled") then true else nil
		if panel.Visible then
			render()
		end
	end
	LocalPlayer:GetAttributeChangedSignal("MarketEnabled"):Connect(refreshMarket)
	refreshMarket()

	local stations = Stations.new(gui)
	local deskTabs: { [string]: string } = { MarketDesk = "Market", JournalDesk = "Journal" }
	for station, tab in deskTabs do
		stations:action(station, "Open", tab, function()
			local required = needs[tab]
			if required and snapshots[required] == nil then
				return
			end
			selectTab(tab)
			panel.Visible = true
			Modal.opened("Menu")
			render()
		end)
	end
	stations:start()

	hidePanel = function()
		if panel.Visible then
			saveScroll()
		end
		panel.Visible = false
		Modal.closed("Menu")
	end
	goBack = function()
		local previous = UiRules.back(nav, available())
		if previous then
			current = previous
			render()
		else
			hidePanel() -- nothing to go back to: Back closes, predictably
		end
	end
	Modal.register("Menu", "menu", function()
		if panel.Visible then
			saveScroll()
		end
		panel.Visible = false
	end, function()
		return UiRules.transactionalTab(current)
	end)

	toggleMenu = function()
		if panel.Visible then
			hidePanel()
			return
		end
		panel.Visible = true
		Modal.opened("Menu")
		if panel.Visible then
			Net.get("RequestQuestSnapshot"):FireServer()
			GrimoireState.refresh()
			if snapshots.RestedReady then
				Net.get("RequestHistory"):FireServer()
			end
			local kind = PlaceInfo.kind()
			if snapshots.DirectorySnapshot == nil and (kind == "Tavern" or kind == "Neighborhood") then
				Net.get("RequestDirectory"):FireServer()
			end
			if kind == "Tavern" or kind == "Neighborhood" then
				Net.get("RequestPropertyDirectory"):FireServer()
			end
			if kind ~= "Map" then
				Net.get("RequestSpellbook"):FireServer() -- learned spells + replacement tomes (A10)
			end
			render()
		end
	end
	toggle.MouseButton1Click:Connect(toggleMenu :: () -> ())
end

return MenuController
