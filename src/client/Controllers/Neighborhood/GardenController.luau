--!strict
-- 0.47 F professions: the home Greenhouse (station Greenhouse; founder
-- FA-0.47-11: gardening is the home Greenhouse only). Display + intent only:
-- plantings come from ProfessionSnapshot; Plant / Harvest send
-- RequestGarden(action, slot, profileId?) and GardenService decides (reach,
-- slot, tier, seed in the stash, ripeness).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gardening = require(Shared.Config.Gardening047)
local Items = require(Shared.Config.Items)
local GardenRules = require(Shared.Util.GardenRules)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local ItemUi = require(Util.ItemUi)
local Stations = require(Util.Stations)

local GardenController = {}

local snapshot: any = nil
local receivedAt = 0

function GardenController:Init(_registry) end

local function tierOf(itemId: string): number
	local template = (Items :: any)[itemId]
	return if template then template.tier else 99
end

local function itemName(itemId: string): string
	local template = (Items :: any)[itemId]
	return if template then template.displayName else itemId
end

local function plantingOf(slot: string): any?
	for _, entry in (snapshot and snapshot.garden) or {} do
		if entry.slot == slot then
			return entry
		end
	end
	return nil
end

local function fill(list: Instance)
	Ui.clearRows(list)
	local slots: { string } = {}
	for index = 1, (snapshot and snapshot.greenhouse) or 0 do
		table.insert(slots, GardenRules.homeSlot(index))
	end
	-- a crop in a slot beyond today's capacity can still be harvested
	for _, entry in (snapshot and snapshot.garden) or {} do
		if GardenRules.isSlot(entry.slot) and not table.find(slots, entry.slot) then
			table.insert(slots, entry.slot)
		end
	end
	if #slots == 0 then
		ItemUi.row(list, 1, Text.get("Ui.Garden.NeedsGreenhouse"), 1, {}, 0)
		return
	end
	local index = 0
	local elapsed = os.clock() - receivedAt
	for _, slot in slots do
		index += 1
		local planting = plantingOf(slot)
		if planting then
			local left = math.max(0, (planting.left or 0) - elapsed)
			local actions: { ItemUi.Action } = {}
			if left <= 0 then
				table.insert(actions, {
					text = Text.get("Ui.Garden.Harvest"),
					onClick = function()
						Net.get("RequestGarden"):FireServer("Harvest", slot)
					end,
				})
			end
			ItemUi.row(
				list,
				index,
				Text.format("Ui.Garden.Growing", {
					slot = slot,
					name = planting.name,
					time = if left > 0 then Ui.formatDuration(left) else Text.get("Ui.Garden.Ripe"),
				}),
				1,
				actions,
				90
			)
		else
			for _, profileId in GardenRules.offered() do
				local profile = Gardening.ById[profileId]
				index += 1
				ItemUi.row(
					list,
					index,
					Text.format("Ui.Garden.Offer", {
						slot = slot,
						name = profile.name,
						seed = itemName(profile.seed),
						n = profile.seedQty,
						time = Ui.formatDuration(profile.growth),
						yield = GardenRules.yield(profile.id),
						tier = tierOf(profile.seed),
					}),
					tierOf(profile.seed),
					{
						{
							text = Text.get("Ui.Garden.Plant"),
							onClick = function()
								Net.get("RequestGarden"):FireServer("Plant", slot, profile.id)
							end,
						},
					},
					90
				)
			end
		end
	end
end

function GardenController:Start()
	local gui = Ui.screen("Garden047", 6)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local stations = Stations.new(gui)

	local homeBody = stations:window("Greenhouse", Text.get("Ui.Garden.HomeTitle"), Vector2.new(640, 420))
	local homeNote = Ui.label(homeBody, Text.get("Ui.Garden.HomeNote"), UDim2.new(1, 0, 0, 34), UDim2.new(), 12)
	homeNote.TextColor3 = Ui.Colors.Muted
	local homeList = Ui.list(homeBody, UDim2.new(1, 0, 1, -40), UDim2.fromOffset(0, 40))

	local function refresh()
		if stations:isOpen("Greenhouse") then
			fill(homeList)
		end
	end

	stations:start()
	Net.get("ProfessionSnapshot").OnClientEvent:Connect(function(s)
		snapshot = s
		receivedAt = os.clock()
		fill(homeList)
	end)
	Net.get("RequestProfessionSnapshot"):FireServer()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 1 then
			elapsed = 0
			refresh()
		end
	end)
end

return GardenController
