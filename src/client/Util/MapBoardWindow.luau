--!strict
-- The map board window: maps with gear score brackets, Join (as a Wizard)
-- and Police buttons. Display + intent only (QueueService decides). Used by
-- the Tavern map board and the home Teleport Circle.
-- 0.46 WP16: the map you played last is listed first and marked (QOL.22);
-- Join opens a pre-deploy preview (Shared/Util/DeployPreview: what you
-- bring, what a Restoration Sigil would restore, value at risk, warnings
-- for empty slots / no armor / no consumables / bracket problems; D.J12,
-- FD42.32, QOL.23/24) and only "Deploy" sends RequestJoinMap.
-- 0.47 B01: each map's scheduled expedition modifier (Workspace
-- ExpeditionModifier_<mapId>, set by QueueService) is shown before entry,
-- on its row and in the deploy preview.
-- 0.48 WP07 (Recovery048): `previewHooks` lets RecoveryController add the
-- server's readiness / risk preview to the deploy preview (one block right
-- under the destination line); with no hook the preview is unchanged.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Maps = require(Shared.Config.Maps)
local Text = require(Shared.Util.Text)
local Expedition = require(Shared.Config.Expedition)
local DeployPreview = require(Shared.Util.DeployPreview)
local Regions = require(Shared.Config.Regions)
local ExpeditionModifiers = require(Shared.Config.ExpeditionModifiers)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Ui)

local MapBoardWindow = {}

-- 0.48 WP07: fn(mapId, previewList, layoutOrder) adds one block to the preview.
MapBoardWindow.previewHooks = {} :: { (string, ScrollingFrame, number) -> () }

local RequestJoinMap = Net.get("RequestJoinMap")

-- The announced modifier of `mapId` as one line, or nil (none / flag off).
local function modifierLine(mapId: string): string?
	local id = workspace:GetAttribute("ExpeditionModifier_" .. mapId)
	local def = if typeof(id) == "string" then ExpeditionModifiers.ById[id] else nil
	if not def then
		return nil
	end
	local endsAt = workspace:GetAttribute("ExpeditionModifierEndsAt_" .. mapId)
	local minutes = if typeof(endsAt) == "number"
		then math.max(1, math.ceil((endsAt - workspace:GetServerTimeNow()) / 60))
		else math.floor(def.duration / 60)
	return Text.format("Ui.MapBoardWindow.Modifier", { name = def.name, condition = def.condition, minutes = minutes })
end

