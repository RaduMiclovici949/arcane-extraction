--!strict
-- 0.47 B01 deep expedition tracker (display + intent only). The server sends
-- DeepExpeditionSnapshot when a route starts or changes; this panel shows the
-- route, the stage, its objective and district, and the choice between
-- stages: "Go deeper" (RequestDeepExpedition "Continue") or "Stop here"
-- ("Stop"; cleared stages are paid only by a successful extraction).
--
-- 0.49 (FA-0.49-02 F9 / F10 / F17), one action at a time:
--   * the panel says the ONE thing to do now ("Hold Repair at the purple
--     marker (1/3)") and where, from the server's `action` / `place`; the
--     stage's authored objective stays as a muted story line;
--   * the site it means gets the shared pointer (Util/QuestPointer: a marker
--     with the distance, an arrow when it is off screen);
--   * standing on the route's own glowing hazard shows "Step off the glowing
--     ground!" (contextual, never permanent text);
--   * "Pause route" (server "Stop") HIDES the panel; the Journal's Quests
--     page shows a calm card with "Resume" (QuestController reads
--     :Current() / :Resume()). A finished route collapses after a moment;
--     a lost route sends no panel at all.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Text = require(ReplicatedStorage.Shared.Util.Text)
local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local QuestPointer = require(Util.QuestPointer)

local LocalPlayer = Players.LocalPlayer

local DeepExpeditionController = {}
DeepExpeditionController.OptionalDependencies = { "MapController" }

local MapController: any
local current: any = nil -- the last active snapshot row (nil = no route)
local listeners: { () -> () } = {}

local DONE_SECONDS = 10 -- a finished route's panel collapses after this [DEFAULT]

function DeepExpeditionController:Init(registry)
	MapController = registry.MapController
end

-- The route of this run as the server last described it (nil = none).
function DeepExpeditionController:Current(): any
	return current
end

function DeepExpeditionController:Resume()
	Net.get("RequestDeepExpedition"):FireServer("Resume")
end

function DeepExpeditionController:OnChanged(callback: () -> ())
	table.insert(listeners, callback)
end

-- The route's purple site marker for `anchor` (built by DeepExpeditionService).
local function siteOf(anchor: string?): BasePart?
	if not anchor then
		return nil
	end
	for _, part in CollectionService:GetTagged("DeepExpeditionSite") do
		if part:IsA("BasePart") and part:GetAttribute("DeepAnchor") == anchor then
			return part
		end
	end
	return nil
end

-- Where the first stage of every route in this map starts (Journal list).
function DeepExpeditionController:Starts(): { { routeId: string, part: BasePart } }
	local out = {}
	for _, part in CollectionService:GetTagged("DeepExpeditionSite") do
		local routeId = part:GetAttribute("DeepRoute")
		if part:IsA("BasePart") and part:GetAttribute("DeepStage") == 1 and typeof(routeId) == "string" then
			table.insert(out, { routeId = routeId, part = part })
		end
	end
	return out
end

function DeepExpeditionController:Start()
	local gui = Ui.screen("DeepExpedition", 12)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	local panel = Ui.panel(gui, UDim2.fromOffset(300, 132), UDim2.new(1, -12, 0, 200), Vector2.new(1, 0))
	panel.Visible = false
	local title = Ui.label(panel, "", UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 6), 14)
	title.Font = Enum.Font.GothamBold
	local actionLabel = Ui.label(panel, "", UDim2.new(1, -20, 0, 36), UDim2.fromOffset(10, 26), 13, Ui.Colors.Gold)
	actionLabel.TextWrapped = true
	actionLabel.TextYAlignment = Enum.TextYAlignment.Top
	local detail = Ui.label(panel, "", UDim2.new(1, -20, 0, 30), UDim2.fromOffset(10, 62), 11, Ui.Colors.Muted)
	detail.TextWrapped = true
	detail.TextYAlignment = Enum.TextYAlignment.Top
	local function button(textKey: string, x: number, onClick: () -> ()): TextButton
		local b = Ui.button(panel, Text.get(textKey), UDim2.fromOffset(88, 30), onClick)
		b.Position = UDim2.new(0, x, 1, -38)
		return b
	end
	local deeper = button("DeepRoute049.GoDeeper", 10, function()
		Net.get("RequestDeepExpedition"):FireServer("Continue")
	end)
	local way = button("Guide049.ShowWay", 10, function() end)
	local stop = button("DeepRoute049.Stop", 104, function()
		Net.get("RequestDeepExpedition"):FireServer("Stop")
	end)
	local hide = button("DeepRoute049.Hide", 202, function()
		panel.Visible = false
	end)
	local exitWay = button("Ui.MapLayers.WayOut", 10, function()
		if MapController then
			MapController:WayOut()
		end
	end)
	exitWay.Size = UDim2.fromOffset(186, 30)
	exitWay.TextWrapped = true

	local hazardShown = false
	local doneAt = 0

	local function pointAtSite(active: any)
		local part = siteOf(active.anchor)
		if part then
			local label = if active.place and active.place ~= "" then active.place else active.name
			QuestPointer.point("deep", function(): Vector3?
				return if part.Parent then part.Position else nil
			end, label, 600)
		else
			QuestPointer.clear("deep")
		end
	end

	local function render()
		local active = current
		if not active or active.status == "Stopped" then
			-- 0.49 F10: a paused route leaves the screen; the Journal keeps it
			panel.Visible = false
			QuestPointer.clear("deep")
			return
		end
		title.Text = Text.format("DeepRoute049.Title", {
			name = active.name,
			stage = active.stage,
			stages = active.stages,
		})
		local status = active.status
		if status == "Done" then
			actionLabel.Text = Text.format("DeepRoute049.Secured", { count = active.cleared })
			detail.Text = ""
		else
			local action = if type(active.action) == "string" then active.action else active.objective
			actionLabel.Text = if active.place and active.place ~= ""
				then Text.format("Quest049.Line", { action = action, place = active.place })
				else action
			detail.Text = if hazardShown
				then Text.get("DeepRoute049.Hazard")
				elseif status == "Choice" then Text.format("DeepRoute049.Secured", { count = active.cleared })
				else Text.format("Guide049.Story", { text = active.objective })
			detail.TextColor3 = if hazardShown then Ui.Colors.Bad else Ui.Colors.Muted
		end
		deeper.Visible = status == "Choice"
		way.Visible = status == "Active" and active.anchor ~= nil
		stop.Visible = status == "Active" or status == "Choice"
		hide.Visible = status == "Done"
		exitWay.Visible = status == "Done" and MapController ~= nil
		panel.Visible = true
		if status == "Active" or status == "Choice" then
			pointAtSite(active)
		else
			QuestPointer.clear("deep")
		end
		if status == "Done" then
			local stamp = os.clock()
			doneAt = stamp
			task.delay(DONE_SECONDS, function()
				if doneAt == stamp and current and current.status == "Done" then
					panel.Visible = false
				end
			end)
		end
	end
	way.Activated:Connect(function()
		if current then
			pointAtSite(current)
		end
	end)

	Net.get("DeepExpeditionSnapshot").OnClientEvent:Connect(function(snapshot: any)
		current = if typeof(snapshot) == "table" then snapshot.active else nil
		render()
		for _, callback in listeners do
			task.spawn(callback)
		end
	end)

	-- contextual hazard cue: only while standing on this route's own glowing ground
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.3 then
			return
		end
		elapsed = 0
		local inside = false
		local character = LocalPlayer.Character
		local me = character and character:GetPivot().Position
		if me and current and current.status == "Active" then
			for _, part in CollectionService:GetTagged("DeepHazard") do
				if part:IsA("BasePart") and part:GetAttribute("OwnerUserId") == LocalPlayer.UserId then
					local flat = Vector3.new(me.X - part.Position.X, 0, me.Z - part.Position.Z)
					inside = inside or flat.Magnitude <= part.Size.X / 2
				end
			end
		end
		if inside ~= hazardShown then
			hazardShown = inside
			if panel.Visible then
				render()
			end
		end
	end)
end

return DeepExpeditionController
