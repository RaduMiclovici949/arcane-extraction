--!strict
-- 0.47 F research (docs/audits/0.47/F/RESEARCH.md): the reading room desk of
-- each neighborhood hub (site GDE.Site.<R>.HOME.4, station PublicResearch on
-- the SP.Public.<R>.Research anchor). Display + intent only: it lists the
-- research this public station serves (Shared/Util/ResearchKnowledge.served:
-- founder FA-0.47-10, basic tier <= 2 projects tagged access "public") and
-- fires the same RequestStartResearch; ResearchService decides (hub, level
-- gate, reach, one slot and no queue, field observation, stash inputs).
-- State comes from the HomeSnapshot's research view.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Research = require(Shared.Config.Research)
local Items = require(Shared.Config.Items)
local ResearchKnowledge = require(Shared.Util.ResearchKnowledge)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local ItemUi = require(Util.ItemUi)
local Stations = require(Util.Stations)

local ReadingRoomController = {}

local home: any = nil -- last HomeSnapshot
local receivedAt = 0

function ReadingRoomController:Init(_registry) end

local function rowText(def: Research.ResearchDef): string
	local costs = { `{def.gold} g` }
	for _, req in def.valuables do
		local template = Items[req.templateId]
		table.insert(costs, `{req.count}x {if template then template.displayName else req.templateId}`)
	end
	return Text.format("Ui.ReadingRoom.Row", {
		name = def.displayName,
		tier = def.minHouseTier,
		costs = table.concat(costs, " + "),
		time = Ui.formatDuration(def.seconds),
		kind = Text.get(ResearchKnowledge.kindLabel(def)),
	})
end

function ReadingRoomController:Start()
	local gui = Ui.screen("ReadingRoom047", 6)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local stations = Stations.new(gui)
	local hub = PlaceInfo.neighborhoodId() or "H.HOME"
	local stationId = `SP.Public.{string.sub(hub, 1, 1)}.Research`
	local served = ResearchKnowledge.served(stationId)

	local body =
		stations:window("PublicResearch", Text.format("Ui.ReadingRoom.Title", { region = hub }), Vector2.new(640, 420))
	local intro = Ui.label(body, Text.get("Ui.ReadingRoom.Intro"), UDim2.new(1, 0, 0, 34), UDim2.new(), 12)
	intro.TextColor3 = Ui.Colors.Muted
	local status = Ui.label(body, "", UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 36), 13, Ui.Colors.Info)
	local list = Ui.list(body, UDim2.new(1, 0, 1, -62), UDim2.fromOffset(0, 62))

	local function refresh()
		Ui.clearRows(list)
		if #served == 0 then
			ItemUi.row(list, 1, Text.get("Ui.ReadingRoom.Empty"), 1, {}, 0)
			return
		end
		local research = if home then home.research else nil
		local done = if research then research.done else {}
		local active = if research then research.active else nil
		for index, id in served do
			local def = Research.ById[id]
			local text = rowText(def)
			local waiting = research and research.waiting and research.waiting[id]
			local actions: { ItemUi.Action } = {}
			if table.find(done, id) then
				text ..= `  ·  {Text.get("Ui.ReadingRoom.Done")}`
			elseif active and active.id == id then
				text ..= `  ·  {Text.get("Ui.ReadingRoom.Running")}`
			elseif waiting then
				text ..= `  ·  {waiting}`
			elseif not active then
				table.insert(actions, {
					text = Text.get("Ui.ReadingRoom.Study"),
					onClick = function()
						Net.get("RequestStartResearch"):FireServer(id)
					end,
				})
			end
			ItemUi.row(list, index, text, def.minHouseTier, actions, 90)
		end
	end

	local function tick()
		local active = home and home.research and home.research.active
		if active then
			local def = Research.ById[active.id]
			status.Text = Text.format("Ui.ReadingRoom.Busy", {
				name = if def then def.displayName else active.id,
				time = Ui.formatDuration(active.endsAt - (home.now + (os.clock() - receivedAt))),
			})
		else
			status.Text = Text.get("Ui.ReadingRoom.Free")
		end
	end

	stations:start()
	Net.get("HomeSnapshot").OnClientEvent:Connect(function(snapshot)
		home = snapshot
		receivedAt = os.clock()
		refresh()
	end)
	refresh()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.5 then
			elapsed = 0
			tick()
		end
	end)
end

return ReadingRoomController
