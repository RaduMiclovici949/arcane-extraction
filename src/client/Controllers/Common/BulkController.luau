--!strict
-- Bulk actions and View All Storage on screen (0.46 WP16: FD42.27.a-c,
-- QOL.8-QOL.11, QOL.4.c, M8.9, FD42.35.b). Display + intent only; the server
-- quotes and decides (BulkService).
--   Open("Storage")  every container (stash, Eternal Vault, chests): pick a
--                    source, tick items, then Move to a target or Salvage
--   BulkOpen("Sell") a merchant's "Choose items": tick bag items to sell
--   Quote -> exact preview (count, gold / materials, room after, skipped
--   items with reasons) -> Confirm sends the quoted version; Cancel sends
--   nothing (zero changes). A changed quote must be confirmed again.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local ItemUi = require(script.Parent.Parent.Parent.Util.ItemUi)

local LocalPlayer = Players.LocalPlayer

local BulkController = {}

local inventory: any
local openFn: ((string) -> ())? = nil

function BulkController:Init(registry)
	inventory = registry.InventoryController
end

-- Opens the window ("Storage" in hubs; "Sell" is opened by the server).
function BulkController:Open(mode: string)
	if openFn then
		openFn(mode)
	end
end

function BulkController:Start()
	local gui = Ui.screen("Bulk", 15)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	local panel = Ui.panel(gui, UDim2.fromOffset(560, 430), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	panel.Visible = false
	local title = Ui.label(panel, "", UDim2.new(1, -120, 0, 28), UDim2.fromOffset(10, 6), 18)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local list = Ui.list(panel, UDim2.fromOffset(300, 300), UDim2.fromOffset(10, 76))
	local preview = Ui.label(panel, "", UDim2.fromOffset(230, 250), UDim2.fromOffset(320, 76), 13)
	preview.TextWrapped = true
	preview.TextXAlignment = Enum.TextXAlignment.Left
	preview.TextYAlignment = Enum.TextYAlignment.Top

	local mode = "Storage"
	local containers: { any } = {}
	local sourceIndex, targetIndex = 1, 2
	local selected: { [string]: boolean } = {}
	local current: any = nil -- the quote on screen
	local pendingAction: string? = nil

	local function source(): any?
		return containers[sourceIndex]
	end
	local function target(): any?
		return containers[targetIndex]
	end
	local function chosen(): { string }
		local uids = {}
		local from = source()
		for _, item in (from and from.items) or {} do
			if selected[item.uid] then
				table.insert(uids, item.uid)
			end
		end
		return uids
	end

	local render: () -> ()
	local function clearQuote()
		current = nil
		preview.Text = Text.get("Ui.Bulk.TickItemsThenAsk")
	end

	local sourceButton: TextButton
	sourceButton = Ui.button(panel, Text.get("Ui.Bulk.Source"), UDim2.fromOffset(140, 28), function()
		if mode == "Storage" and #containers > 0 then
			sourceIndex = sourceIndex % #containers + 1
			if targetIndex == sourceIndex then
				targetIndex = targetIndex % #containers + 1
			end
			selected = {}
			clearQuote()
			render()
		end
	end)
	sourceButton.Position = UDim2.fromOffset(10, 40)
	local allButton = Ui.button(panel, Text.get("Ui.Bulk.All"), UDim2.fromOffset(60, 28), function()
		for _, item in (source() or { items = {} }).items do
			selected[item.uid] = true
		end
		clearQuote()
		render()
	end)
	allButton.Position = UDim2.fromOffset(156, 40)
	local noneButton = Ui.button(panel, Text.get("Ui.Bulk.None"), UDim2.fromOffset(60, 28), function()
		selected = {}
		clearQuote()
		render()
	end)
	noneButton.Position = UDim2.fromOffset(220, 40)

	local function ask(action: string)
		local uids = chosen()
		if #uids == 0 then
			preview.Text = Text.get("Ui.Bulk.SelectAtLeastOne")
			return
		end
		pendingAction = action
		local from, to = source(), target()
		Net.get("RequestBulkQuote")
			:FireServer(action, uids, from and from.id or nil, if action == "Move" and to then to.id else nil)
	end
	local targetButton: TextButton
	targetButton = Ui.button(panel, Text.get("Ui.Bulk.Target"), UDim2.fromOffset(150, 28), function()
		if #containers > 1 then
			repeat
				targetIndex = targetIndex % #containers + 1
			until targetIndex ~= sourceIndex
			clearQuote()
			render()
		end
	end)
	targetButton.Position = UDim2.fromOffset(320, 340)
	local moveButton = Ui.button(panel, Text.get("Ui.Bulk.QuoteMove"), UDim2.fromOffset(110, 28), function()
		ask("Move")
	end)
	moveButton.Position = UDim2.fromOffset(440, 340)
	local salvageButton = Ui.button(panel, Text.get("Ui.Bulk.QuoteSalvage"), UDim2.fromOffset(150, 28), function()
		ask("Salvage")
	end)
	salvageButton.Position = UDim2.fromOffset(320, 306)
	local sellButton = Ui.button(panel, Text.get("Ui.Bulk.QuoteSale"), UDim2.fromOffset(150, 28), function()
		ask("Sell")
	end)
	sellButton.Position = UDim2.fromOffset(320, 340)
	local confirmButton = Ui.button(panel, Text.get("Ui.Bulk.Confirm"), UDim2.fromOffset(110, 30), function()
		if current and not current.blocked then
			local uids = {}
			for _, line in current.lines do
				table.insert(uids, line.uid)
			end
			Net.get("RequestBulkCommit")
				:FireServer(current.action, uids, current.version, current.extra.from, current.extra.to)
		end
	end, Ui.Colors.Good)
	confirmButton.Position = UDim2.fromOffset(320, 384)
	local cancelButton = Ui.button(panel, Text.get("Ui.Bulk.Cancel"), UDim2.fromOffset(110, 30), function()
		-- QOL.11: cancelling sends nothing, so nothing changes
		clearQuote()
		render()
	end)
	cancelButton.Position = UDim2.fromOffset(440, 384)
	local close = Ui.button(panel, Text.get("Ui.Bulk.Close"), UDim2.fromOffset(90, 28), function()
		panel.Visible = false
		clearQuote()
	end)
	close.Position = UDim2.new(1, -100, 0, 6)

	render = function()
		Ui.clearRows(list)
		local from = source()
		local storage = mode == "Storage"
		title.Text = if storage then Text.get("Ui.Bulk.AllStorage") else Text.get("Ui.Bulk.SellToMerchant")
		sourceButton.Text = if from
			then `{from.label} {#from.items}/{from.capacity or "-"}`
			else Text.get("Ui.Bulk.Nothing")
		local to = target()
		targetButton.Visible = storage and #containers > 1
		targetButton.Text = if to
			then Text.format("Ui.Bulk.To", { label = to.label, itemsCount = #to.items, capacity = to.capacity })
			else Text.get("Ui.Bulk.NoTarget")
		moveButton.Visible = storage and #containers > 1
		salvageButton.Visible = storage and from ~= nil and from.id == "Stash"
		sellButton.Visible = not storage
		confirmButton.Visible = current ~= nil and current.blocked == nil
		cancelButton.Visible = current ~= nil
		for i, item in (from and from.items) or {} do
			local mark = if selected[item.uid] then "[x] " else "[ ] "
			local prefix = (if item.lk then "[L] " else "") .. (if item.bound then "(bound) " else "")
			ItemUi.row(list, i, mark .. prefix .. ItemUi.name(item), ItemUi.colorOf(item), {
				{
					text = if selected[item.uid] then "Untick" else "Tick",
					onClick = function()
						selected[item.uid] = not selected[item.uid]
						clearQuote()
						render()
					end,
				},
			})
		end
	end

	local function describe(q: any): string
		local lines = { `{q.action}: {#q.lines} item(s)` }
		if q.action == "Sell" then
			table.insert(lines, `You get {q.extra.gold or 0} carried gold (bank it by extracting).`)
			if q.extra.sets and q.extra.sets ~= "" then
				table.insert(lines, `Set bonus: {q.extra.sets}`)
			end
			if q.extra.turnsRed then
				table.insert(lines, "Selling turns you Red.")
			end
		elseif q.action == "Salvage" then
			local parts = {}
			for material, count in q.extra.materials or {} do
				table.insert(parts, `{count} {material}`)
			end
			table.sort(parts)
			table.insert(lines, `You get {table.concat(parts, ", ")}`)
		elseif q.action == "Move" then
			table.insert(
				lines,
				`{q.extra.from}: {q.extra.fromAfter} after · {q.extra.to}: {q.extra.toAfter}/{q.extra.toCapacity} after`
			)
		end
		if #q.protected > 0 then
			table.insert(lines, "Skipped:")
			for _, skipped in q.protected do
				table.insert(lines, `  {ItemUi.name({ id = skipped.id })}: {skipped.reason}`)
			end
		end
		if q.missing > 0 then
			table.insert(lines, `{q.missing} selected item(s) are gone.`)
		end
		if q.blocked then
			table.insert(lines, `Can't do this: {q.blocked}.`)
		end
		return table.concat(lines, "\n")
	end

	Net.get("BulkQuote").OnClientEvent:Connect(function(q: any)
		if not panel.Visible or (pendingAction and q.action ~= pendingAction) then
			return
		end
		current = q
		preview.Text = describe(q)
		render()
	end)
	Net.get("StorageOverview").OnClientEvent:Connect(function(view: any)
		if mode ~= "Storage" then
			return
		end
		containers = view.containers or {}
		sourceIndex = math.clamp(sourceIndex, 1, math.max(1, #containers))
		targetIndex = if #containers > 1 and targetIndex == sourceIndex
			then sourceIndex % #containers + 1
			else targetIndex
		targetIndex = math.clamp(targetIndex, 1, math.max(1, #containers))
		render()
	end)
	local function refreshSell()
		local snapshot = inventory and inventory:Get()
		containers = { { id = "Bag", label = "Bag", items = snapshot and snapshot.carried or {}, capacity = nil } }
		sourceIndex = 1
		render()
	end
	Net.get("BulkDone").OnClientEvent:Connect(function(action: string)
		selected = {}
		clearQuote()
		if action == "Sell" then
			panel.Visible = false
		else
			Net.get("RequestStorageOverview"):FireServer()
		end
		render()
	end)
	Net.get("BulkOpen").OnClientEvent:Connect(function(action: string)
		if action == "Sell" then
			mode = "Sell"
			selected = {}
			clearQuote()
			panel.Visible = true
			refreshSell()
		end
	end)
	if inventory then
		inventory:OnChanged(function()
			if panel.Visible and mode == "Sell" then
				refreshSell()
			end
		end)
	end
	openFn = function(newMode: string)
		mode = newMode
		selected = {}
		clearQuote()
		panel.Visible = true
		if newMode == "Storage" then
			Net.get("RequestStorageOverview"):FireServer()
		end
		render()
	end
end

return BulkController
