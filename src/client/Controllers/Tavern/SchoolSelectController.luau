--!strict
-- 0.48 founder amendment (Entry048): School Selection inside the main menu
-- (MainMenuController builds it into its content area), after the
-- Awakening Chamber. Display + intent only. The seven schools
-- (Config/SchoolStudy.Schools) in a grid; hovering (PC) or tapping (touch)
-- a school previews it: identity, playstyle, characteristics, its
-- representative spells (Config/Spells via Shared/Util/EntryRules) and the
-- demonstration area (Util/SchoolShowcase). Preview and Confirm are
-- separate actions, and Confirm asks once more (the choice is permanent).
-- Confirm sends the existing one-time RequestSchoolStarter(school)
-- (SpellbookService); the server then finishes the character's creation
-- (IdentityService, "Creation" = "Done") and the menu hands over to the
-- protected prologue. The text says plainly that a school is not a Path.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SchoolStudyConfig = require(Shared.Config.SchoolStudy)
local Spells = require(Shared.Config.Spells)
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local EntryRules = require(Shared.Util.EntryRules)
local DisplayNames = require(Shared.Util.DisplayNames)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local SchoolShowcase = require(Util.SchoolShowcase)

local SchoolSelectController = {}

local LocalPlayer = Players.LocalPlayer

function SchoolSelectController:Init(_registry) end

function SchoolSelectController:Start() end

local function schoolColor(starter: string): Color3
	local spell = (Spells :: any)[starter]
	return if spell and typeof(spell.color) == "Color3" then spell.color else Ui.Colors.PanelLight
end

