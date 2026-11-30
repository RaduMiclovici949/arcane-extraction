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
--   Settings   : reduced motion (LocalPlayer attribute "ReducedMotion",
--                read by LootRevealController)
-- The 0.4 offline selectors (Codex qol_views: filter / sort of authorized
-- snapshots) plug into these lists at integration.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Items = require(Shared.Config.Items)
local Contracts = require(Shared.Config.Contracts)
local Housing = require(Shared.Config.Housing)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local MenuController = {}

local snapshots: { [string]: any } = {}

local function itemName(item: any): string
	local template = Items[item.id]
	local name = if template then template.displayName else item.id
	return if item.e then `{name} +{item.e}` else name
end

function MenuController:Start()
	local gui = Ui.screen("Menu", 9)
	local toggle = Ui.button(gui, "Menu", UDim2.fromOffset(70, 30), function() end)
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
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 4)
	tabLayout.Parent = tabs
	local list = Ui.list(panel, UDim2.new(1, -20, 1, -52), UDim2.fromOffset(10, 44))
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	local current = "Settings"
	local selectedChest = 1
	local render: () -> ()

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
		if buttonText and onClick then
			local button = Ui.button(frame, buttonText, UDim2.fromOffset(100, 24), onClick)
			button.Position = UDim2.new(1, -100, 0, 1)
		end
	end

	local sections: { [string]: () -> () } = {}
	sections.Contracts = function()
		local s = snapshots.ContractSnapshot
		for _, category in { "Daily", "Weekly" } do
			row(`{category} board`, "Reroll", function()
				Net.get("RequestContractReroll"):FireServer(category)
			end)
			for _, id in s.boards[category] or {} do
				local t = Contracts.ById[id]
				row(`  {id}  (+{t and t.reward.gold or 0} gold)`, "Accept", function()
					Net.get("RequestContractAccept"):FireServer(id)
				end)
			end
		end
		row(`Active ({#s.active}/{s.max})`)
		for _, active in s.active do
			local t = Contracts.ById[active.Template]
			row(`  {active.Template}: {active.Progress}/{t and t.count or "?"}`)
		end
	end
	sections.Storage = function()
		local s = snapshots.StorageSnapshot
		row(`Soulbound Pouch ({#s.pouch}/{s.pouchSlots})`)
		for _, item in s.pouch do
			row(`  {itemName(item)}`, "Take out", function()
				Net.get("RequestPouch"):FireServer(item.uid, false)
			end)
		end
		row(`Eternal Vault ({#s.eternal}/{s.eternalSlots})`)
		for _, item in s.eternal do
			row(`  {itemName(item)}`, "To stash", function()
				Net.get("RequestEternal"):FireServer(item.uid, false)
			end)
		end
		local inventory = snapshots.InventorySnapshot
		for _, item in inventory and inventory.stash or {} do
			if not item.bound then
				row(`  stash: {itemName(item)}`, "To vault", function()
					Net.get("RequestEternal"):FireServer(item.uid, true)
				end)
			end
		end
		for index = 1, 3 do
			row(`Preset {index}`, "Save", function()
				Net.get("RequestPreset"):FireServer(index, "Save")
			end)
			row("", "Apply", function()
				Net.get("RequestPreset"):FireServer(index, "Apply")
			end)
		end
	end
	sections.Enhance = function()
		local inventory = snapshots.InventorySnapshot
		row("Enhance at the Tavern workbench (+1..+5)")
		for _, item in inventory and inventory.stash or {} do
			local template = Items[item.id]
			local kind = template and template.kind
			if (kind == "Wand" or kind == "Armor" or kind == "Trinket") and not item.bound then
				local nextLevel = (item.e or 0) + 1
				row(itemName(item), if nextLevel <= 5 then `To +{nextLevel}` else "Max", function()
					Net.get("RequestEnhance"):FireServer(item.uid)
				end)
			end
		end
	end
	sections.Ascension = function()
		local s = snapshots.AscensionPreview
		row("Ascension (preview first; confirming is permanent)", "Preview", function()
			Net.get("RequestAscension"):FireServer("Preview")
		end)
		if s then
			for key, value in s.preview.lose do
				row(`  lose: {key} {value}`)
			end
			row(`  keep: {table.concat(s.preview.keep, ", ")}`)
			if s.preview.blocked then
				row(`  blocked: {s.preview.blocked}`)
			else
				row(`  next rank: {s.preview.nextRank}`, "Confirm", function()
					Net.get("RequestAscension"):FireServer("Confirm", s.token)
				end)
			end
		end
	end
	sections.Journal = function()
		local s = snapshots.HistorySnapshot
		row("Daily reward", "Claim", function()
			Net.get("RequestLoginReward"):FireServer()
		end)
		row("Refresh journal", "Refresh", function()
			Net.get("RequestHistory"):FireServer()
		end)
		for _, category in { "Extractions", "Arrests", "Level" } do
			row(`Leaderboard: {category}`, "Show", function()
				Net.get("RequestLeaderboard"):FireServer(category)
			end)
		end
		local board = snapshots.LeaderboardSnapshot
		if board then
			for rank, entry in board.top do
				row(`  {board.category} #{rank}: user {entry.userId} - {entry.value}`)
			end
		end
		if not s then
			return
		end
		local rep = {}
		for kind, value in s.reputation do
			table.insert(rep, `{kind} {value}`)
		end
		row(`Reputation: {table.concat(rep, ", ")}`)
		local grimoire: { string } = {}
		for id, discovered in s.grimoire or {} do
			if discovered then
				local item = Items[id]
				table.insert(
					grimoire,
					if s.grimoireTitles then s.grimoireTitles[id] or id else if item then item.displayName else id
				)
			end
		end
		table.sort(grimoire)
		row(`Grimoire: {#grimoire} items discovered`)
		for _, name in grimoire do
			row(`  {name}`)
		end
		local atlas: { string } = {}
		for id, discovered in s.atlas or {} do
			if discovered then
				table.insert(atlas, if s.atlasTitles then s.atlasTitles[id] or id else id)
			end
		end
		table.sort(atlas)
		for _, name in atlas do
			row(`  Atlas: {name}`)
		end
		for id in s.achievements or {} do
			row(`  Achievement: {id}`)
		end
		for spellId, casts in s.mastery or {} do
			row(`  Mastery {spellId}: {casts} casts`)
		end
		for _, entry in s.history do
			row(`  {entry.Outcome} on {entry.MapId}: {entry.Items} items, {entry.Gold} gold`)
		end
	end
	sections.Home = function()
		local s = snapshots.PropertySnapshot
		row(`{s.property} in {s.neighborhood} - visits: {s.visits}`, "Toggle", function()
			Net.get("RequestVisitPrivacy"):FireServer(if s.visits == "Public" then "Private" else "Public")
		end)
		row(`Chests {#s.chests}/{s.spots}`)
		if #s.chests < s.spots then
			for index, size in Housing.ChestSizes do
				row(`{size} slots · {Housing.ChestPrices[index]} gold`, "Buy", function()
					Net.get("RequestBuyChest"):FireServer(index)
				end)
			end
		end
		if not s.chests[selectedChest] then
			selectedChest = 1
		end
		for index, chest in s.chests do
			local label = `Chest {index} ({#chest.Items}/{chest.Size})`
			if index == selectedChest then
				row(label .. " — Open")
			else
				row(label, "Open", function()
					selectedChest = index
					render()
				end)
			end
		end
		local chestIndex = selectedChest
		local chest = s.chests[chestIndex]
		if chest then
			for _, item in chest.Items do
				row(itemName(item), "To stash", function()
					Net.get("RequestChest"):FireServer(chestIndex, item.uid, false)
				end)
			end
			local inventory = snapshots.InventorySnapshot
			if #chest.Items < chest.Size then
				for _, item in inventory and inventory.stash or {} do
					row(`Stash: {itemName(item)}`, "To chest", function()
						Net.get("RequestChest"):FireServer(chestIndex, item.uid, true)
					end)
				end
			end
		end
		for _, other in Players:GetPlayers() do
			if other ~= LocalPlayer then
				row(`Visit {other.DisplayName}`, "Visit", function()
					Net.get("RequestVisit"):FireServer(other.UserId)
				end)
			end
		end
	end
	sections.Shop = function()
		row("MOCK shop (Studio only): no real money, nothing live")
		local Products = require(Shared.Config.Products)
		local Lineages = require(Shared.Config.Lineages)
		for _, product in Products.List do
			row(`{product.sku} ({product.kind}) - {product.displayPrice} (mock)`, "Mock buy", function()
				Net.get("RequestMockPurchase"):FireServer(product.sku)
			end)
			if product.kind == "Random" then
				local seen = {}
				for _, lineage in Lineages.List do
					if not seen[lineage.rarity] then
						seen[lineage.rarity] = true
						row(`    odds {lineage.rarity}: {lineage.premiumOdds}%`)
					end
				end
			end
		end
	end
	sections.Settings = function()
		local reduced = LocalPlayer:GetAttribute("ReducedMotion") == true
		row(`Reduced motion: {if reduced then "on" else "off"}`, "Toggle", function()
			LocalPlayer:SetAttribute("ReducedMotion", not reduced)
			render()
		end)
		row(`Input: {if UserInputService.TouchEnabled then "touch" else "keyboard + mouse"}`)
		local assist = LocalPlayer:GetAttribute("AimAssist") ~= false
		row(`Touch aim assist: {if assist then "on" else "off"}`, "Toggle", function()
			LocalPlayer:SetAttribute("AimAssist", not assist)
			render()
		end)
		local filling = LocalPlayer:GetAttribute("AutoFill") == true
		row(`Squad auto-fill: {if filling then "searching" else "off"}`, "Toggle", function()
			Net.get("RequestAutoFill"):FireServer(not filling)
		end)
	end

	local order = { "Journal", "Contracts", "Storage", "Home", "Enhance", "Ascension", "Shop", "Settings" }
	local needs = {
		Contracts = "ContractSnapshot",
		Storage = "StorageSnapshot",
		Enhance = "EnhanceReady",
		Journal = "RestedReady",
		Shop = "MockShop",
		Home = "PropertySnapshot",
		Ascension = nil,
		Settings = nil,
	}

	render = function()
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
		}
	do
		Net.get(remote).OnClientEvent:Connect(function(snapshot)
			snapshots[remote] = snapshot
			if remote == "AscensionPreview" then
				current = "Ascension"
			end
			if panel.Visible then
				render()
			end
		end)
	end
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

	toggle.MouseButton1Click:Connect(function()
		panel.Visible = not panel.Visible
		if panel.Visible then
			render()
		end
	end)
end

return MenuController
