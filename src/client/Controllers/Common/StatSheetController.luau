--!strict
-- 0.46 WP16 IP.3: the character stat sheet (display only). K (or the touch
-- button) asks the server (RequestStatSheet); the server's snapshot is shown
-- with the same Shared/Util/StatSheet formatting the server uses.
-- 0.48 WP06 (Loot048, PX04-41 / 42): who you are comes before the numbers:
-- lineage (family, rarity) and Path first, from the server's attributes.
-- 0.48 WP08 (Ui048, PX04-41 / 42): the sheet opens on who you are: lineage,
-- family and rarity, its look and lore, then the Path and how it plays
-- (Shared/Util/UiRules.identityLines over Config/IdentityLore047), and only
-- then the numbers. It is a modal sheet (Util/Modal) with the close button
-- top right like every window; touch opens it from the menu (Character >
-- Stats), so it adds no HUD button there. K still toggles it.

local TouchActions = require(script.Parent.Parent.Parent.Util.TouchActions)
local Modal = require(script.Parent.Parent.Parent.Util.Modal)
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Lineages = require(Shared.Config.Lineages)
local UiRules = require(Shared.Util.UiRules)
local StatNames = require(Shared.Util.StatNames)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer
local StatSheetController = {}

function StatSheetController:Start()
	local gui = Ui.screen("StatSheet", 20)
	local panel = Ui.panel(gui, UDim2.fromOffset(300, 380), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	panel.Visible = false
	Ui.label(panel, Text.get("Ui.StatSheet.CharacterStats"), UDim2.new(1, -20, 0, 26), UDim2.fromOffset(10, 8), 16)
	local summary = Ui.label(panel, "", UDim2.new(1, -20, 0, 70), UDim2.fromOffset(10, 36), 13)
	local list = Ui.list(panel, UDim2.new(1, -20, 1, -160), UDim2.fromOffset(10, 110))
	local ui048 = FeatureFlags.isEnabled("Ui048")
	local function hide()
		panel.Visible = false
		Modal.closed("StatSheet")
	end
	local close = Ui.button(panel, Text.get("Ui.StatSheet.Close"), UDim2.fromOffset(80, 28), hide)
	close.Position = UDim2.new(1, -90, 1, -38)
	if ui048 then
		-- one look for every window: close top right; the list starts at the top
		close.Text = "X"
		close.Size = UDim2.fromOffset(32, 32)
		close.AnchorPoint = Vector2.new(1, 0)
		close.Position = UDim2.new(1, -8, 0, 6)
		summary.Visible = false
		list.Position = UDim2.fromOffset(10, 40)
		list.Size = UDim2.new(1, -20, 1, -50)
		Ui.fit(panel, Vector2.new(340, 440))
	end
	Modal.register("StatSheet", "sheet", function()
		panel.Visible = false
	end)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	local function wrappedRow(text: string, order: number, color: Color3?, size: number?)
		local label = Ui.label(list, text, UDim2.new(1, -8, 0, 0), nil, size or 12, color)
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.TextWrapped = true
		label.LayoutOrder = order
	end

	Net.get("StatSheet").OnClientEvent:Connect(function(sheet: any)
		if type(sheet) ~= "table" then
			return
		end
		local identity = ""
		if FeatureFlags.isEnabled("Loot048") then
			local lineage = Lineages.ById[LocalPlayer:GetAttribute("Lineage") or ""]
			local path = LocalPlayer:GetAttribute("Path")
			identity = Text.format("Loot.Identity.Line", {
				lineage = if lineage then lineage.displayName else Text.get("Loot.Identity.Unrevealed"),
				family = if lineage then lineage.family else "",
				rarity = if lineage then lineage.rarity else "",
				path = if type(path) == "string" then path else Text.get("Loot.Identity.NoPath"),
			}) .. "\n"
		end
		local numbers = Text.format("Ui.StatSheet.HealthManaPlatesGear", {
			health = sheet.health,
			maxHealth = sheet.maxHealth,
			mana = sheet.mana,
			maxMana = sheet.maxMana,
			plates = sheet.plates,
			maxPlates = sheet.maxPlates,
			gearScore = sheet.gearScore,
			format = string.format("%.2f", sheet.wandMultiplier or 1),
		})
		summary.Text = identity .. numbers
		Ui.clearRows(list)
		if ui048 then
			-- who you are first (PX04-41 / 42), then the numbers
			local lines = UiRules.identityLines(LocalPlayer:GetAttribute("Lineage"), LocalPlayer:GetAttribute("Path"))
			for index, line in lines do
				wrappedRow(
					Text.format(line.key, line.args),
					index - 100,
					if index == 1 then Ui.Colors.Gold else nil,
					13
				)
			end
			wrappedRow(Text.get("Ui.Identity048.Numbers"), -10, Ui.Colors.Muted)
			wrappedRow(numbers, -9)
		end
		for index, row in sheet.rows or {} do
			local label = Ui.label(list, StatNames.line(row.key, row.text), UDim2.new(1, -8, 0, 20), nil, 12)
			label.LayoutOrder = index
		end
		panel.Visible = true
		Modal.opened("StatSheet")
	end)
	local function onAction(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			if panel.Visible then
				hide()
			else
				Net.get("RequestStatSheet"):FireServer()
			end
		end
		return Enum.ContextActionResult.Pass
	end
	if ui048 then
		-- the K key only: touch opens the sheet from the menu (Character > Stats)
		ContextActionService:BindAction("StatSheet", onAction, false, Enum.KeyCode.K)
	else
		TouchActions.bind("StatSheet", "Stats", 40, onAction, Enum.KeyCode.K)
	end
end

return StatSheetController
