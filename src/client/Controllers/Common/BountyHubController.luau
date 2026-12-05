--!strict
-- 0.46 WP16 GC.B.18: the Watch bounty board station (Tavern board, and the
-- Constable Post in maps). Display + intent only: opening the board asks
-- the server (RequestHubBounties); it answers with region + district +
-- count + highest wanted level from every server (HubBountyService). Never
-- a name or a position.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Text = require(ReplicatedStorage.Shared.Util.Text)
local DisplayNames = require(ReplicatedStorage.Shared.Util.DisplayNames)

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local Stations = require(script.Parent.Parent.Parent.Util.Stations)

local BountyHubController = {}

local LEVEL_WORDS = { "Suspect", "Wanted", "Dangerous", "Notorious", "Most wanted" }

function BountyHubController:Init(_registry) end

function BountyHubController:Start()
	local gui = Ui.screen("BountyHub", 6)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local stations = Stations.new(gui)
	local body = stations:window("Bounties", "Watch bounties", Vector2.new(440, 340))
	local source = Ui.label(body, Text.get("Ui.BountyHub.Loading"), UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 0), 12)
	local rows = Ui.list(body, UDim2.new(1, 0, 1, -28), UDim2.fromOffset(0, 26))
	local frame = body.Parent :: Frame
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if frame.Visible then
			Net.get("RequestHubBounties"):FireServer()
		end
	end)
	Net.get("HubBounties").OnClientEvent:Connect(function(list: any, crossServer: any)
		if type(list) ~= "table" then
			return
		end
		source.Text = if crossServer == true
			then Text.get("Ui.BountyHub.PostedByTheWatch")
			else Text.get("Ui.BountyHub.PostedByThisStations")
		Ui.clearRows(rows)
		if #list == 0 then
			Ui.label(rows, Text.get("Ui.BountyHub.NoBountiesPostedRight"), UDim2.new(1, -8, 0, 22), nil, 14)
		end
		for index, row in list do
			if type(row) == "table" and type(row.level) == "number" then
				local word = LEVEL_WORDS[math.clamp(row.level, 1, #LEVEL_WORDS)]
				local label = Ui.label(
					rows,
					Text.format("Ui.BountyHub.WantedHighestLevel", {
						region = DisplayNames.region(row.region),
						district = DisplayNames.district(row.district),
						count = row.count,
						level = row.level,
						word = word,
					}),
					UDim2.new(1, -8, 0, 22),
					nil,
					14
				)
				label.LayoutOrder = index
			end
		end
	end)
	stations:start()
end

return BountyHubController
