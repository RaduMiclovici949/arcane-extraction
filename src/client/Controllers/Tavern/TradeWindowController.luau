--!strict
-- Two-sided trade window, trade requests and gifts (0.46 GC.F.7, GC.F.8,
-- GC.F.11). Display + intent only: the server reads both offers from the
-- stashes, numbers every revision and decides; Confirm sends the revision
-- you looked at, so a change you didn't see can never be confirmed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local ItemRules = require(Shared.Util.ItemRules)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local TradeWindowController = {}

local function itemText(item: any): string
	local template = Items[item.id]
	local name = if template then template.displayName else item.id
	local enh = if item.enh and item.enh > 0 then ` +{item.enh}` else ""
	return `{name}{enh} (T{item.tier or 1}{if item.rarity then ", " .. item.rarity else ""}) ~{item.value or 0} g`
end

function TradeWindowController:Init(_registry) end

function TradeWindowController:Start()
	local gui = Ui.screen("TradeWindow", 35)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	local stash: { any } = {}
	Net.get("InventorySnapshot").OnClientEvent:Connect(function(snapshot: any)
		stash = snapshot and snapshot.stash or {}
	end)

	-- incoming request / gift popup
	local popup = Ui.panel(gui, UDim2.fromOffset(380, 140), UDim2.new(0.5, 0, 0, 90), Vector2.new(0.5, 0))
	popup.Visible = false
	local popupText = Ui.label(popup, "", UDim2.new(1, -20, 0, 70), UDim2.fromOffset(10, 8), 14)
	popupText.TextWrapped = true
	local onYes: (() -> ())? = nil
	local onNo: (() -> ())? = nil
	local yes = Ui.button(popup, Text.get("Ui.TradeWindow.Accept"), UDim2.fromOffset(160, 36), function()
		popup.Visible = false
		if onYes then
			onYes()
		end
	end, Ui.Colors.Good)
	yes.Position = UDim2.new(0, 10, 1, -46)
	local no = Ui.button(popup, Text.get("Ui.TradeWindow.Decline"), UDim2.fromOffset(160, 36), function()
		popup.Visible = false
		if onNo then
			onNo()
		end
	end)
	no.Position = UDim2.new(1, -170, 1, -46)
	local function ask(text: string, accept: () -> (), decline: () -> ())
		popupText.Text = text
		onYes, onNo = accept, decline
		popup.Visible = true
	end
	Net.get("TradeRequest").OnClientEvent:Connect(function(fromId: number, fromName: string)
		ask(Text.format("Ui.TradeWindow.WantsToTradeWith", { fromName = fromName }), function()
			Net.get("RequestTradeRespond"):FireServer(fromId, true)
		end, function()
			Net.get("RequestTradeRespond"):FireServer(fromId, false)
		end)
	end)
	Net.get("GiftOffer").OnClientEvent:Connect(function(gift: any)
		ask(
			Text.format("Ui.TradeWindow.OffersYouAGift", { from = gift.from, itemText = itemText(gift.item) }),
			function()
				Net.get("RequestGiftRespond"):FireServer(gift.giftId, true)
			end,
			function()
				Net.get("RequestGiftRespond"):FireServer(gift.giftId, false)
			end
		)
	end)

	-- the trade window
	local panel = Ui.panel(gui, UDim2.fromOffset(640, 440), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	panel.Visible = false
	local title =
		Ui.label(panel, Text.get("Ui.TradeWindow.Trade"), UDim2.new(1, -20, 0, 24), UDim2.fromOffset(10, 6), 18)
	title.Font = Enum.Font.GothamBold
	local mineList = Ui.list(panel, UDim2.new(0.5, -15, 0, 170), UDim2.fromOffset(10, 36))
	local theirList = Ui.list(panel, UDim2.new(0.5, -15, 0, 170), UDim2.new(0.5, 5, 0, 36))
	local stashList = Ui.list(panel, UDim2.new(0.5, -15, 0, 150), UDim2.fromOffset(10, 212))
	local warnings = Ui.label(panel, "", UDim2.new(0.5, -15, 0, 110), UDim2.new(0.5, 5, 0, 212), 13, Ui.Colors.Gold)
	warnings.TextWrapped = true
	warnings.TextYAlignment = Enum.TextYAlignment.Top
	warnings.TextXAlignment = Enum.TextXAlignment.Left
	local goldBox = Instance.new("TextBox")
	goldBox.Size = UDim2.fromOffset(140, 30)
	goldBox.Position = UDim2.new(0.5, 5, 0, 326)
	goldBox.PlaceholderText = Text.get("Ui.TradeWindow.YourGold")
	goldBox.Text = ""
	goldBox.ClearTextOnFocus = false
	goldBox.BackgroundColor3 = Ui.Colors.PanelLight
	goldBox.TextColor3 = Ui.Colors.Text
	goldBox.Parent = panel

	local view: any = nil
	local offered: { string } = {}
	local gold = 0
	local function send()
		if view then
			Net.get("RequestTradeSet"):FireServer(view.id, offered, gold)
		end
	end
	goldBox.FocusLost:Connect(function()
		local n = tonumber(goldBox.Text)
		gold = if n and n >= 0 and n % 1 == 0 then n else 0
		send()
	end)
	local confirm = Ui.button(panel, Text.get("Ui.TradeWindow.Confirm"), UDim2.fromOffset(200, 40), function()
		if view then
			Net.get("RequestTradeConfirm"):FireServer(view.id, view.rev)
		end
	end, Ui.Colors.Good)
	confirm.Position = UDim2.new(1, -420, 1, -50)
	local cancel = Ui.button(panel, Text.get("Ui.TradeWindow.Cancel"), UDim2.fromOffset(200, 40), function()
		if view then
			Net.get("RequestTradeClose"):FireServer(view.id)
		end
	end)
	cancel.Position = UDim2.new(1, -210, 1, -50)

	local giftTarget: number? = nil
	local function renderStash()
		Ui.clearRows(stashList)
		for _, item in stash do
			if ItemRules.tradeBlockReason(item) == nil and not table.find(offered, item.uid) then
				local rowFrame = Instance.new("Frame")
				rowFrame.BackgroundTransparency = 1
				rowFrame.Size = UDim2.new(1, -8, 0, 26)
				rowFrame.Parent = stashList
				local label = Ui.label(rowFrame, itemText(item), UDim2.new(1, -70, 1, 0), UDim2.new(), 12)
				label.TextXAlignment = Enum.TextXAlignment.Left
				label.TextTruncate = Enum.TextTruncate.AtEnd
				local add = Ui.button(
					rowFrame,
					if giftTarget then Text.get("Ui.TradeWindow.Gift") else Text.get("Ui.TradeWindow.Add"),
					UDim2.fromOffset(64, 24),
					function()
						if giftTarget then
							Net.get("RequestGift"):FireServer(giftTarget, item.uid)
							giftTarget = nil
							panel.Visible = false
						else
							table.insert(offered, item.uid)
							send()
						end
					end
				)
				add.Position = UDim2.new(1, -66, 0, 1)
			end
		end
	end

	local function render()
		if not view then
			return
		end
		title.Text = Text.format("Ui.TradeWindow.TradeWithRevision", { name = view.them.name, rev = view.rev })
		Ui.clearRows(mineList)
		Ui.clearRows(theirList)
		local function side(list: ScrollingFrame, offer: any, mine: boolean)
			Ui.label(
				list,
				`{if mine then "You give" else "You get"}{if offer.confirmed then " · CONFIRMED" else ""}`,
				UDim2.new(1, -8, 0, 22),
				UDim2.new(),
				14,
				if offer.confirmed then Ui.Colors.Good else nil
			)
			for _, item in offer.items do
				local rowFrame = Instance.new("Frame")
				rowFrame.BackgroundTransparency = 1
				rowFrame.Size = UDim2.new(1, -8, 0, 24)
				rowFrame.Parent = list
				local label =
					Ui.label(rowFrame, itemText(item), UDim2.new(1, if mine then -70 else 0, 1, 0), UDim2.new(), 12)
				label.TextXAlignment = Enum.TextXAlignment.Left
				label.TextTruncate = Enum.TextTruncate.AtEnd
				if mine then
					local remove = Ui.button(
						rowFrame,
						Text.get("Ui.TradeWindow.Remove"),
						UDim2.fromOffset(64, 22),
						function()
							local index = table.find(offered, item.uid)
							if index then
								table.remove(offered, index)
								send()
							end
						end
					)
					remove.Position = UDim2.new(1, -66, 0, 1)
				end
			end
			Ui.label(
				list,
				Text.format("Ui.TradeWindow.Gold", { gold = offer.gold }),
				UDim2.new(1, -8, 0, 22),
				UDim2.new(),
				13,
				Ui.Colors.Gold
			)
		end
		side(mineList, view.me, true)
		side(theirList, view.them, false)
		warnings.Text = table.concat(view.warnings or {}, "\n")
		confirm.Text = if view.me.confirmed
			then Text.get("Ui.TradeWindow.WaitingForThem")
			else Text.format("Ui.TradeWindow.ConfirmRevision", { rev = view.rev })
		renderStash()
	end

	Net.get("TradeSession").OnClientEvent:Connect(function(snapshot: any)
		if snapshot.closed then
			if view and view.id == snapshot.id then
				view = nil
				panel.Visible = false
				offered, gold = {}, 0
				goldBox.Text = ""
			end
			if snapshot.reason then
				popupText.Text = snapshot.reason
			end
			return
		end
		if not view or view.id ~= snapshot.id then
			offered, gold = {}, 0
			goldBox.Text = ""
		end
		view = snapshot
		-- keep the local list in step with what the server accepted
		offered = {}
		for _, item in snapshot.me.items do
			table.insert(offered, item.uid)
		end
		gold = snapshot.me.gold
		giftTarget = nil
		panel.Visible = true
		render()
	end)

	-- Gift: the Social tab sets a client-only attribute with the target
	LocalPlayer:GetAttributeChangedSignal("GiftTarget"):Connect(function()
		local target = LocalPlayer:GetAttribute("GiftTarget")
		if typeof(target) ~= "number" then
			return
		end
		LocalPlayer:SetAttribute("GiftTarget", nil)
		if view then
			return -- finish the open trade first
		end
		giftTarget = target
		title.Text = Text.get("Ui.TradeWindow.ChooseAGiftLevel")
		Ui.clearRows(mineList)
		Ui.clearRows(theirList)
		warnings.Text = Text.get("Ui.TradeWindow.GiftsAreFinalThe")
		panel.Visible = true
		renderStash()
	end)
	local closeGift = cancel
	closeGift.MouseButton1Click:Connect(function()
		if giftTarget then
			giftTarget = nil
			panel.Visible = false
		end
	end)
end

return TradeWindowController
