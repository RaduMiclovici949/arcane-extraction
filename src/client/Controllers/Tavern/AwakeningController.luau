--!strict
-- 0.48 founder amendment (Entry048): the Lineage Awakening Chamber inside
-- the main menu (MainMenuController builds it into its content area).
-- Display + intent only. The free initial roll is already decided and saved
-- on the server (IdentityService); the Awaken button only asks to see it
-- (RequestEntry "Awaken"), so pressing again, leaving or reconnecting shows
-- the same lineage and never rolls another.
-- The chamber shows: a rotatable 3D stage (Util/LineageViewport; drag or
-- the buttons), the exact chance of every rarity and every lineage
-- (Shared/Util/EntryRules over Config/Identity.InitialRollOdds), and all 49
-- lineages in a grid with a rarity filter; picking one previews its look,
-- benefits (Shared/Util/IdentityPreview), chance and lore. After the press:
-- the awakened lineage, then Continue (school selection or the game).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Lineages = require(Shared.Config.Lineages)
local Rarity = require(Shared.Config.Rarity)
local IdentityLore047 = require(Shared.Config.IdentityLore047)
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local EntryRules = require(Shared.Util.EntryRules)
local IdentityPreview = require(Shared.Util.IdentityPreview)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local LineageViewport = require(Util.LineageViewport)

local AwakeningController = {}

local LocalPlayer = Players.LocalPlayer

function AwakeningController:Init(_registry) end

function AwakeningController:Start() end

local function chanceText(percent: number): string
	local n = EntryRules.oneIn(percent)
	return if n
		then Text.format("Ui.Entry.Awaken.ChanceOneIn", { percent = EntryRules.formatPercent(percent), n = n })
		else EntryRules.formatPercent(percent)
end

