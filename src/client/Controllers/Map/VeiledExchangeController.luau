--!strict
-- Veiled Exchange window (0.46 WP16, M10.19-M10.21). Display + intent only:
-- the server sends VeiledStock when you open the Nameless Merchant (or the
-- restricted contact); Buy sends RequestVeiledBuy(window, index) and the
-- server re-checks reach, window, stock and gold. Buying turns a Ghost Red.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Text = require(ReplicatedStorage.Shared.Util.Text)

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local VeiledExchangeController = {}

function VeiledExchangeController:Init(_registry) end

function VeiledExchangeController:Start()
	local gui = Ui.screen("VeiledExchange", 30)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local panel = Ui.panel(gui, UDim2.fromOffset(400, 380), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	panel.Visible = false
	local title = Ui.label(
		panel,
		Text.get("Ui.VeiledExchange.NamelessMerchant"),
		UDim2.new(1, -24, 0, 26),
		UDim2.fromOffset(12, 8),
		18
	)
	title.Font = Enum.Font.GothamBold
	local note = Ui.label(
		panel,
		Text.get("Ui.VeiledExchange.BankedGoldWhatYou"),
		UDim2.new(1, -24, 0, 34),
		UDim2.fromOffset(12, 36),
		12
	)
	note.TextWrapped = true
	note.TextXAlignment = Enum.TextXAlignment.Left
	local list = Ui.list(panel, UDim2.new(1, -24, 1, -130), UDim2.fromOffset(12, 74))
	local close = Ui.button(panel, Text.get("Ui.VeiledExchange.Close"), UDim2.fromOffset(120, 36), function()
		panel.Visible = false
	end)
	close.Position = UDim2.new(1, -132, 1, -46)
	local timer = Ui.label(panel, "", UDim2.fromOffset(220, 36), UDim2.new(0, 12, 1, -46), 12)
	timer.TextXAlignment = Enum.TextXAlignment.Left
	local closesAt = 0

	Net.get("VeiledStock").OnClientEvent:Connect(function(snapshot: any)
		Ui.clearRows(list)
		closesAt = snapshot.closesAt
		for _, offer in snapshot.offers do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -8, 0, 40)
			row.BackgroundTransparency = 1
			row.Parent = list
			local text = Text.format(
				"Ui.VeiledExchange.Gold",
				{ value = if offer.rare then "[Rare] " else "", name = offer.name, price = offer.price }
			)
			local label = Ui.label(row, text, UDim2.new(1, -110, 1, 0), UDim2.fromOffset(0, 0), 13)
			label.TextXAlignment = Enum.TextXAlignment.Left
			if offer.left > 0 then
				local buy = Ui.button(row, Text.get("Ui.VeiledExchange.Buy"), UDim2.fromOffset(96, 34), function()
					Net.get("RequestVeiledBuy"):FireServer(snapshot.window, offer.index)
				end)
				buy.Position = UDim2.new(1, -100, 0, 3)
			else
				local sold = Ui.label(
					row,
					Text.get("Ui.VeiledExchange.Sold"),
					UDim2.fromOffset(96, 34),
					UDim2.new(1, -100, 0, 3),
					13
				)
				sold.TextTransparency = 0.4
			end
		end
		panel.Visible = true
	end)
	task.spawn(function()
		while true do
			if panel.Visible then
				local left = math.max(0, closesAt - workspace:GetServerTimeNow())
				timer.Text = if left > 0
					then Text.get("Ui.VeiledExchange.TheMerchantWillMove")
					else Text.get("Ui.VeiledExchange.TheMerchantHasMoved")
			end
			task.wait(1)
		end
	end)
end

return VeiledExchangeController