-- Builds the window for `stationType`; returns refresh(snapshot).
function MapBoardWindow.build(stations: any, stationType: string, title: string): (any) -> ()
	local body = stations:window(stationType, title, Vector2.new(460, 300))
	local scoreLabel = Ui.label(body, "", UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 0), 14, Ui.Colors.Muted)
	local list = Ui.list(body, UDim2.new(1, 0, 1, -28), UDim2.fromOffset(0, 28))
	local previewPanel = Ui.panel(body, UDim2.fromScale(1, 1), UDim2.new())
	previewPanel.Name = "DeployPreview"
	previewPanel.ZIndex = 5
	previewPanel.Visible = false
	local previewList = Ui.list(previewPanel, UDim2.new(1, -16, 1, -60), UDim2.fromOffset(8, 8))
	local function showPreview(snapshot: any, mapId: string, refusal: string?)
		Ui.clearRows(previewList)
		local preview = DeployPreview.compute({
			equipped = snapshot.equipped or {},
			packed = snapshot.packed or {},
			spellSlots = snapshot.spellSlots or 2,
			sigilArmed = Players.LocalPlayer:GetAttribute("SigilArmed") == true,
			sigilCredits = tonumber(Players.LocalPlayer:GetAttribute("SigilCredits")) or 0,
			coverage = Expedition.SigilCoverage,
			refusal = refusal,
		})
		local order = 0
		local function line(text: string, color: Color3?)
			order += 1
			local label = Ui.label(previewList, text, UDim2.new(1, -8, 0, 20), nil, 13, color)
			label.LayoutOrder = order
			label.TextTruncate = Enum.TextTruncate.AtEnd
		end
		line(Text.format("Ui.MapBoardWindow.DeployTo", { value = Maps.ById[mapId].displayName }), Ui.Colors.Gold)
		for _, hook in MapBoardWindow.previewHooks do
			order += 1
			hook(mapId, previewList, order)
		end
		local modifier = modifierLine(mapId)
		if modifier then
			line(modifier, Color3.fromRGB(190, 160, 255))
		end
		for _, warning in preview.warnings do
			line(`! {warning}`, Ui.Colors.Bad)
		end
		if preview.covered > 0 then
			line(
				Text.format("Ui.MapBoardWindow.RestorationSigilArmedRestores", { covered = preview.covered }),
				Ui.Colors.Good
			)
		end
		for _, row in preview.rows do
			line(
				`  {row.name} · {row.value}g · {row.status}`,
				if row.status == "at risk" then Ui.Colors.Text else Ui.Colors.Muted
			)
		end
		if #preview.rows == 0 then
			line(Text.get("Ui.MapBoardWindow.YouBringNothingClaim"), Ui.Colors.Muted)
		end
		previewPanel.Visible = true
		for _, child in previewPanel:GetChildren() do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
		local deploy = Ui.button(
			previewPanel,
			if refusal then Text.get("Ui.MapBoardWindow.Locked") else Text.get("Ui.MapBoardWindow.Deploy"),
			UDim2.fromOffset(120, 36),
			function()
				if not refusal then
					previewPanel.Visible = false
					RequestJoinMap:FireServer(mapId, "Wizard")
				end
			end,
			if refusal then nil else Color3.fromRGB(40, 120, 60)
		)
		deploy.Name = "Deploy"
		deploy.Position = UDim2.new(1, -136, 1, -46)
		local cancel = Ui.button(previewPanel, Text.get("Ui.MapBoardWindow.Back"), UDim2.fromOffset(100, 36), function()
			previewPanel.Visible = false
		end)
		cancel.Position = UDim2.new(0, 8, 1, -46)
	end
	return function(snapshot)
		Ui.clearRows(list)
		local gearScore = snapshot.gearScore
		scoreLabel.Text = Text.format("Ui.MapBoardWindow.YourGearScoreFree", { gearScore = gearScore })
		local lastMap = Players.LocalPlayer:GetAttribute("LastMapId")
		local ordered = table.clone(Maps.Order)
		local lastIndex = if typeof(lastMap) == "string" then table.find(ordered, lastMap) else nil
		if lastIndex then
			table.insert(ordered, 1, table.remove(ordered, lastIndex) :: string)
		end
		for i, mapId in ordered do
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
			local modifier = modifierLine(mapId)
			local row = Ui.panel(list, UDim2.new(1, -8, 0, if modifier then 82 else 64), UDim2.new())
			row.BackgroundColor3 = Ui.Colors.PanelLight
			row.LayoutOrder = i
			Ui.label(
				row,
				if mapId == lastMap
					then Text.format("Ui.MapBoardWindow.LastPlayed", { displayName = map.displayName })
					else map.displayName,
				UDim2.new(1, -170, 0, 24),
				UDim2.fromOffset(10, 6),
				15
			).Font =
				Enum.Font.GothamBold
			Ui.label(
				row,
				Text.format("Ui.MapBoardWindow.UpToPlayers", { requirement = requirement, maxPlayers = map.maxPlayers }),
				UDim2.new(1, -170, 0, 30),
				UDim2.fromOffset(10, 30),
				12,
				Ui.Colors.Muted
			)
			if modifier then
				local tag = Ui.label(
					row,
					modifier,
					UDim2.new(1, -170, 0, 18),
					UDim2.fromOffset(10, 60),
					12,
					Color3.fromRGB(190, 160, 255)
				)
				tag.Name = "Modifier"
				tag.TextTruncate = Enum.TextTruncate.AtEnd
			end
			local join = Ui.button(
				row,
				if allowed then Text.get("Ui.MapBoardWindow.Join") else Text.get("Ui.MapBoardWindow.Locked"),
				UDim2.fromOffset(70, 40),
				function()
					-- the preview explains a lock too (QOL.24)
					showPreview(snapshot, mapId, if allowed then nil else `Locked: needs {requirement}`)
				end,
				if allowed then Color3.fromRGB(40, 120, 60) else nil
			)
			join.AnchorPoint = Vector2.new(1, 0.5)
			join.Position = UDim2.new(1, -10, 0.5, 0)
			-- Police use an issued loadout: any map, solo, nothing to lose
			local police = Ui.button(
				row,
				if isOpen then Text.get("Ui.MapBoardWindow.Police") else Text.get("Ui.MapBoardWindow.Closed"),
				UDim2.fromOffset(70, 40),
				function()
					if isOpen then
						RequestJoinMap:FireServer(mapId, "Police")
					end
				end,
				Color3.fromRGB(50, 80, 160)
			)
			police.AnchorPoint = Vector2.new(1, 0.5)
			police.Position = UDim2.new(1, -86, 0.5, 0)
		end
	end
end

return MapBoardWindow
