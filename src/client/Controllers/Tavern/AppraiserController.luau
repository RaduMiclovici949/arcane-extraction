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
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Appraisal = require(Shared.Util.Appraisal)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local ItemUi = require(script.Parent.Parent.Parent.Util.ItemUi)
local Stations = require(script.Parent.Parent.Parent.Util.Stations)

local AppraiserController = {}

local InventoryController: any

local function reportText(report: any): string
	local lines = {
		Text.format("Ui.Appraiser.Header", { name = report.name, rarity = report.rarity }),
	}
	if report.identified == true then -- 0.47 E OB-E-22: a mysterious find revealed
		table.insert(lines, 1, Text.get("Ui.Appraiser.Identified"))
	end
	if type(report.condition) == "string" then
		table.insert(
			lines,
			Text.format(
				"Ui.Appraiser.Condition",
				{ condition = report.condition, multiplier = report.conditionMultiplier or 1 }
			)
		)
	end
	table.insert(
		lines,
		if type(report.merchantValue) == "number"
			then Text.format("Ui.Appraiser.Value", { value = report.merchantValue })
			else Text.get("Ui.Appraiser.NoValue")
	)
	table.insert(lines, Text.get(if report.tradable then "Ui.Appraiser.Tradable" else "Ui.Appraiser.NotTradable"))
	if type(report.curse) == "string" then
		table.insert(lines, report.curse)
	end
	for _, line in (if type(report.certificate) == "table" then report.certificate else {}) :: { any } do
		if type(line) == "string" then
			table.insert(lines, line)
		end
	end
	if type(report.collection) == "string" then
		table.insert(lines, Text.format("Ui.Appraiser.Collection", { collection = report.collection }))
	end
	if type(report.lore) == "string" then
		table.insert(lines, report.lore)
	end
	if type(report.lens) == "string" then
		table.insert(lines, Text.format("Ui.Appraiser.LensUsed", { lens = report.lens }))
	end
	return table.concat(lines, "\n")
end

function AppraiserController:Init(registry)
	InventoryController = registry.InventoryController
end

function AppraiserController:Start()
	local gui = Ui.screen("Appraiser", 6)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local stations = Stations.new(gui)
	local body = stations:window("Appraiser", Text.get("Ui.Appraiser.Title"), Vector2.new(520, 440))
	local result = Ui.label(body, Text.get("Ui.Appraiser.Intro"), UDim2.new(1, 0, 0, 120), UDim2.fromOffset(0, 0), 12)
	result.TextYAlignment = Enum.TextYAlignment.Top
	local rows = Ui.list(body, UDim2.new(1, 0, 1, -128), UDim2.fromOffset(0, 126))

	local function refresh()
		Ui.clearRows(rows)
		if not FeatureFlags.isEnabled("RareProvenance") then
			Ui.label(rows, Text.get("Ui.Appraiser.Closed"), UDim2.new(1, -8, 0, 22), nil, 14)
			return
		end
		local snapshot = InventoryController:Get()
		local items: { any } = {}
		for _, item in (if snapshot then snapshot.stash else {}) :: { any } do
			if not Appraisal.refusal(item) then
				table.insert(items, item)
			end
		end
		-- unidentified finds first (0.47 E OB-E-22), then certified finds, then by name
		table.sort(items, function(a, b)
			if (a.u == true) ~= (b.u == true) then
				return a.u == true
			end
			local ca, cb = type(a.pv) == "table", type(b.pv) == "table"
			if ca ~= cb then
				return ca
			end
			return ItemUi.name(a) < ItemUi.name(b)
		end)
		local stash = if snapshot then snapshot.stash else {}
		local lenses = FeatureFlags.isEnabled("SpecialLoot047")
		for index, item in items do
			local uid = item.uid
			local buttons = {
				{
					text = Text.format("Ui.Appraiser.Button", { fee = Appraisal.fee(item) }),
					onClick = function()
						Net.get("RequestAppraise"):FireServer(uid)
					end,
				},
			}
			-- 0.47 E: a lens in the stash that covers this item (the server picks it)
			if lenses and Appraisal.lensFor(stash, item) then
				table.insert(buttons, {
					text = Text.get("Ui.Appraiser.LensButton"),
					onClick = function()
						Net.get("RequestAppraise"):FireServer(uid, true)
					end,
				})
			end
			ItemUi.row(rows, index, ItemUi.name(item), ItemUi.colorOf(item), buttons, 96)
		end
	end
	InventoryController:OnChanged(function()
		refresh()
	end)
	Net.get("AppraisalReport").OnClientEvent:Connect(function(report: any)
		if type(report) == "table" and type(report.name) == "string" then
			result.Text = reportText(report)
		end
	end)
	refresh()
	stations:start()
end

return AppraiserController
