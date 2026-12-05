--!strict
-- Practice Yard trials on screen (0.46 GC.E.4). Display + intent only:
-- near a training dummy, buttons send RequestTrial("Course" | "SpellTrial");
-- TrialState from the server drives the progress, timer and best times.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Trials = require(Shared.Config.Trials)
local Text = require(Shared.Util.Text)
local DisplayNames = require(Shared.Util.DisplayNames)
local MapTags = require(Shared.Util.MapTags)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local TrialController = {}

function TrialController:Init(_registry) end

local function nearStand(): boolean
	local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	for _, stand in CollectionService:GetTagged(MapTags.PracticeDummy) do
		if stand:IsA("BasePart") and (stand.Position - root.Position).Magnitude <= Trials.StartRange then
			return true
		end
	end
	return false
end

function TrialController:Start()
	local gui = Ui.screen("Trials", 8)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	local panel = Ui.panel(gui, UDim2.fromOffset(240, 120), UDim2.new(1, -250, 0.35, 0))
	panel.Visible = false
	local status = Ui.label(panel, "", UDim2.new(1, -16, 0, 48), UDim2.fromOffset(8, 4), 14)
	status.TextWrapped = true
	local course = Ui.button(panel, Text.get("Ui.Trial.BroomCourse"), UDim2.fromOffset(108, 28), function()
		Net.get("RequestTrial"):FireServer("Course")
	end)
	course.Position = UDim2.fromOffset(8, 56)
	local spells = Ui.button(panel, Text.get("Ui.Trial.SpellTrial"), UDim2.fromOffset(108, 28), function()
		Net.get("RequestTrial"):FireServer("SpellTrial")
	end)
	spells.Position = UDim2.fromOffset(124, 56)
	local stopButton = Ui.button(panel, Text.get("Ui.Trial.Stop"), UDim2.fromOffset(224, 26), function()
		Net.get("RequestTrial"):FireServer("Stop")
	end)
	stopButton.Position = UDim2.fromOffset(8, 88)

	local state: any = { best = {} }
	local function bestText(): string
		local parts = {}
		for kind, time in state.best or {} do
			table.insert(
				parts,
				Text.format(
					"Language.Trial.BestPart",
					{ trial = DisplayNames.trial(kind), seconds = string.format("%.2f", time) }
				)
			)
		end
		return if #parts > 0
			then Text.format("Language.Trial.Best", { list = table.concat(parts, " · ") })
			else Text.get("Language.Trial.NoBest")
	end
	Net.get("TrialState").OnClientEvent:Connect(function(s: any)
		state = s
	end)
	task.spawn(function()
		while gui.Parent do
			task.wait(0.2)
			local running = state.kind ~= nil
			panel.Visible = running or nearStand()
			stopButton.Visible = running
			course.Visible, spells.Visible = not running, not running
			if running then
				local left = math.max(0, (state.endsAt or 0) - workspace:GetServerTimeNow())
				status.Text = Text.format("Ui.Trial.SLeft", {
					kind = DisplayNames.trial(state.kind),
					progress = state.progress,
					goal = state.goal,
					format = string.format("%.1f", left),
				})
			else
				status.Text = bestText()
			end
		end
	end)
end

return TrialController
