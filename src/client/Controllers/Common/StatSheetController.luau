--!strict
-- 0.46 WP16 IP.3: the character stat sheet (display only). K (or the touch
-- button) asks the server (RequestStatSheet); the server's snapshot is shown
-- with the same Shared/Util/StatSheet formatting the server uses.
-- 0.48 WP06 (Loot048, PX04-41 / 42): who you are comes before the numbers:
-- lineage (family, rarity) and Path first, from the server's attributes.

local TouchActions = require(script.Parent.Parent.Parent.Util.TouchActions)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Lineages = require(Shared.Config.Lineages)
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
	local close = Ui.button(panel, Text.get("Ui.StatSheet.Close"), UDim2.fromOffset(80, 28), function()
		panel.Visible = false
	end)
	close.Position = UDim2.new(1, -90, 1, -38)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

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
		summary.Text = identity
			.. Text.format("Ui.StatSheet.HealthManaPlatesGear", {
				health = sheet.health,
				maxHealth = sheet.maxHealth,
				mana = sheet.mana,
				maxMana = sheet.maxMana,
				plates = sheet.plates,
				maxPlates = sheet.maxPlates,
				gearScore = sheet.gearScore,
				format = string.format("%.2f", sheet.wandMultiplier or 1),
			})
		Ui.clearRows(list)
		for index, row in sheet.rows or {} do
			local label = Ui.label(list, `{row.key}: {row.text}`, UDim2.new(1, -8, 0, 20), nil, 12)
			label.LayoutOrder = index
		end
		panel.Visible = true
	end)
	TouchActions.bind("StatSheet", "Stats", 40, function(_, state)
		if state == Enum.UserInputState.Begin then
			if panel.Visible then
				panel.Visible = false
			else
				Net.get("RequestStatSheet"):FireServer()
			end
		end
		return Enum.ContextActionResult.Pass
	end, Enum.KeyCode.K)
end

return StatSheetController
