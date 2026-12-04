--!strict
-- 0.47A School Archive (Tavern station "SchoolArchive"). Display + intent
-- only: the one-time School Starter choice (RequestSchoolStarter) and public
-- school study (RequestStudy). The server sends every entry with its status
-- (StudySnapshot); this window never decides who may study what.
-- FA-0.47-16: only while SpellLearning047 is on (off = no station is built
-- and this window never opens).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Items = require(Shared.Config.Items)
local SchoolConfig = require(Shared.Config.SchoolStudy)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local Stations = require(script.Parent.Parent.Parent.Util.Stations)

local SchoolArchiveController = {}

local STATION = "SchoolArchive"
local ROW_HEIGHT = 46

local function materials(entry: any): string
	local parts: { string } = {}
	for _, need in entry.valuables or {} do
		local template = Items[need.templateId]
		table.insert(parts, `{need.count}x {if template then template.displayName else need.templateId}`)
	end
	return if #parts > 0 then table.concat(parts, ", ") else Text.get("Ui.SchoolArchive.NoMaterials")
end

local function status(entry: any): string
	local reason = entry.reason
	if reason == "Learned" then
		return Text.get("Ui.SchoolArchive.Known")
	elseif reason == "HomeOnly" then
		return Text.get("Ui.SchoolArchive.HomeOnly")
	elseif reason == "Busy" then
		return Text.get("Ui.SchoolArchive.Busy")
	elseif reason == "School" then
		return Text.format("Ui.SchoolArchive.NeedSchool", { school = entry.school })
	elseif reason == "Level" then
		return Text.format("Ui.SchoolArchive.NeedLevel", { level = entry.level })
	elseif reason == "Proof" then
		return Text.format("Ui.SchoolArchive.NeedProof", { tier = entry.proof })
	end
	return ""
end

function SchoolArchiveController:Init(_registry) end

