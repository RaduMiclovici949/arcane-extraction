--!strict
-- The map board window: maps with gear score brackets, Join (as a Wizard)
-- and Police buttons. Display + intent only (QueueService decides). Used by
-- the Tavern map board and the home Teleport Circle.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Maps = require(Shared.Config.Maps)
local Regions = require(Shared.Config.Regions)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Ui)

local MapBoardWindow = {}

local RequestJoinMap = Net.get("RequestJoinMap")

-- Builds the window for `stationType`; returns refresh(snapshot).
function MapBoardWindow.build(stations: any, stationType: string, title: string): (any) -> ()
	local body = stations:window(stationType, title, Vector2.new(460, 300))
	local scoreLabel = Ui.label(body, "", UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 0), 14, Ui.Colors.Muted)
	local list = Ui.list(body, UDim2.new(1, 0, 1, -28), UDim2.fromOffset(0, 28))
	return function(snapshot)
		Ui.clearRows(list)
		local gearScore = snapshot.gearScore
		scoreLabel.Text = `Your gear score: {gearScore}  (free bound gear counts 0)`
		for i, mapId in Maps.Order do
			local map = Maps.ById[mapId]
			local region = Regions.ByMapId[mapId]
			local admission = region and (region.flag ~= nil or workspace:GetAttribute("ExpeditionAdmission") == true)
			local level = Players.LocalPlayer:GetAttribute("Level")
			local open = workspace:GetAttribute("ExpeditionOpen_" .. mapId)
			local isOpen = open == true or (open == nil and not (region and region.flag))
			local allowed = isOpen
				and (
					if admission and region
						then typeof(level) == "number" and level >= region.minLevel
						else gearScore >= map.gearScore.min and gearScore <= map.gearScore.max
				)
			local requirement = if admission and region
				then `Level {region.minLevel} · gear tier {region.tier} or below`
				else `Gear score {map.gearScore.min}-{map.gearScore.max}`
			local row = Ui.panel(list, UDim2.new(1, -8, 0, 64), UDim2.new())
			row.BackgroundColor3 = Ui.Colors.PanelLight
			row.LayoutOrder = i
			Ui.label(row, map.displayName, UDim2.new(1, -170, 0, 24), UDim2.fromOffset(10, 6), 15).Font =
				Enum.Font.GothamBold
			Ui.label(
				row,
				`{requirement} · up to {map.maxPlayers} players`,
				UDim2.new(1, -170, 0, 30),
				UDim2.fromOffset(10, 30),
				12,
				Ui.Colors.Muted
			)
			local join = Ui.button(row, if allowed then "Join" else "Locked", UDim2.fromOffset(70, 40), function()
				if allowed then
					RequestJoinMap:FireServer(mapId, "Wizard")
				end
			end, if allowed then Color3.fromRGB(40, 120, 60) else nil)
			join.AnchorPoint = Vector2.new(1, 0.5)
			join.Position = UDim2.new(1, -10, 0.5, 0)
			-- Police use an issued loadout: any map, solo, nothing to lose
			local police = Ui.button(row, if isOpen then "Police" else "Closed", UDim2.fromOffset(70, 40), function()
				if isOpen then
					RequestJoinMap:FireServer(mapId, "Police")
				end
			end, Color3.fromRGB(50, 80, 160))
			police.AnchorPoint = Vector2.new(1, 0.5)
			police.Position = UDim2.new(1, -86, 0.5, 0)
		end
	end
end

return MapBoardWindow
