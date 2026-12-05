--!strict
-- End-of-run screen: "EXTRACTED!" with what you banked, or "YOU DIED" with
-- what you lost. The summary comes from the RunEnded remote (Studio) or from
-- teleport data on arrival in the Tavern. Display only.
-- 0.46 WP16: a death shows its cause (summary.reason, from the last hit:
-- DeathService / Util/DeathCause) and recovery buttons (claim the free
-- starter kit, re-equip a saved preset; both work in the Tavern, GC.C.6);
-- every run shows its XP split (summary.xp from DebriefService: action XP,
-- extraction bonus, Grimoire discoveries; RB.4).
-- 0.48 WP07 (Recovery048 on): the screen shows the server's recap of the
-- AUTHORITATIVE settlement record instead (RecoveryState "Recap", Util/
-- RecapView): the client summary (RunEnded / teleport data) is not used.
-- With the flag off this controller behaves exactly as before.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local RecapView = require(script.Parent.Parent.Parent.Util.RecapView)
local Modal = require(script.Parent.Parent.Parent.Util.Modal)
local Text = require(Shared.Util.Text)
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
	local panel = Ui.panel(gui, UDim2.fromOffset(400, 400), UDim2.fromScale(0.5, 0.45), Vector2.new(0.5, 0.5))
	Ui.fit(panel, Vector2.new(400, 400)) -- 0.48 WP08: fits a phone's safe area (Ui048)
	panel.Name = "Result"
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = if extracted then Ui.Colors.Good elseif died then Ui.Colors.Bad else Ui.Colors.Info
	stroke.Parent = panel

	local title = Ui.label(
		panel,
		if extracted
			then Text.get("Ui.RunResult.EXTRACTED")
			elseif died then Text.get("Ui.RunResult.YOUDIED")
			elseif summary.outcome == "Arrested" then Text.get("Ui.RunResult.ARRESTED")
			else Text.get("Ui.RunResult.RUNENDED"),
		UDim2.new(1, -20, 0, 40),
		UDim2.fromOffset(10, 10),
		30,
		stroke.Color
	)
	title.Font = Enum.Font.GothamBlack
	title.TextXAlignment = Enum.TextXAlignment.Center

	local gold = tonumber(summary.gold) or 0
	local goldLine = if extracted
		then Text.format("Ui.RunResult.GoldBanked", { gold = gold })
		elseif died and gold > 0 then Text.format("Ui.RunResult.CarriedCoinsLost", { gold = gold })
		else ""
	Ui.label(panel, goldLine, UDim2.new(1, -20, 0, 22), UDim2.fromOffset(10, 52), 18, Ui.Colors.Gold).TextXAlignment =
		Enum.TextXAlignment.Center

	local heading = if died then "Lost:" else "Brought home:"
	if typeof(summary.reason) == "string" and died then
		heading = `{summary.reason}. Lost:`
	end
	local headingLabel =
		Ui.label(panel, heading, UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 82), 14, Ui.Colors.Muted)
	headingLabel.Name = "Cause"

	-- XP split (RB.4)
	local xp = summary.xp
	local xpLine = ""
	if typeof(xp) == "table" then
		local parts = { `Action XP {tonumber(xp.action) or 0}` }
		if (tonumber(xp.extraction) or 0) > 0 then
			table.insert(parts, `extraction bonus {xp.extraction}`)
		end
		if (tonumber(xp.discoveries) or 0) > 0 then
			table.insert(parts, `{xp.discoveries} Grimoire discoveries (+{xp.discoveryXp})`)
		end
		xpLine = table.concat(parts, " · ")
	end
	local xpLabel = Ui.label(panel, xpLine, UDim2.new(1, -20, 0, 18), UDim2.fromOffset(10, 102), 13, Ui.Colors.Info)
	xpLabel.Name = "XpSplit"
	xpLabel.TextXAlignment = Enum.TextXAlignment.Center

	local list = Ui.list(panel, UDim2.new(1, -20, 1, -220), UDim2.fromOffset(10, 124))
	local items = if typeof(summary.items) == "table" then summary.items else {}
	if #items == 0 then
		Ui.label(
			list,
			if died then Text.get("Ui.RunResult.NothingClaimAFree") else Text.get("Ui.RunResult.Nothing"),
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
			Text.format("Ui.RunResult.Tier", { name = item.name, tier = tier }),
			UDim2.new(1, 0, 0, 20),
			nil,
			14,
			Ui.TierColors[tier] or Ui.Colors.Text
		)
		row.LayoutOrder = i
	end

	-- Recovery (GC.C.6): the free starter kit and saved presets live in the Tavern
	if died or summary.outcome == "Arrested" then
		local inTavern = PlaceInfo.kind() == "Tavern"
		local note = Ui.label(
			panel,
			if inTavern then Text.get("Ui.RunResult.GetBackInClaim") else Text.get("Ui.RunResult.BackInTheTavern"),
			UDim2.new(1, -20, 0, 18),
			UDim2.new(0, 10, 1, -96),
			12,
			Ui.Colors.Muted
		)
		note.TextXAlignment = Enum.TextXAlignment.Center
		if inTavern then
			local kit = Ui.button(panel, Text.get("Ui.RunResult.ClaimStarterKit"), UDim2.fromOffset(150, 30), function()
				Net.get("RequestClaim"):FireServer("StarterKit")
			end, Color3.fromRGB(40, 120, 60))
			kit.Name = "ClaimKit"
			kit.Position = UDim2.new(0, 20, 1, -74)
			local preset = Ui.button(
				panel,
				Text.get("Ui.RunResult.ReEquipLastPreset"),
				UDim2.fromOffset(150, 30),
				function()
					Net.get("RequestPreset"):FireServer(1, "ApplyLast") -- QOL.17
				end
			)
			preset.Name = "ApplyPreset"
			preset.Position = UDim2.new(1, -170, 1, -74)
		end
	end

	local close = Ui.button(panel, Text.get("Ui.RunResult.Continue"), UDim2.fromOffset(140, 36), function()
		panel:Destroy()
	end, if extracted then Color3.fromRGB(40, 120, 60) else nil)
	close.AnchorPoint = Vector2.new(0.5, 1)
	close.Position = UDim2.new(0.5, 0, 1, -12)
end

function RunResultController:Start()
	gui = Ui.screen("RunResult", 15)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	if FeatureFlags.isEnabled("Recovery048") then
		local RequestRecovery = Net.get("RequestRecovery")
		local shown: string? = nil
		-- Integration (WP07 x WP08): the recap is a modal sheet, so the
		-- welcome-back card, hints and the Guide card wait until it closes.
		-- An interruption only hides it (not "Seen": it comes back next load).
		Modal.register("RunRecap", "sheet", function()
			local panel = gui:FindFirstChild("Recap048")
			if panel then
				panel:Destroy()
			end
		end)
		Net.get("RecoveryState").OnClientEvent:Connect(function(message: any)
			if typeof(message) ~= "table" then
				return
			end
			if message.kind == "Recap" and typeof(message.recap) == "table" then
				local recap = message.recap
				shown = recap.id
				Modal.opened("RunRecap")
				RecapView.show(gui, recap, function()
					Modal.closed("RunRecap")
					if shown == recap.id then
						RequestRecovery:FireServer("Seen")
					end
				end)
			elseif message.kind == "Ack" and typeof(message.seq) == "number" then
				RecapView.answer(message.seq, message.ok == true, message.key)
			end
		end)
		return
	end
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