function SchoolArchiveController:Start()
	if not FeatureFlags.isEnabled("SpellLearning047") then
		return
	end
	local gui = Ui.screen("SchoolArchive", 6)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local stations = Stations.new(gui)
	local body = stations:window(STATION, Text.get("Ui.SchoolArchive.Title"), Vector2.new(580, 470))

	local header =
		Ui.label(body, Text.get("Ui.SchoolArchive.Loading"), UDim2.new(1, 0, 0, 40), UDim2.fromOffset(0, 0), 14)
	header.TextYAlignment = Enum.TextYAlignment.Top

	-- School row: the starter choice before joining, a filter afterwards.
	local schoolRow = Instance.new("Frame")
	schoolRow.BackgroundTransparency = 1
	schoolRow.Size = UDim2.new(1, 0, 0, 30)
	schoolRow.Position = UDim2.fromOffset(0, 42)
	schoolRow.Parent = body
	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.Padding = UDim.new(0, 4)
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.Parent = schoolRow

	local studyLine = Ui.label(body, "", UDim2.new(1, -120, 0, 30), UDim2.fromOffset(0, 78), 14)
	local collect = Ui.button(body, Text.get("Ui.SchoolArchive.Collect"), UDim2.fromOffset(110, 30), function()
		Net.get("RequestStudy"):FireServer("collect")
	end, Color3.fromRGB(80, 140, 90))
	collect.Position = UDim2.new(1, -110, 0, 78)
	collect.Name = "Collect"
	collect.Visible = false

	local list = Ui.list(body, UDim2.new(1, 0, 1, -116), UDim2.fromOffset(0, 116))
	list.Name = "Entries"

	local state: any = nil
	local receivedAt = 0
	local selected: string? = nil -- choice preview, or the list filter once joined

	local render: () -> ()

	local function schoolButtons()
		for _, child in schoolRow:GetChildren() do
			if child:IsA("GuiButton") then
				child:Destroy()
			end
		end
		local joined = state and state.starter ~= ""
		if joined then
			local all = Ui.button(schoolRow, Text.get("Ui.SchoolArchive.All"), UDim2.fromOffset(60, 28), function()
				selected = nil
				render()
			end, if selected == nil then Color3.fromRGB(110, 80, 160) else nil)
			all.LayoutOrder = 0
		end
		for index, school in SchoolConfig.Schools do
			local button = Ui.button(schoolRow, school.id, UDim2.fromOffset(if joined then 66 else 76, 28), function()
				selected = if joined and selected == school.id then nil else school.id
				render()
			end, if selected == school.id then Color3.fromRGB(110, 80, 160) else nil)
			button.Name = school.id
			button.LayoutOrder = index
		end
	end

	local function renderChoice()
		studyLine.Text = ""
		collect.Visible = false
		Ui.clearRows(list)
		local intro = Ui.label(list, Text.get("Ui.SchoolArchive.ChooseIntro"), UDim2.new(1, -8, 0, 64), nil, 14)
		intro.LayoutOrder = 1
		if not selected then
			local hint = Ui.label(list, Text.get("Ui.SchoolArchive.Pick"), UDim2.new(1, -8, 0, 24), nil, 14)
			hint.LayoutOrder = 2
			return
		end
		for _, school in SchoolConfig.Schools do
			if school.id == selected then
				local blurb = Ui.label(list, Text.get(school.blurb), UDim2.new(1, -8, 0, 40), nil, 15)
				blurb.LayoutOrder = 2
				local starter = Items[`Spell_{school.starter}`]
				local first = Ui.label(
					list,
					Text.format(
						"Ui.SchoolArchive.FirstSpell",
						{ spell = if starter then starter.displayName else school.starter }
					),
					UDim2.new(1, -8, 0, 24),
					nil,
					14
				)
				first.LayoutOrder = 3
				local join = Ui.button(
					list,
					Text.format("Ui.SchoolArchive.Join", { school = school.id }),
					UDim2.fromOffset(240, 40),
					function()
						Net.get("RequestSchoolStarter"):FireServer(school.id)
					end,
					Color3.fromRGB(110, 80, 160)
				)
				join.Name = "Join"
				join.LayoutOrder = 4
			end
		end
	end

	local function renderStudy()
		local active = state.active
		if active then
			local left = math.max(0, (active.remaining or 0) - (os.clock() - receivedAt))
			studyLine.Text = if left <= 0
				then Text.format("Ui.SchoolArchive.StudyDone", { name = active.name })
				else Text.format(
					"Ui.SchoolArchive.Studying",
					{ name = active.name, time = Ui.formatDuration(left) }
				)
			collect.Visible = left <= 0
		else
			studyLine.Text = Text.get("Ui.SchoolArchive.Idle")
			collect.Visible = false
		end
		Ui.clearRows(list)
		for index, entry in state.entries do
			if selected == nil or entry.school == selected then
				local row = Instance.new("Frame")
				row.Name = entry.spellId
				row.Size = UDim2.new(1, -8, 0, ROW_HEIGHT)
				row.BackgroundColor3 = Ui.Colors.PanelLight
				row.BackgroundTransparency = 0.4
				row.BorderSizePixel = 0
				row.LayoutOrder = index
				row.Parent = list
				Ui.label(
					row,
					Text.format("Ui.SchoolArchive.Row", { school = entry.school, tier = entry.tier, name = entry.name }),
					UDim2.new(1, -130, 0, 20),
					UDim2.fromOffset(8, 3),
					14
				)
				local cost = Ui.label(
					row,
					Text.format(
						"Ui.SchoolArchive.Cost",
						{ gold = entry.gold, time = Ui.formatDuration(entry.seconds), materials = materials(entry) }
					),
					UDim2.new(1, -130, 0, 20),
					UDim2.fromOffset(8, 23),
					12,
					Ui.Colors.Muted
				)
				cost.TextTruncate = Enum.TextTruncate.AtEnd
				if entry.reason == nil then
					local study = Ui.button(
						row,
						Text.get("Ui.SchoolArchive.Study"),
						UDim2.fromOffset(110, 34),
						function()
							Net.get("RequestStudy"):FireServer("start", entry.spellId)
						end,
						Color3.fromRGB(110, 80, 160)
					)
					study.Name = "Study"
					study.Position = UDim2.new(1, -116, 0, 6)
				else
					local why = Ui.label(row, status(entry), UDim2.fromOffset(120, 34), UDim2.new(1, -124, 0, 6), 12)
					why.TextXAlignment = Enum.TextXAlignment.Right
				end
			end
		end
	end

	render = function()
		if not state then
			return
		end
		local joined = state.starter ~= ""
		header.Text = Text.format("Ui.SchoolArchive.Status", {
			school = if joined then state.starter else Text.get("Ui.SchoolArchive.NoSchool"),
			level = state.level,
			proven = state.proven,
		})
		schoolButtons()
		if joined then
			renderStudy()
		else
			renderChoice()
		end
	end

	Net.get("StudySnapshot").OnClientEvent:Connect(function(snapshot: any)
		if state and state.starter == "" and snapshot.starter ~= "" then
			selected = nil -- just joined: show every school's lessons
		end
		state = snapshot
		receivedAt = os.clock()
		render()
	end)
	-- choosing a school answers with a SpellbookSnapshot; refresh the Archive
	Net.get("SpellbookSnapshot").OnClientEvent:Connect(function()
		if stations:isOpen(STATION) then
			Net.get("RequestStudy"):FireServer("view")
		end
	end)
	local frame = body.Parent :: Frame
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if frame.Visible then
			Net.get("RequestStudy"):FireServer("view")
		end
	end)
	-- countdown while open
	task.spawn(function()
		while true do
			task.wait(1)
			if state and state.active and state.starter ~= "" and stations:isOpen(STATION) then
				local left = (state.active.remaining or 0) - (os.clock() - receivedAt)
				studyLine.Text = if left <= 0
					then Text.format("Ui.SchoolArchive.StudyDone", { name = state.active.name })
					else Text.format(
						"Ui.SchoolArchive.Studying",
						{ name = state.active.name, time = Ui.formatDuration(left) }
					)
				collect.Visible = left <= 0
			end
		end
	end)
	stations:start()
end

return SchoolArchiveController
