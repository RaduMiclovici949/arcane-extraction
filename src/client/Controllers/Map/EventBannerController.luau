--!strict
-- Active world event banner (0.46 WP16, IC.F03.4). Display only. Shows the
-- running event, its objective and YOUR contribution, which the server
-- replicates for world events (WorldService): workspace ActiveEvent /
-- ActiveEventGoal / ActiveEventTotal + your Player attribute
-- EventContribution. Authored field events already list your contributions
-- in the run HUD (RunHudController).
-- Contribution only counts committed, server-authorized actions.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Events = require(ReplicatedStorage:WaitForChild("Shared").Config.Events)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local EventBannerController = {}

function EventBannerController:Init(_registry) end

local function lines(): { string }
	local LocalPlayer = Players.LocalPlayer
	local out: { string } = {}
	local eventId = workspace:GetAttribute("ActiveEvent")
	if typeof(eventId) == "string" then
		local def = (Events.ById :: any)[eventId]
		local name = if def then def.displayName else eventId
		local mine = LocalPlayer:GetAttribute("EventContribution")
		local goal = workspace:GetAttribute("ActiveEventGoal")
		local total = workspace:GetAttribute("ActiveEventTotal")
		local progress = if typeof(goal) == "number" and goal > 0 then ` · {tonumber(total) or 0}/{goal} done` else ""
		table.insert(
			out,
			`EVENT: {name}{progress} · your part: {if typeof(mine) == "number" then mine else 0}{if typeof(mine)
						== "number"
					and mine > 0
				then " (reward earned at the end)"
				else ""}`
		)
	end
	return out
end

function EventBannerController:Start()
	local gui = Ui.screen("EventBanner", 7)
	local label = Ui.label(gui, "", UDim2.fromOffset(520, 44), UDim2.new(0.5, 0, 0, 52), 14, Ui.Colors.Gold)
	label.Name = "Banner"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextWrapped = true
	label.TextStrokeTransparency = 0.4
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	task.spawn(function()
		while true do
			local text = table.concat(lines(), "\n")
			label.Text = text
			label.Visible = text ~= ""
			task.wait(1)
		end
	end)
end

return EventBannerController
