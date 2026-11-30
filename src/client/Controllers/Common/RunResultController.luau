--!strict
-- End-of-run screen: "EXTRACTED!" with what you banked, or "YOU DIED" with
-- what you lost. The summary comes from the RunEnded remote (Studio) or from
-- teleport data on arrival in the Tavern. Display only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local RunResultController = {}

local gui: ScreenGui

local function show(summary: any)
	if typeof(summary) ~= "table" then
		return
	end
	local old = gui:FindFirstChild("Result")
	if old then
		old:Destroy()
	end

	local extracted = summary.outcome == "Extracted"
	local died = summary.outcome == "Died"
	local panel = Ui.panel(gui, UDim2.fromOffset(380, 320), UDim2.fromScale(0.5, 0.45), Vector2.new(0.5, 0.5))
	panel.Name = "Result"
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = if extracted then Ui.Colors.Good elseif died then Ui.Colors.Bad else Ui.Colors.Info
	stroke.Parent = panel

	local title = Ui.label(
		panel,
		if extracted
			then "EXTRACTED!"
			elseif died then "YOU DIED"
			elseif summary.outcome == "Arrested" then "ARRESTED"
			else "RUN ENDED",
		UDim2.new(1, -20, 0, 40),
		UDim2.fromOffset(10, 10),
		30,
		stroke.Color
	)
	title.Font = Enum.Font.GothamBlack
	title.TextXAlignment = Enum.TextXAlignment.Center

	local gold = tonumber(summary.gold) or 0
	local goldLine = if extracted
		then `+{gold} gold banked`
		elseif died and gold > 0 then `{gold} carried coins lost`
		else ""
	Ui.label(panel, goldLine, UDim2.new(1, -20, 0, 22), UDim2.fromOffset(10, 52), 18, Ui.Colors.Gold).TextXAlignment =
		Enum.TextXAlignment.Center

	local heading = if died then "Lost:" else "Brought home:"
	if typeof(summary.reason) == "string" and died then
		heading = `{summary.reason}. Lost (claim a new starter kit in the Tavern):`
	end
	Ui.label(panel, heading, UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 82), 14, Ui.Colors.Muted)

	local list = Ui.list(panel, UDim2.new(1, -20, 1, -160), UDim2.fromOffset(10, 104))
	local items = if typeof(summary.items) == "table" then summary.items else {}
	if #items == 0 then
		Ui.label(
			list,
			if died then "Nothing. Claim a free starter kit in the Tavern." else "Nothing.",
			UDim2.new(1, 0, 0, 20),
			nil,
			14,
			Ui.Colors.Muted
		)
	end
	for i, item in items do
		local tier = tonumber(item.tier) or 1
		local row = Ui.label(
			list,
			`{item.name}  (tier {tier})`,
			UDim2.new(1, 0, 0, 20),
			nil,
			14,
			Ui.TierColors[tier] or Ui.Colors.Text
		)
		row.LayoutOrder = i
	end

	local close = Ui.button(panel, "Continue", UDim2.fromOffset(140, 36), function()
		panel:Destroy()
	end, if extracted then Color3.fromRGB(40, 120, 60) else nil)
	close.AnchorPoint = Vector2.new(0.5, 1)
	close.Position = UDim2.new(0.5, 0, 1, -12)
end

function RunResultController:Start()
	gui = Ui.screen("RunResult", 15)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	Net.get("RunEnded").OnClientEvent:Connect(show)

	-- Arriving in the Tavern after a teleport from a map
	local ok, data = pcall(function()
		return TeleportService:GetLocalPlayerTeleportData()
	end)
	if ok and typeof(data) == "table" and data.runSummary then
		show(data.runSummary)
	end
end

return RunResultController
