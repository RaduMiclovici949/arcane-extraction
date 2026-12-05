--!strict
-- 0.47 B01 deep expedition tracker (display + intent only). The server sends
-- DeepExpeditionSnapshot when a route starts or changes; this panel shows the
-- route, the stage, its objective and district, and the choice between
-- stages: "Go deeper" (RequestDeepExpedition "Continue") or "Stop here"
-- ("Stop"; cleared stages are paid only by a successful extraction).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Text = require(ReplicatedStorage.Shared.Util.Text)
local DisplayNames = require(ReplicatedStorage.Shared.Util.DisplayNames)
local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local DeepExpeditionController = {}

function DeepExpeditionController:Init(_registry) end

function DeepExpeditionController:Start()
	local gui = Ui.screen("DeepExpedition", 12)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local panel = Ui.panel(gui, UDim2.fromOffset(300, 150), UDim2.new(1, -12, 0, 200), Vector2.new(1, 0))
	panel.Visible = false
	local title = Ui.label(panel, "", UDim2.new(1, -20, 0, 22), UDim2.fromOffset(10, 6), 15)
	title.Font = Enum.Font.GothamBold
	local body = Ui.label(panel, "", UDim2.new(1, -20, 0, 76), UDim2.fromOffset(10, 28), 12)
	body.TextYAlignment = Enum.TextYAlignment.Top
	local deeper = Ui.button(panel, Text.get("Ui.DeepExpedition.GoDeeper"), UDim2.fromOffset(134, 34), function()
		Net.get("RequestDeepExpedition"):FireServer("Continue")
	end)
	deeper.Position = UDim2.new(0, 10, 1, -42)
	local stop = Ui.button(panel, Text.get("Ui.DeepExpedition.Stop"), UDim2.fromOffset(134, 34), function()
		Net.get("RequestDeepExpedition"):FireServer("Stop")
	end)
	stop.Position = UDim2.new(1, -144, 1, -42)

	Net.get("DeepExpeditionSnapshot").OnClientEvent:Connect(function(snapshot: any)
		local active = snapshot and snapshot.active
		if not active then
			panel.Visible = false
			return
		end
		title.Text = Text.format("Ui.DeepExpedition.Title", {
			name = active.name,
			stage = active.stage,
			stages = active.stages,
		})
		local lines = {
			Text.format("Ui.DeepExpedition.Where", { district = DisplayNames.district(active.district) }),
			Text.format("Ui.DeepExpedition.Objective", { objective = active.objective }),
		}
		if active.interaction == "repair" and active.status == "Active" then
			table.insert(
				lines,
				Text.format("Ui.DeepExpedition.Progress", { done = active.progress, needed = active.needed })
			)
		elseif active.interaction == "deliver" and active.carrying then
			table.insert(lines, Text.format("Ui.DeepExpedition.Deliver", { district = active.deliverTo or "" }))
		end
		local status = if active.status == "Choice"
			then Text.format("Ui.DeepExpedition.Choice", { count = active.cleared })
			elseif active.status == "Done" then Text.format("Ui.DeepExpedition.Done", { count = active.cleared })
			elseif active.status == "Stopped" then Text.format(
				"Ui.DeepExpedition.Stopped",
				{ count = active.cleared }
			)
			else Text.format("Ui.DeepExpedition.Credit", { count = active.cleared })
		table.insert(lines, status)
		body.Text = table.concat(lines, "\n")
		deeper.Visible = active.status == "Choice"
		stop.Visible = active.status == "Active" or active.status == "Choice"
		panel.Visible = true
	end)
end

return DeepExpeditionController
