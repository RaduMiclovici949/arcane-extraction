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
local IdentityPreview = require(Shared.Util.IdentityPreview)
local Lineages = require(Shared.Config.Lineages)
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
local ContractText = require(Shared.Util.ContractText)
local DisplayNames = require(Shared.Util.DisplayNames)
local Enhancement = require(Shared.Util.Enhancement)
local QuestText = require(Shared.Util.QuestText)
local Loadout = require(Shared.Util.Loadout)
local Regions = require(Shared.Config.Regions)
local SettingsConfig = require(Shared.Config.Settings)
local MenuKit = require(script.Parent.Parent.Parent.Util.MenuKit)
local MenuPages = require(script.Parent.Parent.Parent.Util.MenuPages)
local Nav = require(script.Parent.Parent.Parent.Util.Nav)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local UiRules = require(Shared.Util.UiRules)
local MenuGroups048 = require(Shared.Config.MenuGroups048)
local UserInputService = game:GetService("UserInputService")
local LeaderboardConfig = require(game:GetService("ReplicatedStorage").Shared.Config.Leaderboards)

local LocalPlayer = Players.LocalPlayer

local MenuController = {}
MenuController.OptionalDependencies = { "GuideController", "RecoveryController", "InventoryController" }

local snapshots: { [string]: any } = {}
local kitChoice: { [number]: number } = {} -- 0.47 B05: kit template picked per preset slot
local SettingsController: any
local InputController: any
local GuideController: any
local RecoveryController: any
local InventoryController: any
local toggleMenu: (() -> ())? = nil

function MenuController:Init(registry)
	SettingsController = registry.SettingsController
	InputController = registry.InputController
	GuideController = registry.GuideController
	RecoveryController = registry.RecoveryController
	InventoryController = registry.InventoryController
end

function MenuController:Toggle()
	if toggleMenu then
		toggleMenu()
	end
end

