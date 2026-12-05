--!strict
-- 0.48 founder amendment (Entry048): Character Selection inside the main
-- menu (MainMenuController builds it into its content area). Display +
-- intent only. A slot list and a rotatable viewport of the player's avatar
-- (Util/LineageViewport) with the character's lineage, school, Path, level
-- and a progression summary (EntrySnapshot, IdentityService). Only one
-- persistent character works: the other slots (Config/Identity
-- CharacterSlots) are shown and marked as arriving in a later update. No
-- deletion, no slot purchase, no second save (0.6).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Lineages = require(Shared.Config.Lineages)
local Text = require(Shared.Util.Text)
local EntryRules = require(Shared.Util.EntryRules)
local IdentityPreview = require(Shared.Util.IdentityPreview)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local LineageViewport = require(Util.LineageViewport)

local CharacterSelectController = {}

local LocalPlayer = Players.LocalPlayer

function CharacterSelectController:Init(_registry) end

function CharacterSelectController:Start() end

local function heading(parent: Instance, text: string, y: number): TextLabel
	local l = Ui.label(parent, text, UDim2.new(1, -24, 0, 26), UDim2.fromOffset(12, y), 18, Ui.Colors.Gold)
	l.Font = Enum.Font.GothamBold
	return l
end

-- Builds the screen into `area`. ctx: MainMenuController.Context.
function CharacterSelectController:Build(area: Frame, ctx: any)
	local touch = ctx.touch == true
	local root = Ui.panel(area, UDim2.fromScale(1, 1), UDim2.new(), nil)
	root.Name = "CharacterSelect"
	heading(root, Text.get("Ui.Entry.Char.Title"), 10)

	-- slots on the left
	local listWidth = if touch then 190 else 240
	local slots = Instance.new("Frame")
	slots.Name = "Slots"
	slots.BackgroundTransparency = 1
	slots.Position = UDim2.fromOffset(12, 44)
	slots.Size = UDim2.new(0, listWidth, 1, -104)
	slots.Parent = root
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = slots

	local total, usable = EntryRules.characterSlots()
	local firstSlot: TextButton? = nil
	for index = 1, total do
		local open = index <= usable
		local slot = Ui.button(
			slots,
			"",
			UDim2.new(1, 0, 0, 64),
			function() end,
			if open then Ui.Colors.PanelLight else Color3.fromRGB(28, 28, 40)
		)
		slot.LayoutOrder = index
		slot.AutoButtonColor = open
		slot.TextXAlignment = Enum.TextXAlignment.Left
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 10)
		pad.Parent = slot
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = if open then Ui.Colors.Gold else Ui.Colors.Muted
		stroke.Thickness = if open then 2 else 1
		stroke.Parent = slot
		if open then
			firstSlot = slot
		else
			slot.TextColor3 = Ui.Colors.Muted
			slot.TextWrapped = true
			slot.Text = Text.format("Ui.Entry.Char.LockedSlot", { n = index })
		end
	end

	-- the selected character on the right
	local right = Instance.new("Frame")
	right.Name = "Details"
	right.BackgroundTransparency = 1
	right.Position = UDim2.fromOffset(listWidth + 24, 44)
	right.Size = UDim2.new(1, -(listWidth + 36), 1, -104)
	right.Parent = root
	local viewWidth = if touch then 170 else 240
	local view =
		LineageViewport.new(right, UDim2.new(0, viewWidth, 1, 0), UDim2.new(), { controls = true, spin = true })
	view.showAvatar(LocalPlayer)
	local info = Ui.list(right, UDim2.new(1, -(viewWidth + 12), 1, 0), UDim2.fromOffset(viewWidth + 12, 0))
	info.Name = "Info"

	local function line(text: string, color: Color3?, size: number?)
		local l = Ui.label(info, text, UDim2.new(1, -10, 0, 0), nil, size or 14, color)
		l.AutomaticSize = Enum.AutomaticSize.Y
		return l
	end

	local note = Ui.label(
		root,
		Text.get("Ui.Entry.Char.OneCharacter"),
		UDim2.new(1, -370, 0, 40),
		UDim2.new(0, 12, 1, -52),
		12,
		Ui.Colors.Muted
	)
	note.TextYAlignment = Enum.TextYAlignment.Center

	local actions = Instance.new("Frame")
	actions.BackgroundTransparency = 1
	actions.AnchorPoint = Vector2.new(1, 1)
	actions.Position = UDim2.new(1, -12, 1, -10)
	actions.Size = UDim2.fromOffset(330, 40)
	actions.Parent = root
	local actionLayout = Instance.new("UIListLayout")
	actionLayout.FillDirection = Enum.FillDirection.Horizontal
	actionLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	actionLayout.Padding = UDim.new(0, 8)
	actionLayout.Parent = actions
	Ui.button(actions, Text.get("Ui.Entry.Back"), UDim2.fromOffset(110, 40), function()
		ctx.back()
	end)
	local play = Ui.button(actions, Text.get("Ui.Entry.Menu.Play"), UDim2.fromOffset(160, 40), function()
		ctx.continue()
	end, Color3.fromRGB(70, 120, 80))
	play.TextSize = 16

	local function render()
		Ui.clearRows(info)
		local s = ctx.snapshot()
		local stage = LocalPlayer:GetAttribute("Creation")
		play.Text = Text.get(if stage == "Done" then "Ui.Entry.Menu.Play" else "Ui.Entry.Menu.Create")
		if firstSlot then
			local level = if s then s.level else 1
			firstSlot.Text = Text.format("Ui.Entry.Char.Slot", { name = LocalPlayer.DisplayName, level = level })
		end
		line(LocalPlayer.DisplayName, Ui.Colors.Gold, 18).Font = Enum.Font.GothamBold
		if not s then
			line(Text.get("Ui.Entry.Menu.Loading"), Ui.Colors.Muted)
			return
		end
		local lineage = if s.lineage then Lineages.ById[s.lineage] else nil
		if lineage then
			line(
				Text.format("Ui.Entry.Char.Lineage", { title = IdentityPreview.title(lineage.id) }),
				Ui.rarityColor(lineage.rarity)
			)
			line(
				Text.format("Ui.IdentityPreview.Gives", { list = IdentityPreview.describe(lineage.id) }),
				Ui.Colors.Muted,
				12
			)
		else
			line(Text.get("Ui.Entry.Char.LineageSealed"), Ui.Colors.Muted)
		end
		line(
			if s.school ~= nil and s.school ~= ""
				then Text.format("Ui.Entry.Char.School", { school = s.school })
				else Text.get("Ui.Entry.Char.NoSchool")
		)
		line(
			if s.path ~= nil and s.path ~= ""
				then Text.format("Ui.Entry.Char.Path", { path = s.path, level = s.pathLevel or 1 })
				else Text.get("Ui.Entry.Char.NoPath")
		)
		line(Text.format("Ui.Entry.Char.Level", { level = s.level or 1 }))
		line(Text.get("Ui.Entry.Char.Progress"), Ui.Colors.Gold, 15).Font = Enum.Font.GothamBold
		line(Text.format("Ui.Entry.Char.Runs", { n = s.runs or 0 }))
		line(Text.format("Ui.Entry.Char.Rank", { n = s.rank or 0 }))
		line(Text.format("Ui.Entry.Char.Gold", { n = s.gold or 0 }))
		line(Text.format("Ui.Entry.Char.LineageSlots", { used = s.lineages or 0, total = s.lineageSlots or 3 }))
		if stage ~= "Done" then
			line(
				Text.get(if stage == "School" then "Ui.Entry.Menu.NextSchool" else "Ui.Entry.Menu.NextAwaken"),
				Ui.Colors.Info
			)
		end
	end
	render()
	local disconnect = ctx.onSnapshot(function()
		render()
	end)
	root.Destroying:Connect(disconnect)
	ctx.request()
end

return CharacterSelectController
