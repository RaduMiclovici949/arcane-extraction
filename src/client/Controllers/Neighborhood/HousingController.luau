--!strict
-- 0.47 F housing: the neighborhood site station this update adds (display
-- only): the furnishing showroom (Showroom, GDE.Site.<R>.HOME.6) previews the
-- whole curated catalogue with where each piece comes from. Preview only: it
-- grants nothing. (Founder FA-0.47-11 removed the public workshop / cauldron:
-- crafting runs at the player's own home Workshop / Cauldron.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Furniture = require(Shared.Config.Furniture)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Text = require(Shared.Util.Text)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local ItemUi = require(Util.ItemUi)
local Stations = require(Util.Stations)
local FurnitureView = require(Util.FurnitureView)

local HousingController = {}

function HousingController:Init(_registry) end

local function buildShowroom(stations: Stations.Manager, region: string)
	local body = stations:window("Showroom", Text.get("Ui.Housing.ShowroomTitle"), Vector2.new(640, 460))
	local intro = Ui.label(body, Text.get("Ui.Housing.ShowroomIntro"), UDim2.new(1, 0, 0, 34), UDim2.new(), 12)
	intro.TextColor3 = Ui.Colors.Muted
	local list = Ui.list(body, UDim2.new(1, 0, 1, -40), UDim2.fromOffset(0, 40))
	-- this hub's region first, then the rest; by name
	local ids: { string } = {}
	for id in Furniture.Catalog047 do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		local ra = (Furniture.Catalog047[a].row :: any).region == region
		local rb = (Furniture.Catalog047[b].row :: any).region == region
		if ra ~= rb then
			return ra
		end
		return Furniture.Catalog047[a].displayName < Furniture.Catalog047[b].displayName
	end)
	for index, id in ids do
		ItemUi.row(list, index, FurnitureView.describe(id), Furniture.Catalog047[id].color, {}, 0)
	end
end

function HousingController:Start()
	local gui = Ui.screen("Housing047", 6)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local stations = Stations.new(gui)
	local hub = PlaceInfo.neighborhoodId() or "H.HOME"
	buildShowroom(stations, string.sub(hub, 1, 1))
	stations:start()
end

return HousingController