local function itemName(item: any): string
	local name = DisplayNames.item(item.id) -- words, never the id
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
	if ui048 then
		-- keyboard / gamepad selection stays inside the open book (founder
		-- reassessment: arrows and Enter never wander to the tutorial card)
		panel.BackgroundTransparency = 0 -- the bright Tavern showed through behind the text
		panel.SelectionGroup = true
		panel.SelectionBehaviorUp = Enum.SelectionBehavior.Stop
		panel.SelectionBehaviorDown = Enum.SelectionBehavior.Stop
		panel.SelectionBehaviorLeft = Enum.SelectionBehavior.Stop
		panel.SelectionBehaviorRight = Enum.SelectionBehavior.Stop
	end
	local nav = UiRules.newNav()
	local subTabs: ScrollingFrame? = nil
	local hidePanel: () -> ()
	local goBack: () -> ()
	-- 0.48 redesign (founder reassessment): a BOOK. Destinations on a vertical
	-- rail (fixed count, never clipped), the destination's sections on one
	-- row, a title that says where you are, Back and Close, and the page.
	-- docs/audits/0.48/UI_ARCHITECTURE.md
	local rail: Frame? = nil
	local title: TextLabel? = nil
	local railWidth = 150
	if ui048 then
		panelLimit.MaxSize = Vector2.new(880, 620)
		local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
		railWidth = if viewport.X < 760 then 112 else 150
		tabs.Visible = false
		local railFrame = Instance.new("Frame")
		railFrame.Name = "Rail"
		railFrame.BackgroundColor3 = Ui.Colors.Panel
		railFrame.BackgroundTransparency = 0.3
		railFrame.BorderSizePixel = 0
		railFrame.Position = UDim2.fromOffset(8, 8)
		railFrame.Size = UDim2.new(0, railWidth, 1, -16)
		railFrame.Parent = panel
		local railCorner = Instance.new("UICorner")
		railCorner.CornerRadius = UDim.new(0, 8)
		railCorner.Parent = railFrame
		local railPad = Instance.new("UIPadding")
		railPad.PaddingTop = UDim.new(0, 6)
		railPad.PaddingLeft = UDim.new(0, 6)
		railPad.PaddingRight = UDim.new(0, 6)
		railPad.Parent = railFrame
		local railLayout = Instance.new("UIListLayout")
		railLayout.Padding = UDim.new(0, 4)
		railLayout.SortOrder = Enum.SortOrder.LayoutOrder
		railLayout.Parent = railFrame
		rail = railFrame
		local left = railWidth + 20
		local heading =
			Ui.label(panel, "", UDim2.new(1, -(left + 88), 0, 32), UDim2.fromOffset(left, 8), 17, Ui.Colors.Gold)
		heading.Name = "Where"
		heading.Font = Enum.Font.GothamBold
		heading.TextTruncate = Enum.TextTruncate.AtEnd
		heading.TextWrapped = false
		title = heading
		local back = Ui.button(panel, "<", UDim2.fromOffset(32, 32), function()
			goBack()
		end)
		back.Name = "Back"
		back.AnchorPoint = Vector2.new(1, 0)
		back.Position = UDim2.new(1, -46, 0, 8)
		local close = Ui.button(panel, "X", UDim2.fromOffset(32, 32), function()
			hidePanel()
		end)
		close.Name = "Close"
		close.AnchorPoint = Vector2.new(1, 0)
		close.Position = UDim2.new(1, -8, 0, 8)
		-- the sections: one row that wraps (at most 4 sections + actions)
		local sub = Instance.new("ScrollingFrame")
		sub.Name = "GroupTabs"
		sub.Selectable = false -- a re-render must not park keyboard selection on the strip
		sub.BorderSizePixel = 0
		sub.CanvasSize = UDim2.fromOffset(0, 0)
		sub.ScrollingEnabled = false
		sub.ScrollBarThickness = 0
		sub.BackgroundTransparency = 1
		sub.Size = UDim2.new(1, -(left + 8), 0, 34)
		sub.AutomaticSize = Enum.AutomaticSize.Y
		sub.Position = UDim2.fromOffset(left, 46)
		sub.Parent = panel
		Ui.clipSelection(sub)
		local subLayout = Instance.new("UIListLayout")
		subLayout.FillDirection = Enum.FillDirection.Horizontal
		subLayout.Wraps = true
		subLayout.Padding = UDim.new(0, 6)
		subLayout.SortOrder = Enum.SortOrder.LayoutOrder
		subLayout.Parent = sub
		subTabs = sub
		-- a destination with no section tabs gives the strip's band to the page
		local function placeList()
			local tabs = false
			for _, child in sub:GetChildren() do
				if child:IsA("GuiButton") and child.Visible then
					tabs = true
					break
				end
			end
			local top = if tabs then 46 + math.max(34, sub.AbsoluteSize.Y) + 8 else 50
			list.Position = UDim2.fromOffset(left, top)
			list.Size = UDim2.new(1, -(left + 8), 1, -(top + 8))
		end
		sub:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeList)
		sub.ChildAdded:Connect(function()
			task.defer(placeList)
		end)
		sub.ChildRemoved:Connect(function()
			task.defer(placeList)
		end)
		placeList()
		list.ScrollBarThickness = 8
		local listLayout = list:FindFirstChildWhichIsA("UIListLayout")
		if listLayout then
			listLayout.Padding = UDim.new(0, 6)
		end
	end
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	local current = if ui048 then MenuGroups048.Landing.section else "Settings"
	local selectedChest = 1
	local marketTemplate: string? = nil
	local marketSearch = ""
	local marketPrice = ""
	local directorySearch = ""
	local render: () -> ()
	local leaderboardPeriod = "Lifetime"

	-- 0.48 redesign: every page is built from Util/MenuKit (headings, cards,
	-- progress, actions). `kit` is rebuilt for each render; `row` / `heading`
	-- forward to it so inherited pages keep working unchanged.
	local kit: MenuKit.Kit = MenuKit.new(list, touch)
	local function heading(text: string)
		kit.heading(text)
	end
	local function row(text: string, buttonText: string?, onClick: (() -> ())?)
		if ui048 then
			kit.row(text, buttonText, onClick)
			return
		end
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
	-- 0.48 redesign: the contract board as cards (what to do, what you get,
	-- how far along you are), active contracts first
	local function contractCards(s: any)
		kit.text(Text.format("Ui.Contracts.How", { max = s.max }), true)
		kit.heading(Text.format("Ui.Contracts.Active", { n = #s.active, max = s.max }))
		if #s.active == 0 then
			kit.empty(Text.get("Ui.Contracts.NoneActive"))
		end
		for _, active in s.active do
			local template = Contracts.ById[active.Template]
			if active.Authored then
				kit.card({
					title = ContractText.title(active),
					lines = { Text.get("Ui.Contracts.Authored") },
					actions = {
						{
							text = Text.get("Ui.Contracts.OpenQuests"),
							onClick = function()
								Nav.open("Journal", "Quests")
							end,
						},
					},
				})
			else
				kit.card({
					title = ContractText.title(active),
					subtitle = ContractText.difficulty(active),
					lines = {
						ContractText.objective(active) or "",
						Text.format("Ui.Contracts.Reward", { reward = ContractText.reward(active) }),
					},
					progress = if template
						then { have = math.min(tonumber(active.Progress) or 0, template.count), need = template.count }
						else nil,
					accent = Ui.Colors.Gold,
				})
			end
		end
		local categories: { string } = { "Daily", "Weekly" }
		if s.fieldBoards then
			table.insert(categories, "Grand")
			table.insert(categories, "Career")
		end
		local full = #s.active >= s.max
		for _, category in categories do
			kit.heading(Text.get(`Ui.Contracts.Board.{category}`))
			if category == "Daily" or category == "Weekly" then
				kit.row(Text.get("Ui.Contracts.RerollHow"), Text.get("Ui.Menu.Reroll"), function()
					Net.get("RequestContractReroll"):FireServer(category)
				end)
			end
			local offers: { any } = {}
			for _, offer in (s.fieldBoards and s.fieldBoards[category]) or {} do
				table.insert(offers, { subject = offer, key = offer.key })
			end
			for _, id in (s.boards and s.boards[category]) or {} do
				table.insert(offers, { subject = id, key = id })
			end
			if #offers == 0 then
				kit.empty(Text.get("Ui.Contracts.NoOffers"))
			end
			for _, offer in offers do
				kit.card({
					title = ContractText.title(offer.subject),
					subtitle = ContractText.difficulty(offer.subject),
					lines = {
						ContractText.objective(offer.subject) or "",
						Text.format("Ui.Contracts.Reward", { reward = ContractText.reward(offer.subject) }),
					},
					actions = if full
						then nil
						else {
							{
								text = Text.get("Ui.Menu.Accept"),
								onClick = function()
									Net.get("RequestContractAccept"):FireServer(offer.key)
								end,
							},
						},
				})
			end
			if full and #offers > 0 then
				kit.text(Text.get("Ui.Contracts.Full"), true)
			end
		end
	end

	sections.Contracts = function()
		local s = snapshots.ContractSnapshot
		if ui048 then
			contractCards(s)
		end
		if not ui048 then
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
						Text.format("Ui.Menu.Gold", {
							id = ContractText.title(id),
							difficulty = difficulty(t and t.tier),
							value = t and t.reward.gold or 0,
						}),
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
					row(`  {ContractText.progress(active)}`)
				end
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
	-- 0.48 redesign: Items › Vault & presets as explained cards
	local vaultPicker = false
	local function storageCards(s: any)
		kit.text(Text.get("Ui.Storage.How"), true)
		kit.card({
			title = Text.format("Ui.Menu.SoulboundPouch", { pouchCount = #s.pouch, pouchSlots = s.pouchSlots }),
			lines = { Text.get("Ui.Storage.PouchHow") },
		})
		for _, item in s.pouch do
			kit.row(`  {itemName(item)}`, Text.get("Ui.Menu.TakeOut"), function()
				Net.get("RequestPouch"):FireServer(item.uid, false)
			end)
		end
		kit.card({
			title = Text.format("Ui.Menu.EternalVault", { eternalCount = #s.eternal, eternalSlots = s.eternalSlots }),
			lines = { Text.get("Ui.Storage.VaultHow") },
			actions = {
				{
					text = Text.get(if vaultPicker then "Ui.Storage.HidePicker" else "Ui.Storage.ShowPicker"),
					onClick = function()
						vaultPicker = not vaultPicker
						render()
					end,
				},
			},
		})
		for _, item in s.eternal do
			kit.row(`  {itemName(item)}`, Text.get("Ui.Menu.ToStash"), function()
				Net.get("RequestEternal"):FireServer(item.uid, false)
			end)
		end
		if vaultPicker then
			local inventory = snapshots.InventorySnapshot
			local any = false
			for _, item in inventory and inventory.stash or {} do
				if not item.bound then
					any = true
					kit.row(
						Text.format("Ui.Menu.Stash", { itemName = itemName(item) }),
						Text.get("Ui.Menu.ToVault"),
						function()
							Net.get("RequestEternal"):FireServer(item.uid, true)
						end
					)
				end
			end
			if not any then
				kit.empty(Text.get("Ui.Storage.NothingToProtect"))
			end
		end
		kit.heading(Text.get("Ui.Storage.Presets"))
		kit.text(Text.get("Ui.Storage.PresetsHow"), true)
		local lastAt, lastIndex = -1, nil
		for key, preset in s.presets or {} do
			if (tonumber(preset.LastUsed) or -1) > lastAt then
				lastAt, lastIndex = tonumber(preset.LastUsed) or -1, tonumber(key)
			end
		end
		for index = 1, s.presetSlots or 3 do
			local preset = (s.presets or {})[tostring(index)]
			local kits = KitTemplates.List
			local template = kits[kitChoice[index] or 1]
			local actions = {
				{
					text = Text.get("Ui.Storage.SaveCurrent"),
					onClick = function()
						Net.get("RequestPreset"):FireServer(index, "Save")
					end,
				},
			}
			if preset then
				table.insert(actions, {
					text = Text.get("Ui.Menu.Apply"),
					onClick = function()
						Net.get("RequestPreset"):FireServer(index, "Apply")
					end,
				})
				table.insert(actions, {
					text = Text.get("Ui.Menu.Name"),
					onClick = function()
						local names = Expedition.PresetNames
						local at = table.find(names, preset.Name or "") or 0
						Net.get("RequestPreset"):FireServer(index, "Name", names[at % #names + 1])
					end,
				})
			end
			table.insert(actions, {
				text = Text.get("Ui.Menu.KitNext"),
				onClick = function()
					kitChoice[index] = (kitChoice[index] or 1) % #kits + 1
					render()
				end,
			})
			table.insert(actions, {
				text = Text.get("Ui.Menu.KitUse"),
				onClick = function()
					Net.get("RequestPreset"):FireServer(index, "Template", template.id)
				end,
			})
			kit.card({
				title = Text.format("Ui.Storage.PresetTitle", {
					index = index,
					name = if preset and preset.Name then preset.Name else Text.get("Ui.Storage.PresetEmpty"),
				}),
				subtitle = if index == lastIndex then Text.get("Ui.Storage.LastUsed") else nil,
				lines = { Text.format("Ui.Menu.KitTemplate", { name = template.name }) },
				actions = actions,
				accent = if index == lastIndex then Ui.Colors.Gold else nil,
			})
			-- the quote rows (buy missing / refill) say which preset they serve
			MenuSections046.presetQuote(function(text: string, buttonText: string?, onClick: (() -> ())?)
				kit.row(
					if text == "" then Text.format("Ui.Storage.ForPreset", { index = index }) else text,
					buttonText,
					onClick
				)
			end, snapshots, index)
		end
	end

	sections.Storage = function()
		local s = snapshots.StorageSnapshot
		if ui048 then
			storageCards(s)
			return
		end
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
			local template = kits[kitChoice[index] or 1]
			row(Text.format("Ui.Menu.KitTemplate", { name = template.name }), Text.get("Ui.Menu.KitNext"), function()
				kitChoice[index] = (kitChoice[index] or 1) % #kits + 1
				render()
			end)
			row("", Text.get("Ui.Menu.KitUse"), function()
				Net.get("RequestPreset"):FireServer(index, "Template", template.id)
			end)
			MenuSections046.presetQuote(row, snapshots, index)
		end
	end
	-- 0.48 founder reassessment: Items › Enhance as item cards (what it does
	-- now and next, the chance, when it is guaranteed, the cost against what
	-- you have), instead of one line on an empty page
	local function enhanceCards(inventory: any)
		local materials = inventory.materials or {}
		local essence = materials.Essence or 0
		local gold = LocalPlayer:GetAttribute("Gold") or 0
		kit.heading(Text.get("Ui.Enhance.Heading"))
		kit.text(Text.get("Ui.Enhance.How"))
		kit.text(Text.format("Ui.Enhance.Have", { gold = gold, essence = essence }), true)
		if PlaceInfo.kind() ~= "Tavern" then
			kit.text(Text.get("Ui.Enhance.TavernOnly"), true)
		end
		local function effect(kind: string, level: number): string
			if level <= 0 then
				return Text.get("Ui.Enhance.EffectNone")
			end
			return Text.format(`Ui.Enhance.Effect.{kind}`, { level = level, percent = 2 * level })
		end
		local function card(item: any, equipped: boolean)
			local template = Items[item.id]
			local kind = template and template.kind
			if not (kind and Enhancement.Kinds[kind]) then
				return
			end
			local level = item.e or 0
			local lines = { effect(kind, level) }
			local actions = {}
			if item.bound then
				table.insert(lines, Text.get("Ui.Enhance.Bound"))
			elseif level >= Enhancement.MaxLevel then
				table.insert(lines, Text.get("Ui.Enhance.Maxed"))
			else
				local nextLevel = level + 1
				local costGold, costEssence = Enhancement.cost(nextLevel)
				table.insert(lines, Text.format("Ui.Enhance.Next", { next = effect(kind, nextLevel) }))
				table.insert(
					lines,
					Text.format("Ui.Enhance.Chance", {
						percent = math.floor(Enhancement.SuccessChance[nextLevel] * 100 + 0.5),
						attempts = Enhancement.attemptsToGuarantee(nextLevel, item.ef or 0),
					})
				)
				table.insert(
					lines,
					Text.format(
						if gold >= costGold and essence >= costEssence
							then "Ui.Enhance.Cost"
							else "Ui.Enhance.CostShort",
						{ gold = costGold, essence = costEssence }
					)
				)
				if equipped then
					table.insert(lines, Text.get("Ui.Enhance.Unequip"))
				elseif PlaceInfo.kind() == "Tavern" then
					table.insert(actions, {
						text = Text.format("Ui.Enhance.Do", { level = nextLevel }),
						onClick = function()
							Net.get("RequestEnhance"):FireServer(item.uid)
						end,
					})
				end
			end
			kit.card({
				title = itemName(item),
				subtitle = Text.get(if equipped then "Ui.Enhance.Equipped" else "Ui.Enhance.InStash"),
				lines = lines,
				progress = { have = level, need = Enhancement.MaxLevel, label = Text.get("Ui.Enhance.Level") },
				actions = actions,
			})
		end
		local any = false
		for _, slot in { "Wand", "Armor", "Trinket" } do
			local item = inventory.equipped and inventory.equipped[slot]
			if item then
				any = true
				card(item, true)
			end
		end
		for _, item in inventory.stash or {} do
			local template = Items[item.id]
			if template and Enhancement.Kinds[template.kind] then
				any = true
				card(item, false)
			end
		end
		if not any then
			kit.empty(Text.get("Ui.Enhance.Empty"))
		end
		kit.go(Text.get("Ui.Enhance.Materials"), "Journal", "Handbook")
	end
	sections.Enhance = function()
		local inventory = snapshots.InventorySnapshot
		if ui048 and inventory then
			enhanceCards(inventory)
			return
		end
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
						else Text.get("Ui.Menu048.AnotherPlayer")} - {entry.value}`
				)
			end
		end
		-- the onboarding goal id is a key, never shown as is; under Ui048 the
		-- Journal › Goals page owns the recommendation
		local goal = LocalPlayer:GetAttribute("NextGoal")
		if not ui048 and typeof(goal) == "string" and goal ~= "" then
			local key = `Onboarding.{goal}`
			local said = Text.get(key)
			if said ~= key then
				row(Text.format("Ui.Menu.SuggestedNextGoal", { goal = said }))
			end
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
	-- 0.48 redesign: Spells › Spellbook says where the hotbar spells come
	-- from, what learning means, and what to do next
	local function spellbookCards(book: any)
		kit.text(Text.get("Ui.Spells.How"), true)
		kit.heading(Text.get("Ui.Spells.Hotbar"))
		local equipped = Loadout.decode(LocalPlayer:GetAttribute("Loadout") :: string?)
		local names = {}
		for _, spellId in equipped do
			if spellId ~= "" then
				table.insert(names, DisplayNames.spell(spellId))
			end
		end
		kit.card({
			title = if #names > 0 then table.concat(names, " · ") else Text.get("Ui.Spells.HotbarEmpty"),
			lines = { Text.get("Ui.Spells.HotbarHow") },
			actions = {
				{
					text = Text.get("Ui.Spells.ChangeGear"),
					onClick = function()
						Nav.open("Items", "Inventory")
					end,
				},
			},
		})
		kit.heading(Text.format("Ui.Spells.Learned", { n = #book.learned }))
		if #book.learned == 0 then
			kit.empty(Text.get("Ui.Spells.LearnedNone"))
		else
			local learned = {}
			for _, spellId in book.learned do
				table.insert(learned, DisplayNames.spell(spellId))
			end
			kit.text(table.concat(learned, ", "))
		end
		if book.studyable and #book.studyable > 0 then
			kit.heading(Text.get("Ui.Spells.Study"))
			for _, tome in book.studyable do
				kit.row(Text.format("Ui.Menu.StudyTome", { name = tome.name }), Text.get("Ui.Menu.Study"), function()
					Net.get("RequestStudyTome"):FireServer(tome.uid)
				end)
			end
		end
		if #book.offers > 0 then
			kit.heading(Text.get("Ui.Spells.Replacements"))
			kit.text(Text.get("Ui.Spells.ReplacementsHow"), true)
			for _, offer in book.offers do
				kit.row(
					Text.format("Ui.Menu.ReplacementTomeGold", { name = offer.name, price = offer.price }),
					Text.get("Ui.Menu.Buy"),
					function()
						Net.get("RequestReplacementTome"):FireServer(offer.spellId)
					end
				)
			end
		end
		kit.heading(Text.get("Ui.Spells.GetMore"))
		kit.text(Text.get("Ui.Spells.GetMoreHow"), true)
		kit.go(Text.get("Ui.Spells.PinSpell"), "Journal", "Goals")
	end

	sections.Spellbook = function()
		local book = snapshots.SpellbookSnapshot
		if book and ui048 then
			spellbookCards(book)
		elseif book then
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
			return Text.format("Ui.Market.MinAgo", { n = math.max(1, math.floor(seconds / 60)) })
		elseif seconds < 86400 then
			return Text.format("Ui.Market.HoursAgo", { n = math.floor(seconds / 3600) })
		end
		return Text.format("Ui.Market.DaysAgo", { n = math.floor(seconds / 86400) })
	end
	sections.Market = function()
		if ui048 then
			-- founder reassessment: what the market is, how to buy, how to sell
			kit.heading(Text.get("Ui.Market.Heading"))
			kit.text(Text.format("Ui.Market.How", {
				level = tostring(LocalPlayer:GetAttribute("MarketListingLevel") or 5),
			}))
		end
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
					local label = Text.format(
						"Ui.Menu.Gold2",
						{ value = entry.rarity or Text.get("Ui.Market.Listing"), price = entry.price }
					)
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
				local name = DisplayNames.item(trade.templateId)
				local money = if trade.side == "Sold"
					then Text.format("Ui.Market.SoldFor", { gold = trade.net })
					else Text.format("Ui.Market.BoughtFor", { gold = trade.price })
				row(Text.format(if trade.side == "Sold" then "Ui.Market.SoldRow" else "Ui.Market.BoughtRow", {
					name = name .. rarityTag(trade.rarity),
					money = money,
					ago = ago(trade.at),
				}))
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
			if product.grants == "LineageGuaranteed" then
				-- A08 guaranteed purchase: pick the exact lineage, see what it gives
				row(Text.format("Ui.IdentityPreview.BuyHeader", {
					price = product.displayPrice,
					rarity = product.rarity or "",
				}))
				for _, lineage in Lineages.List do
					if lineage.rarity == product.rarity then
						row(
							Text.format("Ui.IdentityPreview.BuyRow", {
								title = IdentityPreview.title(lineage.id),
								list = IdentityPreview.describe(lineage.id),
							}),
							Text.get("Ui.Menu.MockBuy"),
							function()
								Net.get("RequestMockPurchase"):FireServer(product.sku, { lineageId = lineage.id })
							end
						)
					end
				end
				continue
			end
			row(
				Text.format(
					"Ui.Menu.Mock",
					{ sku = DisplayNames.product(product.sku), displayPrice = product.displayPrice }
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
	-- 0.48 founder reassessment: People & places by region (chips), people as a
	-- two-column grid of small cards instead of 200 lines in one list
	local directoryRegion: string? = nil
	local function directoryGrid(rows: { any }, found: { any })
		local regions: { string } = {}
		local seen: { [string]: boolean } = {}
		for _, person in rows do
			if not seen[person.region] then
				seen[person.region] = true
				table.insert(regions, person.region)
			end
		end
		table.sort(regions)
		if directoryRegion == nil then
			-- start where the player is (the Tavern's own people first)
			for _, region in regions do
				if PlaceInfo.kind() == "Tavern" and string.find(string.lower(region), "tavern", 1, true) then
					directoryRegion = region
				end
			end
			directoryRegion = directoryRegion or "*"
		end
		local chips = kit.canvas(if touch then 40 else 32)
		local chipLayout = Instance.new("UIListLayout")
		chipLayout.FillDirection = Enum.FillDirection.Horizontal
		chipLayout.Padding = UDim.new(0, 6)
		chipLayout.Parent = chips
		local function chip(label: string, value: string)
			local selected = directoryRegion == value
			local button = Ui.button(
				chips,
				if selected then `›  {label}` else label,
				UDim2.fromOffset(0, if touch then 36 else 28),
				function()
					directoryRegion = value
					render()
				end,
				if selected then Ui.Colors.Good else nil
			)
			button.AutomaticSize = Enum.AutomaticSize.X
			local pad = Instance.new("UIPadding")
			pad.PaddingLeft = UDim.new(0, 10)
			pad.PaddingRight = UDim.new(0, 10)
			pad.Parent = button
		end
		chip(Text.get("Ui.Directory.All"), "*")
		for _, region in regions do
			chip(DisplayNames.region(region), region)
		end
		local shown: { any } = {}
		for _, person in found do
			if directoryRegion == "*" or person.region == directoryRegion then
				table.insert(shown, person)
			end
		end
		kit.text(Text.format("Ui.Directory.Count", { shown = #shown, all = #rows }), true)
		local columns = if kit.width() >= 560 then 2 else 1
		local cellHeight = if touch then 96 else 84
		local grid = kit.canvas(math.ceil(#shown / columns) * (cellHeight + 6))
		local layout = Instance.new("UIGridLayout")
		layout.CellPadding = UDim2.fromOffset(6, 6)
		layout.CellSize = UDim2.new(1 / columns, -6, 0, cellHeight)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = grid
		for index, person in shown do
			local cell = Instance.new("Frame")
			cell.BackgroundColor3 = Ui.Colors.PanelLight
			cell.BorderSizePixel = 0
			cell.LayoutOrder = index
			cell.Parent = grid
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 6)
			corner.Parent = cell
			local pad = Instance.new("UIPadding")
			pad.PaddingLeft = UDim.new(0, 10)
			pad.PaddingRight = UDim.new(0, 10)
			pad.PaddingTop = UDim.new(0, 6)
			pad.Parent = cell
			local name = Ui.label(cell, person.name, UDim2.new(1, 0, 0, 18), UDim2.new(), 14)
			name.Font = Enum.Font.GothamBold
			name.TextXAlignment = Enum.TextXAlignment.Left
			name.TextTruncate = Enum.TextTruncate.AtEnd
			local function line(text: string, y: number, color: Color3?)
				local label = Ui.label(cell, text, UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, y), 12, color)
				label.TextXAlignment = Enum.TextXAlignment.Left
				label.TextTruncate = Enum.TextTruncate.AtEnd
			end
			line(person.role, 20, Ui.Colors.Muted)
			line(Text.format("Ui.Directory.Where", { site = person.site, hours = person.hours }), 38)
			if #person.services > 0 then
				line(table.concat(person.services, ", "), 56, Ui.Colors.Gold)
			end
		end
		if #shown == 0 then
			kit.empty(Text.get("Ui.Directory.None"))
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
		if ui048 then
			directoryGrid(s.rows, found)
			return
		end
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
			kit = if ui048 then kit else nil,
		}
	end
	-- 0.48 redesign: Journal › Quests as cards (Shared/Util/QuestText): what
	-- to do now, progress, who gives it and where, the reward when known
	local questsShown = 12
	local function questCards()
		local snapshot = snapshots.QuestSnapshot
		if not snapshot then
			kit.empty(Text.get("Ui.Quests.Loading"))
			return
		end
		local pins = SettingsController and SettingsController:Pins() or {}
		local maxPins = SettingsConfig.MaxPins
		kit.text(Text.format("Ui.Quests.How", { n = #pins, max = maxPins }), true)
		local active: { QuestText.Info }, open: { QuestText.Info } = {}, {}
		for _, info in QuestText.list(snapshot) do
			table.insert(if info.active then active else open, info)
		end
		local function card(info: QuestText.Info)
			local lines = { info.objective }
			if info.progress then
				table.insert(lines, info.progress)
			end
			table.insert(lines, Text.format("Ui.Quests.Where", { where = info.where }))
			if info.reward then
				table.insert(lines, Text.format("Ui.Contracts.Reward", { reward = info.reward }))
			end
			if info.context then
				table.insert(lines, info.context)
			end
			local pinned = table.find(pins, info.id) ~= nil
			kit.card({
				title = info.title,
				subtitle = if info.ready then Text.get("Ui.Quests.Ready") else nil,
				lines = lines,
				accent = if info.ready then Ui.Colors.Good elseif pinned then Ui.Colors.Gold else nil,
				actions = if info.active and SettingsController
					then {
						{
							text = Text.get(if pinned then "Ui.Quests.Unpin" else "Ui.Quests.Pin"),
							onClick = function()
								SettingsController:SetPin(info.id, not pinned)
								render()
							end,
						},
					}
					else nil,
			})
		end
		kit.heading(Text.format("Ui.Quests.Active", { n = #active }))
		if #active == 0 then
			kit.empty(Text.get("Ui.Quests.NoneActive"))
		end
		for _, info in active do
			card(info)
		end
		kit.heading(Text.format("Ui.Quests.Open", { n = #open }))
		if #open == 0 then
			kit.empty(Text.get("Ui.Quests.NoneOpen"))
		end
		for index, info in open do
			if index > questsShown then
				kit.row(
					Text.format("Ui.Quests.More", { n = #open - questsShown }),
					Text.get("Ui.Quests.ShowMore"),
					function()
						questsShown += 12
						render()
					end
				)
				break
			end
			card(info)
		end
	end
	sections.Quests = function()
		if ui048 then
			questCards()
		else
			MenuTabs.quests(ctx())
		end
	end
	-- 0.48 redesign: Journal › Goals = the Adventure Guide's recommendation and
	-- the pinned ambitions, as actionable cards (GuideController owns them)
	sections.Goals = function()
		if GuideController and GuideController.MenuGoals then
			GuideController:MenuGoals(kit)
		else
			kit.empty(Text.get("Ui.Menu048.GoalsLoading"))
		end
	end
	sections.Grimoire = function()
		MenuTabs.grimoire(ctx())
	end
	sections.Atlas = function()
		if ui048 then
			-- 0.48 redesign: where you can go, before what you have recorded
			kit.heading(Text.get("Ui.Atlas.Regions"))
			kit.text(Text.get("Ui.Atlas.RegionsHow"), true)
			local level = tonumber(LocalPlayer:GetAttribute("Level")) or 1
			for _, region in Regions.List do
				if not region.flag or FeatureFlags.isEnabled(region.flag) then
					local open = level >= region.minLevel
					kit.card({
						title = region.displayName,
						subtitle = Text.format("Ui.Atlas.Tier", { tier = region.tier }),
						lines = {
							if open
								then Text.get("Ui.Atlas.Open")
								else Text.format("Ui.Atlas.Locked", { level = region.minLevel }),
						},
						accent = if open then Ui.Colors.Good else nil,
					})
				end
			end
			kit.heading(Text.get("Ui.Atlas.Recorded"))
		end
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
		kit = function(): MenuKit.Kit
			return kit
		end,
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

	-- the inherited pages that make up a section, in order, that are live now
	local function liveParts(section: string): { string }
		local out: { string } = {}
		for _, part in UiRules.parts(section) do
			if MenuPages.get(part) then
				if MenuPages.ready(part) then
					table.insert(out, part)
				end
				continue
			end
			local need = needs[part]
			local ready = if part == "Goals"
				then GuideController ~= nil and GuideController:Available()
				else need == nil or snapshots[need] ~= nil
			if sections[part] and ready then
				table.insert(out, part)
			end
		end
		return out
	end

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
				if #liveParts(tab) > 0 then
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

	local function groupButton(
		parent: Instance,
		text: string,
		selected: boolean,
		color: Color3?,
		onClick: () -> (),
		order: number?
	)
		local button = Ui.button(
			parent,
			if selected then `> {text}` else text, -- non-colour cue for the selection (PX02-73)
			UDim2.fromOffset(0, if touch then 32 else 28),
			onClick,
			if selected then Ui.Colors.Good else color
		)
		button.AutomaticSize = Enum.AutomaticSize.X
		button.LayoutOrder = order or 0
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 8)
		pad.PaddingRight = UDim.new(0, 8)
		pad.Parent = button
	end

	local function railButton(text: string, selected: boolean, order: number, onClick: () -> ())
		local button = Ui.button(
			rail :: Frame,
			if selected then `›  {text}` else text, -- non-colour cue for the selection (PX02-73)
			UDim2.new(1, 0, 0, if touch then 44 else 38),
			onClick,
			if selected then Ui.Colors.Good else nil
		)
		button.LayoutOrder = order
		button.TextXAlignment = Enum.TextXAlignment.Left
		button.TextSize = 14
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 10)
		pad.Parent = button
	end

	local function renderGrouped()
		saveScroll()
		Ui.clearRows(list)
		kit = MenuKit.new(list, touch)
		local holders: { Instance } = {}
		if rail then
			table.insert(holders, rail)
		end
		if subTabs then
			table.insert(holders, subTabs)
		end
		for _, frame in holders do
			for _, child in frame:GetChildren() do
				if child:IsA("GuiButton") then
					child:Destroy()
				end
			end
		end
		local live = available()
		if not live[current] then
			local landing = MenuGroups048.Landing.section
			current = if live[landing] then landing else "Settings"
		end
		local views = UiRules.groups(live)
		local groupId = UiRules.groupOf(current) or "Settings"
		for index, view in views do
			railButton(Text.get(`Ui.Menu048.Group.{view.id}`), view.id == groupId, index, function()
				local entry = UiRules.entryFor(nav, view)
				if entry and UiRules.isAction(entry) then
					runAction(entry)
				elseif entry then
					selectTab(entry)
					render()
				end
			end)
		end
		if title then
			local groupName = Text.get(`Ui.Menu048.Group.{groupId}`)
			local sectionName = Text.get(`Ui.Menu048.Tab.{current}`)
			-- "Settings › Settings" says nothing twice: one name when they match
			title.Text = if groupName == sectionName
				then groupName
				else Text.format("Ui.Menu048.Where", { group = groupName, section = sectionName })
		end
		for _, view in views do
			if view.id == groupId then
				local onlyOne = #view.entries == 1
				for index, entry in view.entries do
					local action = UiRules.isAction(entry)
					if not (onlyOne and not action) then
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
							end,
							index
						)
					end
				end
			end
		end
		-- PX06-27: a hub-only section on an expedition says why instead of vanishing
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
						end,
						50
					)
				end
			end
		end
		if unavailableNote then
			kit.text(Text.format("Ui.Menu048.HubOnly", { name = unavailableNote }), true)
			unavailableNote = nil
		end
		local parts = liveParts(current)
		for _, part in parts do
			if #parts > 1 then
				heading(Text.get(`Ui.Menu048.Part.{part}`))
			end
			local page = MenuPages.get(part)
			if page then
				page.draw(kit)
			else
				sections[part]()
			end
		end
		renderedTab = current
		local saved = nav.scroll[current]
		task.defer(function()
			list.CanvasPosition =
				Vector2.new(0, UiRules.restoreScroll(saved, list.AbsoluteCanvasSize.Y, list.AbsoluteWindowSize.Y))
		end)
	end

	-- a rail / tab label without its selection marker ("›  Character" -> "Character");
	-- "›" is three bytes, so it cannot sit in a pattern character class
	local function plainLabel(text: string): string
		local out = string.gsub(string.gsub(text, "^›%s+", ""), "^>%s+", "")
		return out
	end
	-- the last keyboard / gamepad selection inside the book (strip name + label)
	local lastSelection: { holder: string, label: string }? = nil
	if ui048 then
		local GuiService = game:GetService("GuiService")
		GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
			local selected = GuiService.SelectedObject
			if selected and selected:IsA("TextButton") and selected:IsDescendantOf(panel) and selected.Parent then
				lastSelection = {
					holder = (selected.Parent :: Instance).Name,
					label = plainLabel(selected.Text),
				}
			end
		end)
	end
	render = function()
		if ui048 then
			-- a snapshot redraws the page; keyboard / gamepad selection would
			-- point at a destroyed button, so re-select its replacement (same
			-- strip, same label)
			local GuiService = game:GetService("GuiService")
			local selected = GuiService.SelectedObject
			-- the button may already be gone (a click redraws first): fall back
			-- to the last selection seen inside the book
			local holder: string?, label: string? = nil, nil
			if selected and selected:IsDescendantOf(panel) and selected:IsA("TextButton") then
				holder = (selected.Parent :: Instance).Name
				label = plainLabel(selected.Text)
			elseif selected and selected.Parent == nil and lastSelection then
				holder, label = lastSelection.holder, lastSelection.label
			end
			renderGrouped()
			local now = GuiService.SelectedObject
			if holder and label and (now == nil or now.Parent == nil or not now:IsDescendantOf(panel)) then
				for _, child in panel:GetDescendants() do
					if
						child:IsA("TextButton")
						and (child.Parent :: Instance).Name == holder
						and plainLabel(child.Text) == label
					then
						GuiService.SelectedObject = child
						break
					end
				end
			end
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
		if remote == "InventorySnapshot" and InventoryController then
			-- sent once at load, often before the menu listens: InventoryController keeps it
			snapshots.InventorySnapshot = InventoryController:Get()
		end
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
	-- the mastery snapshot is sent at load, before this listens: ask once
	Net.get("RequestMasterySnapshot"):FireServer()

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

	local function openPanel()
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
	toggleMenu = function()
		if panel.Visible then
			hidePanel()
			return
		end
		openPanel()
	end
	toggle.MouseButton1Click:Connect(toggleMenu :: () -> ())

	-- 0.48 redesign: any controller can send the player to a page of the book
	-- (Guide, ambitions, notices, the HUD dock): Util/Nav.open(destination, section)
	Nav.setCloser(function()
		if panel.Visible then
			hidePanel()
		end
	end)
	-- the Goals page follows the Guide (a new snapshot or catalogue)
	if GuideController and GuideController.OnChanged then
		GuideController:OnChanged(function()
			if panel.Visible and current == "Goals" then
				render()
			end
		end)
	end
	MenuPages.setListener(function(id: string)
		if ui048 and panel.Visible and (current == id or table.find(UiRules.parts(current), id) ~= nil) then
			render()
		end
	end)
	Nav.setHandler(function(destination: string, section: string?)
		if not ui048 then
			if not panel.Visible then
				openPanel()
			end
			return
		end
		local live = available()
		local target: string? = if section and live[section] then section else nil
		if section and not target then
			for _, group in MenuGroups048.Groups do
				for _, tab in group.tabs do
					if live[tab] and table.find(UiRules.parts(tab), section) then
						target = tab
					end
				end
			end
		end
		if not target then
			for _, view in UiRules.groups(live) do
				if view.id == destination then
					target = UiRules.entryFor(nav, view)
				end
			end
		end
		if target and not UiRules.isAction(target) then
			selectTab(target)
		end
		if panel.Visible then
			render()
		else
			openPanel()
		end
	end)

	-- 0.48 redesign: the HUD dock, one tap to the four most used destinations
	-- (the Menu button under it opens the book where you left it)
	if ui048 then
		local dock = Instance.new("Frame")
		dock.Name = "Dock"
		dock.BackgroundTransparency = 1
		dock.AnchorPoint = Vector2.new(0, 1)
		dock.Position = UDim2.new(0, 10, 1, -46)
		dock.Size = UDim2.fromOffset(if touch then 110 else 96, 0)
		dock.AutomaticSize = Enum.AutomaticSize.Y
		dock.Parent = gui
		local dockLayout = Instance.new("UIListLayout")
		dockLayout.Padding = UDim.new(0, 4)
		dockLayout.SortOrder = Enum.SortOrder.LayoutOrder
		dockLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
		dockLayout.Parent = dock
		for index, destination in { "Journal", "Character", "Items", "Spells" } do
			local button = Ui.button(
				dock,
				Text.get(`Ui.Dock.{destination}`),
				UDim2.new(1, 0, 0, if touch then 36 else 28),
				function()
					if panel.Visible and UiRules.groupOf(current) == destination then
						hidePanel()
					else
						Nav.open(destination)
					end
				end
			)
			button.Name = `Dock{destination}`
			button.LayoutOrder = index
		end
		-- context: the dock steps back in a fight (6 s after you were hurt) and
		-- while a station or NPC window is the one modal; the Menu button stays
		local hurtUntil = 0
		local function refreshDock()
			local other = Modal.current()
			dock.Visible = os.clock() >= hurtUntil and (other == nil or other == "Menu")
		end
		local function watch(character: Model)
			local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
			if not humanoid then
				return
			end
			local last = humanoid.Health
			humanoid.HealthChanged:Connect(function(health)
				if health < last then
					hurtUntil = os.clock() + 6
					refreshDock()
					task.delay(6.1, refreshDock)
				end
				last = health
			end)
		end
		if LocalPlayer.Character then
			task.spawn(watch, LocalPlayer.Character)
		end
		LocalPlayer.CharacterAdded:Connect(watch)
		Modal.onChanged(refreshDock)
		toggle.Text = Text.get("Ui.Dock.Menu")
		toggle.Size = UDim2.fromOffset(if touch then 110 else 96, if touch then 36 else 30)
		toggle.Position = UDim2.new(0, 10, 1, if touch then -44 else -40)
	end
end

return MenuController