function SchoolSelectController:Build(area: Frame, ctx: any)
	local touch = ctx.touch == true
	local root = Ui.panel(area, UDim2.fromScale(1, 1), UDim2.new(), nil)
	root.Name = "SchoolSelect"
	local title = Ui.label(
		root,
		Text.get("Ui.Entry.School.Title"),
		UDim2.new(1, -24, 0, 28),
		UDim2.fromOffset(12, 8),
		20,
		Ui.Colors.Gold
	)
	title.Font = Enum.Font.GothamBold
	local intro = Ui.label(
		root,
		Text.get("Ui.Entry.School.Intro"),
		UDim2.new(1, -24, 0, 40),
		UDim2.fromOffset(12, 38),
		13,
		Ui.Colors.Text
	)
	intro.TextYAlignment = Enum.TextYAlignment.Top

	-- the grid of schools (left)
	local gridWidth = if touch then 200 else 260
	local grid = Instance.new("Frame")
	grid.Name = "Schools"
	grid.BackgroundTransparency = 1
	grid.Position = UDim2.fromOffset(12, 86)
	grid.Size = UDim2.new(0, gridWidth, 1, -142)
	grid.Parent = root
	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.5, -4, 0, if touch then 52 else 58)
	gridLayout.CellPadding = UDim2.fromOffset(8, 8)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = grid

	-- the preview (right): showcase + text
	local right = Instance.new("Frame")
	right.Name = "Preview"
	right.BackgroundTransparency = 1
	right.Position = UDim2.fromOffset(gridWidth + 24, 86)
	right.Size = UDim2.new(1, -(gridWidth + 36), 1, -142)
	right.Parent = root
	local showcase = SchoolShowcase.new(right, UDim2.fromScale(1, 0.4), UDim2.new())
	local info = Ui.list(right, UDim2.new(1, 0, 0.6, -8), UDim2.new(0, 0, 0.4, 8))
	info.Name = "Info"

	-- actions
	local confirm = Ui.button(
		root,
		Text.get("Ui.Entry.School.PickFirst"),
		UDim2.fromOffset(240, 44),
		function() end,
		Color3.fromRGB(70, 120, 80)
	)
	confirm.AnchorPoint = Vector2.new(1, 1)
	confirm.Position = UDim2.new(1, -12, 1, -10)
	confirm.TextSize = 15
	local cancel = Ui.button(root, Text.get("Ui.Entry.School.NotYet"), UDim2.fromOffset(110, 44), function() end)
	cancel.AnchorPoint = Vector2.new(1, 1)
	cancel.Position = UDim2.new(1, -262, 1, -10)
	cancel.Visible = false
	local back = Ui.button(root, Text.get("Ui.Entry.Back"), UDim2.fromOffset(110, 44), function()
		ctx.back()
	end)
	back.AnchorPoint = Vector2.new(0, 1)
	back.Position = UDim2.new(0, 12, 1, -10)
	local status = Ui.label(root, "", UDim2.new(1, -520, 0, 44), UDim2.new(0, 134, 1, -54), 12, Ui.Colors.Muted)
	status.TextYAlignment = Enum.TextYAlignment.Center

	local selected: string? = nil
	local asking = false
	local sent = false
	local tiles: { [string]: TextButton } = {}

	local function line(text: string, color: Color3?, size: number?): TextLabel
		local l = Ui.label(info, text, UDim2.new(1, -10, 0, 0), nil, size or 13, color)
		l.AutomaticSize = Enum.AutomaticSize.Y
		return l
	end

	local function preview(schoolId: string)
		local school = nil
		for _, entry in SchoolStudyConfig.Schools do
			if entry.id == schoolId then
				school = entry
			end
		end
		if not school then
			return
		end
		showcase.show(schoolId)
		Ui.clearRows(info)
		line(Text.format("Ui.Entry.School.Name", { school = school.id }), schoolColor(school.starter), 17).Font =
			Enum.Font.GothamBold
		line(Text.get(school.blurb))
		line(Text.get(`Ui.Entry.School.{school.id}.Playstyle`), Ui.Colors.Info)
		line(Text.get(`Ui.Entry.School.{school.id}.Traits`), Ui.Colors.Muted)
		line(Text.get("Ui.Entry.School.Spells"), Ui.Colors.Gold, 14).Font = Enum.Font.GothamBold
		for index, spellId in EntryRules.schoolSpells(school.id, school.starter, Spells :: any) do
			local spell = (Spells :: any)[spellId]
			line(
				Text.format(if index == 1 then "Ui.Entry.School.StarterSpell" else "Ui.Entry.School.Spell", {
					name = DisplayNames.spell(spellId),
					what = if spell and spell.description then spell.description else "",
				}),
				nil,
				14
			)
		end
		line(Text.get("Ui.Entry.School.NotAPath"), Ui.Colors.Muted, 13)
	end

	local function refreshConfirm()
		cancel.Visible = asking
		if sent then
			confirm.Text = Text.get("Ui.Entry.School.Sending")
		elseif not selected then
			confirm.Text = Text.get("Ui.Entry.School.PickFirst")
		elseif asking then
			confirm.Text = Text.format("Ui.Entry.School.Sure", { school = selected })
		else
			confirm.Text = Text.format("Ui.Entry.School.Confirm", { school = selected })
		end
		for id, tile in tiles do
			local stroke = tile:FindFirstChild("Picked") :: UIStroke?
			if stroke then
				stroke.Enabled = id == selected
			end
		end
	end

	local function pick(schoolId: string)
		if sent then
			return
		end
		selected = schoolId
		asking = false
		preview(schoolId)
		refreshConfirm()
	end

	for index, school in SchoolStudyConfig.Schools do
		local tile = Ui.button(
			grid,
			Text.format("Ui.Entry.School.Tile", { school = school.id }),
			UDim2.fromOffset(100, 52),
			function()
				pick(school.id)
			end
		)
		tile.LayoutOrder = index
		tile.TextSize = 14
		local strip = Instance.new("Frame")
		strip.BackgroundColor3 = schoolColor(school.starter)
		strip.BorderSizePixel = 0
		strip.Size = UDim2.new(0, 6, 1, 0)
		strip.Parent = tile
		local picked = Instance.new("UIStroke")
		picked.Name = "Picked"
		picked.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		picked.Color = Ui.Colors.Gold
		picked.Thickness = 3
		picked.Enabled = false
		picked.Parent = tile
		-- PC: hovering previews without choosing
		tile.MouseEnter:Connect(function()
			if not sent then
				preview(school.id)
			end
		end)
		tile.MouseLeave:Connect(function()
			if selected and not sent then
				preview(selected)
			end
		end)
		-- keyboard / gamepad: moving the selection previews the same way
		tile.SelectionGained:Connect(function()
			if not sent then
				preview(school.id)
			end
		end)
		tiles[school.id] = tile
	end
	-- the panel opens on a preview (not a choice) so it is never empty
	if SchoolStudyConfig.Schools[1] then
		preview(SchoolStudyConfig.Schools[1].id)
	end

	cancel.Activated:Connect(function()
		asking = false
		refreshConfirm()
	end)
	confirm.Activated:Connect(function()
		if sent or not selected then
			return
		end
		if not asking then
			asking = true
			refreshConfirm()
			return
		end
		sent = true
		asking = false
		status.Text = ""
		refreshConfirm()
		Net.get("RequestSchoolStarter"):FireServer(selected)
		task.delay(12, function()
			if sent and root.Parent and LocalPlayer:GetAttribute("Creation") ~= "Done" then
				sent = false
				status.Text = Text.get("Ui.Entry.School.TryAgain")
				refreshConfirm()
			end
		end)
	end)

	-- the server finished the character's creation: on to the prologue
	local connection = LocalPlayer:GetAttributeChangedSignal("Creation"):Connect(function()
		if LocalPlayer:GetAttribute("Creation") == "Done" and root.Parent then
			ctx.continue()
		end
	end)
	root.Destroying:Connect(function()
		connection:Disconnect()
	end)

	line(Text.get("Ui.Entry.School.HowToPreview"), Ui.Colors.Muted)
	line(Text.get("Ui.Entry.School.NotAPath"), Ui.Colors.Muted, 12)
	refreshConfirm()
end

return SchoolSelectController
