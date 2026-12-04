--!strict
-- 0.47 F housing, OB-F-06: the home appraisal desk (Neighborhood "Appraiser"
-- station on the square). The same window and the same RequestAppraise path
-- as the Tavern appraiser (Util/AppraiserWindow, AppraisalService), so the
-- rules, fee and lens use are identical.

local Players = game:GetService("Players")

local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local Stations = require(script.Parent.Parent.Parent.Util.Stations)
local AppraiserWindow = require(script.Parent.Parent.Parent.Util.AppraiserWindow)

local HomeAppraiserController = {}

local InventoryController: any

function HomeAppraiserController:Init(registry)
	InventoryController = registry.InventoryController
end

function HomeAppraiserController:Start()
	local gui = Ui.screen("HomeAppraiser", 6)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local stations = Stations.new(gui)
	AppraiserWindow.build(stations, InventoryController)
	stations:start()
end

return HomeAppraiserController
