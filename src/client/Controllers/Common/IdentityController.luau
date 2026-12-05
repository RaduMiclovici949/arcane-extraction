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

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Lineages = require(Shared.Config.Lineages)
local Text = require(Shared.Util.Text)
local Paths = require(Shared.Config.Paths)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local IdentityController = {}

local RequestChoosePath = Net.get("RequestChoosePath")

local function describe(path: Paths.PathDef): string
	local primary = path.primary.element or path.primary.stat
	return `{path.id}  ({primary} +{math.floor(path.primary.level1 * 100 + 0.5)}%)`
end

function IdentityController:Start()
	local gui = Ui.screen("Identity", 8)
	local panel = Ui.panel(gui, UDim2.fromOffset(330, 420), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	panel.Visible = false
	local title = Ui.label(panel, "", UDim2.new(1, -20, 0, 48), UDim2.fromOffset(10, 8), 16)
	title.TextWrapped = true
	local list = Instance.new("Frame")
	list.BackgroundTransparency = 1
	list.Size = UDim2.new(1, -20, 1, -70)
	list.Position = UDim2.fromOffset(10, 62)
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local function refresh()
		local lineageId = LocalPlayer:GetAttribute("Lineage")
		local chosen = LocalPlayer:GetAttribute("PathChosen") == true
		-- 0.48 WP01 (PX01-01/03): no Path choice before the first combat; the
		-- "Prologue" attribute is set only while the protected opening runs
		if typeof(lineageId) ~= "string" or chosen or LocalPlayer:GetAttribute("Prologue") ~= nil then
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
		for index, path in Paths.List do
			local isRecommended = path.id == recommended
			local button = Ui.button(
				list,
				if isRecommended
					then Text.format("Ui.Identity.Recommended", { describe = describe(path) })
					else describe(path),
				UDim2.new(1, 0, 0, 24),
				function()
					RequestChoosePath:FireServer(path.id)
				end,
				if isRecommended then Color3.fromRGB(70, 120, 70) else nil
			)
			button.LayoutOrder = if isRecommended then 0 else index
		end
		panel.Visible = true
	end

	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	LocalPlayer:GetAttributeChangedSignal("Lineage"):Connect(refresh)
	LocalPlayer:GetAttributeChangedSignal("PathChosen"):Connect(refresh)
	LocalPlayer:GetAttributeChangedSignal("Prologue"):Connect(refresh)
	refresh()
end

return IdentityController