function AwakeningController:Build(area: Frame, ctx: any)
	local touch = ctx.touch == true
	local root = Ui.panel(area, UDim2.fromScale(1, 1), UDim2.new(), nil)
	root.Name = "Awakening"
	local title = Ui.label(
		root,
		Text.get("Ui.Entry.Awaken.Title"),
		UDim2.new(1, -24, 0, 28),
		UDim2.fromOffset(12, 8),
		20,
		Ui.Colors.Gold
	)
	title.Font = Enum.Font.GothamBold
	local intro = Ui.label(
		root,
		Text.get("Ui.Entry.Awaken.Intro"),
		UDim2.new(1, -24, 0, 40),
		UDim2.fromOffset(12, 38),
		13,
		Ui.Colors.Text
	)
	intro.TextYAlignment = Enum.TextYAlignment.Top

	-- left: the stage and what is on it
	local leftWidth = if touch then 220 else 300
	local left = Instance.new("Frame")
	left.Name = "Stage"
	left.BackgroundTransparency = 1
	left.Position = UDim2.fromOffset(12, 84)
	left.Size = UDim2.new(0, leftWidth, 1, -140)
	left.Parent = root
	local view = LineageViewport.new(left, UDim2.fromScale(1, 0.55), UDim2.new(), { controls = true, spin = true })
	view.showMystery()
	local detail = Ui.list(left, UDim2.new(1, 0, 0.45, -8), UDim2.new(0, 0, 0.55, 8))
	detail.Name = "Detail"

	-- right: chances / all lineages
	local right = Instance.new("Frame")
	right.Name = "Browse"
	right.BackgroundTransparency = 1
	right.Position = UDim2.fromOffset(leftWidth + 24, 84)
	right.Size = UDim2.new(1, -(leftWidth + 36), 1, -140)
	right.Parent = root
	local tabs = Instance.new("Frame")
	tabs.BackgroundTransparency = 1
	tabs.Size = UDim2.new(1, 0, 0, 32)
	tabs.Parent = right
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.Parent = tabs
	local body = Instance.new("Frame")
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(0, 40)
	body.Size = UDim2.new(1, 0, 1, -40)
	body.Parent = right

	-- the action (Awaken / Continue)
	local action = Ui.button(
		root,
		Text.get("Ui.Entry.Awaken.Press"),
		UDim2.fromOffset(200, 44),
		function() end,
		Color3.fromRGB(110, 80, 170)
	)
	action.AnchorPoint = Vector2.new(1, 1)
	action.Position = UDim2.new(1, -12, 1, -10)
	action.TextSize = 17
	local backButton = Ui.button(root, Text.get("Ui.Entry.Back"), UDim2.fromOffset(110, 44), function()
		ctx.back()
	end)
	backButton.AnchorPoint = Vector2.new(1, 1)
	backButton.Position = UDim2.new(1, -222, 1, -10)
	local status = Ui.label(root, "", UDim2.new(1, -360, 0, 44), UDim2.new(0, 12, 1, -54), 13, Ui.Colors.Muted)
	status.TextYAlignment = Enum.TextYAlignment.Center

	local revealed: string? = nil
	local previewing: string? = nil
	local waiting = false

	local function line(text: string, color: Color3?, size: number?): TextLabel
		local l = Ui.label(detail, text, UDim2.new(1, -10, 0, 0), nil, size or 13, color)
		l.AutomaticSize = Enum.AutomaticSize.Y
		return l
	end

	local function showDetail(lineageId: string?)
		Ui.clearRows(detail)
		local lineage = if lineageId then Lineages.ById[lineageId] else nil
		if not lineage then
			line(Text.get("Ui.Entry.Awaken.Sealed"), Ui.Colors.Gold, 15).Font = Enum.Font.GothamBold
			line(Text.get("Ui.Entry.Awaken.SealedHow"), Ui.Colors.Muted)
			return
		end
		line(IdentityPreview.title(lineage.id), Ui.rarityColor(lineage.rarity), 15).Font = Enum.Font.GothamBold
		line(Text.format("Ui.IdentityPreview.Gives", { list = IdentityPreview.describe(lineage.id) }))
		line(
			Text.format("Ui.Entry.Awaken.Chance", { chance = chanceText(EntryRules.chance(lineage.id)) }),
			Ui.Colors.Info
		)
		local lore = IdentityLore047.Lineages[lineage.id]
		if lore then
			line(lore.lore, Ui.Colors.Muted, 12)
		end
	end

	local function preview(lineageId: string?)
		previewing = lineageId
		if lineageId then
			view.showLineage(lineageId)
		elseif revealed then
			view.showLineage(revealed)
		else
			view.showMystery()
		end
		showDetail(lineageId or revealed)
	end

	-- chances: every rarity and every lineage, exact
	local function showChances()
		for _, child in body:GetChildren() do
			child:Destroy()
		end
		local list = Ui.list(body, UDim2.fromScale(1, 1), UDim2.new())
		local head =
			Ui.label(list, Text.get("Ui.Entry.Awaken.ChancesHow"), UDim2.new(1, -10, 0, 0), nil, 14, Ui.Colors.Text)
		head.AutomaticSize = Enum.AutomaticSize.Y
		-- one card per rarity: chance in large type, a bar for its share, the names
		local top = 0
		for _, row in EntryRules.rows() do
			top = math.max(top, row.percent)
		end
		for _, row in EntryRules.rows() do
			local names = {}
			for _, id in row.ids do
				table.insert(names, Lineages.ById[id].displayName)
			end
			local color = Ui.rarityColor(row.rarity)
			local card = Instance.new("Frame")
			card.Name = `Chance{row.rarity}`
			card.BackgroundColor3 = Ui.Colors.PanelLight
			card.BorderSizePixel = 0
			card.Size = UDim2.new(1, -10, 0, 0)
			card.AutomaticSize = Enum.AutomaticSize.Y
			card.Parent = list
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 8)
			corner.Parent = card
			local pad = Instance.new("UIPadding")
			pad.PaddingLeft = UDim.new(0, 12)
			pad.PaddingRight = UDim.new(0, 12)
			pad.PaddingTop = UDim.new(0, 8)
			pad.PaddingBottom = UDim.new(0, 10)
			pad.Parent = card
			local layout = Instance.new("UIListLayout")
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.Padding = UDim.new(0, 4)
			layout.Parent = card
			local header = Ui.label(
				card,
				Text.format("Ui.Entry.Awaken.ChanceHead", {
					rarity = row.rarity,
					percent = EntryRules.formatPercent(row.percent),
					each = chanceText(row.each),
				}),
				UDim2.new(1, 0, 0, 22),
				nil,
				17,
				color
			)
			header.Font = Enum.Font.GothamBold
			header.LayoutOrder = 1
			local track = Instance.new("Frame")
			track.BackgroundColor3 = Ui.Colors.Panel
			track.BorderSizePixel = 0
			track.Size = UDim2.new(1, 0, 0, 6)
			track.LayoutOrder = 2
			track.Parent = card
			local fill = Instance.new("Frame")
			fill.BackgroundColor3 = color
			fill.BorderSizePixel = 0
			fill.Size = UDim2.fromScale(if top > 0 then row.percent / top else 0, 1)
			fill.Parent = track
			local namesLabel = Ui.label(card, table.concat(names, ", "), UDim2.fromScale(1, 0), nil, 14, Ui.Colors.Text)
			namesLabel.AutomaticSize = Enum.AutomaticSize.Y
			namesLabel.LayoutOrder = 3
		end
		local pending =
			Ui.label(list, Text.get("Ui.Entry.Awaken.OddsPending"), UDim2.new(1, -10, 0, 0), nil, 11, Ui.Colors.Muted)
		pending.AutomaticSize = Enum.AutomaticSize.Y
	end

	-- all 49 lineages, filtered by rarity
	local filter: string? = nil
	local showAll: () -> ()
	showAll = function()
		for _, child in body:GetChildren() do
			child:Destroy()
		end
		local filters = Instance.new("Frame")
		filters.BackgroundTransparency = 1
		filters.Size = UDim2.new(1, 0, 0, 28)
		filters.Parent = body
		local filterLayout = Instance.new("UIListLayout")
		filterLayout.FillDirection = Enum.FillDirection.Horizontal
		filterLayout.Padding = UDim.new(0, 4)
		filterLayout.Wraps = true
		filterLayout.Parent = filters
		local function filterButton(text: string, rarity: string?)
			local b = Ui.button(filters, text, UDim2.fromOffset(if touch then 62 else 74, 26), function()
				filter = rarity
				showAll()
			end, if filter == rarity then Ui.Colors.Gold else nil)
			b.TextSize = 11
			if filter == rarity then
				b.TextColor3 = Color3.new(0.1, 0.1, 0.1)
			elseif rarity then
				b.TextColor3 = Ui.rarityColor(rarity)
			end
		end
		filterButton(Text.get("Ui.Entry.Awaken.FilterAll"), nil)
		for _, rarity in Rarity.Order do
			filterButton(rarity, rarity)
		end
		local grid = Instance.new("ScrollingFrame")
		grid.BackgroundTransparency = 1
		grid.BorderSizePixel = 0
		grid.Position = UDim2.fromOffset(0, if touch then 66 else 36)
		grid.Size = UDim2.new(1, 0, 1, if touch then -66 else -36)
		grid.ScrollBarThickness = 6
		grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
		grid.CanvasSize = UDim2.new()
		grid.Parent = body
		local gridLayout = Instance.new("UIGridLayout")
		gridLayout.CellSize = UDim2.fromOffset(if touch then 104 else 124, 46)
		gridLayout.CellPadding = UDim2.fromOffset(6, 6)
		gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
		gridLayout.Parent = grid
		Ui.clipSelection(grid)
		for index, lineage in Lineages.List do
			if filter == nil or lineage.rarity == filter then
				local tile = Ui.button(
					grid,
					Text.format("Ui.Entry.Awaken.Tile", { name = lineage.displayName, family = lineage.family }),
					UDim2.fromOffset(120, 46),
					function()
						preview(lineage.id)
					end
				)
				tile.LayoutOrder = index
				tile.TextSize = 11
				tile.TextWrapped = true
				local stroke = Instance.new("UIStroke")
				stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				stroke.Color = Ui.rarityColor(lineage.rarity)
				stroke.Thickness = if previewing == lineage.id then 3 else 1
				stroke.Parent = tile
			end
		end
	end

	local function tab(key: string, show: () -> ())
		local b = Ui.button(tabs, Text.get(key), UDim2.fromOffset(if touch then 120 else 150, 30), show)
		b.TextSize = 13
	end
	tab("Ui.Entry.Awaken.TabChances", showChances)
	tab("Ui.Entry.Awaken.TabAll", showAll)
	tab("Ui.Entry.Awaken.TabMine", function()
		preview(nil)
	end)

	local function setRevealed(lineageId: string, ceremony: boolean)
		revealed = lineageId
		waiting = false
		preview(nil)
		local lineage = Lineages.ById[lineageId]
		title.Text = Text.format("Ui.Entry.Awaken.Result", { title = IdentityPreview.title(lineageId) })
		if lineage then
			title.TextColor3 = Ui.rarityColor(lineage.rarity)
		end
		intro.Text = Text.get(if ceremony then "Ui.Entry.Awaken.ResultIntro" else "Ui.Entry.Awaken.AlreadyAwake")
		action.Text = Text.get("Ui.Entry.Continue")
		action.BackgroundColor3 = Color3.fromRGB(70, 120, 80)
		status.Text = ""
	end

	action.Activated:Connect(function()
		if revealed then
			ctx.continue()
			return
		end
		if waiting then
			return
		end
		waiting = true
		action.Text = Text.get("Ui.Entry.Awaken.Pressing")
		status.Text = ""
		Net.get("RequestEntry"):FireServer("Awaken")
		task.delay(20, function()
			if waiting and root.Parent then
				waiting = false
				action.Text = Text.get("Ui.Entry.Awaken.Press")
				status.Text = Text.get("Ui.Entry.Awaken.TryAgain")
			end
		end)
	end)

	local function onSnapshot(s: any)
		if typeof(s) ~= "table" then
			return
		end
		if typeof(s.lineage) == "string" and Lineages.ById[s.lineage] then
			if revealed ~= s.lineage then
				setRevealed(s.lineage, s.awakened == true)
			end
		elseif waiting and s.stage == "Awaken" then
			-- the server could not confirm the saved roll yet (Notify says why)
			waiting = false
			action.Text = Text.get("Ui.Entry.Awaken.Press")
			status.Text = Text.get("Ui.Entry.Awaken.TryAgain")
		end
	end
	local disconnect = ctx.onSnapshot(onSnapshot)
	root.Destroying:Connect(disconnect)

	showDetail(nil)
	showChances()
	local current = ctx.snapshot()
	if current then
		onSnapshot(current)
	end
	if LocalPlayer:GetAttribute("Creation") ~= "Awaken" and typeof(LocalPlayer:GetAttribute("Lineage")) == "string" then
		setRevealed(LocalPlayer:GetAttribute("Lineage") :: string, false)
	end
	ctx.request()
end

return AwakeningController
