--!strict
-- 0.47 C03 the Tavern appraiser station (display + intent only). Lists the
-- stash (certified finds first) with the fee shown before you pay; the
-- button sends RequestAppraise(uid). The server takes the fee and answers
-- with AppraisalReport (AppraisalService), shown at the top. The fee
-- preview uses the same pure rule (Shared/Util/Appraisal).
-- 0.47 E special loot (SpecialLoot047 flag): an item an appraisal lens in
-- the stash covers also gets a "Use lens" button (RequestAppraise(uid, true);
-- the server picks the lens); the report adds a collectible's set and lore.

local Players = game:GetService("Players")

local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local Stations = require(script.Parent.Parent.Parent.Util.Stations)
local AppraiserWindow = require(script.Parent.Parent.Parent.Util.AppraiserWindow)

local AppraiserController = {}

local InventoryController: any

function AppraiserController:Init(registry)
	InventoryController = registry.InventoryController
end

function AppraiserController:Start()
	local gui = Ui.screen("Appraiser", 6)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local stations = Stations.new(gui)
	AppraiserWindow.build(stations, InventoryController) -- 0.47 F: shared with the home desk
	stations:start()
end

return AppraiserController
