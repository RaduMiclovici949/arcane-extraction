--!strict
-- Lineage reveal + the free first Path choice (Update 0.3 WP2). Functional
-- placeholder UI (final presentation is 0.5). Display + intent only:
-- IdentityService rolls, saves and decides. Gated by the server's facts, not
-- by reading the flag here: "Lineage" is only ever set while the server's
-- Identities flag is on, so with it off this never shows.
--
-- Shows once the server sets the "Lineage" attribute (after the roll is
-- saved). Until "PathChosen" is true it offers the 12 Paths, recommended
-- one first; clicking sends RequestChoosePath.
-- 0.48 WP08 (Ui048, PX04-41 / 42): the reveal leads with who you are (the
-- lineage's look and lore) and each Path says how it plays before its
-- numbers (Shared/Util/UiRules over Config/IdentityLore047); the list
-- scrolls so it fits a phone. Flag off: unchanged.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Lineages = require(Shared.Config.Lineages)
local Text = require(Shared.Util.Text)
local Paths = require(Shared.Config.Paths)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local UiRules = require(Shared.Util.UiRules)
local IdentityLore047 = require(Shared.Config.IdentityLore047)
local StatCaps = require(Shared.Config.StatCaps)
local StatNames = require(Shared.Util.StatNames)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local Modal = require(script.Parent.Parent.Parent.Util.Modal)

local LocalPlayer = Players.LocalPlayer

local IdentityController = {}

local RequestChoosePath = Net.get("RequestChoosePath")

local function bonus(path: Paths.PathDef): string
	-- readable names, never a raw stat key (0.48 final corrections)
	local stat = if path.primary.element then StatCaps.ElementStat[path.primary.element] else path.primary.stat
	local primary = if stat then StatNames.label(stat) else tostring(path.primary.element)
	return `{primary} +{math.floor(path.primary.level1 * 100 + 0.5)}%`
end

local function describe(path: Paths.PathDef): string
	return `{path.id}  ({bonus(path)})`
end

function IdentityController:Start()
	local gui = Ui.screen("Identity", 8)
	local panel = Ui.panel(gui, UDim2.fromOffset(330, 420), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	panel.Visible = false
	local title = Ui.label(panel, "", UDim2.new(1, -20, 0, 48), UDim2.fromOffset(10, 8), 16)
	title.TextWrapped = true
	local ui048 = FeatureFlags.isEnabled("Ui048")
	local list: GuiObject
	if ui048 then
		panel.Size = UDim2.fromOffset(380, 460)
		Ui.fit(panel, Vector2.new(380, 460))
		title.Size = UDim2.new(1, -20, 0, 0)
		title.AutomaticSize = Enum.AutomaticSize.Y
		list = Ui.list(panel, UDim2.new(1, -20, 1, -150), UDim2.fromOffset(10, 140))
		-- the list starts right under the lineage text, however long it is
		-- (a fixed offset left a blank band or overlapped the text)
		local function placeList()
			local top = title.Position.Y.Offset + title.AbsoluteSize.Y + 8
			list.Position = UDim2.fromOffset(10, top)
			list.Size = UDim2.new(1, -20, 1, -(top + 10))
		end
		title:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeList)
		placeList()
	else
		local frame = Instance.new("Frame")
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.new(1, -20, 1, -70)
		frame.Position = UDim2.fromOffset(10, 62)
		frame.Parent = panel
		local layout = Instance.new("UIListLayout")
		layout.Padding = UDim.new(0, 4)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = frame
		list = frame
	end

	local function refresh()
		local lineageId = LocalPlayer:GetAttribute("Lineage")
		local chosen = LocalPlayer:GetAttribute("PathChosen") == true
		-- 0.48 WP01 (PX01-01/03): no Path choice before the first combat; the
		-- "Prologue" attribute is set only while the protected opening runs
		-- ED-0.48-07 order: bell, then the optional Ward lesson, then the Path
		-- card; the chooser waits while the Ward step is up (Prologue048 only:
		-- the Ward step exists only there), so it never covers the Keep card
		local wardStep = LocalPlayer:GetAttribute("TutorialStep") == "Ward"
		-- 0.48 WP08 (B04 bench): one modal at a time. The pending Path card
		-- steps aside while the menu or a station window is open and returns
		-- when it closes (the choice is still owed)
		local covered = ui048 and Modal.current() ~= nil
		if
			typeof(lineageId) ~= "string"
			or chosen
			or LocalPlayer:GetAttribute("Prologue") ~= nil
			or wardStep
			or covered
		then
			panel.Visible = false
			return
		end
		local lineage = Lineages.ById[lineageId]
		local recommended = LocalPlayer:GetAttribute("PathRecommended")
		title.Text = Text.format("Ui.Identity.YouAreChooseYour", {
			displayName = if lineage then lineage.displayName else lineageId,
			family = if lineage then lineage.family else "?",
		})
		for _, child in list:GetChildren() do
			if child:IsA("GuiButton") then
				child:Destroy()
			end
		end
		if ui048 then
			-- who you are before any number: look and lore under the name
			local lines = UiRules.identityLines(lineageId, nil)
			local parts = { title.Text }
			for index, line in lines do
				if index > 1 and line.key ~= "Ui.Identity048.NoPath" then
					table.insert(parts, Text.format(line.key, line.args))
				end
			end
			title.Text = table.concat(parts, "\n")
			title.TextSize = 13
		end
		for index, path in Paths.List do
			local isRecommended = path.id == recommended
			local label = describe(path)
			local lore = IdentityLore047.Paths[path.id]
			local style = if ui048 and lore then UiRules.playstyle(lore.use) else nil
			if style then
				label =
					Text.format("Ui.Identity048.PathChoice", { path = path.id, style = style, numbers = bonus(path) })
			end
			local button = Ui.button(
				list,
				if isRecommended then Text.format("Ui.Identity.Recommended", { describe = label }) else label,
				UDim2.new(1, -8, 0, if style then 44 else 24),
				function()
					RequestChoosePath:FireServer(path.id)
				end,
				if isRecommended then Color3.fromRGB(70, 120, 70) else nil
			)
			button.LayoutOrder = if isRecommended then 0 else index
			if style then
				button.TextWrapped = true
				button.TextXAlignment = Enum.TextXAlignment.Left
				-- grow with the text: long Path lines wrapped past 44 px and were clipped
				button.AutomaticSize = Enum.AutomaticSize.Y
				local pad0 = Instance.new("UIPadding")
				pad0.PaddingTop = UDim.new(0, 6)
				pad0.PaddingBottom = UDim.new(0, 6)
				pad0.Parent = button
				local pad = Instance.new("UIPadding")
				pad.PaddingLeft = UDim.new(0, 6)
				pad.PaddingRight = UDim.new(0, 6)
				pad.Parent = button
			end
		end
		panel.Visible = true
	end

	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	LocalPlayer:GetAttributeChangedSignal("Lineage"):Connect(refresh)
	LocalPlayer:GetAttributeChangedSignal("PathChosen"):Connect(refresh)
	LocalPlayer:GetAttributeChangedSignal("Prologue"):Connect(refresh)
	LocalPlayer:GetAttributeChangedSignal("TutorialStep"):Connect(refresh)
	if ui048 then
		local wasCovered = false
		Modal.onChanged(function()
			local covered = Modal.current() ~= nil
			if covered ~= wasCovered then
				wasCovered = covered
				refresh()
			end
		end)
	end
	refresh()
end

return IdentityController
