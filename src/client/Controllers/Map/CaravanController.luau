--!strict
-- Supply caravan window (0.47 E03, Caravans047 flag). Display + intent only:
-- the server sends CaravanStock when you open a caravan wagon or its public
-- fallback supply; Buy sends RequestCaravanBuy(tripId, index) and the server
-- re-checks reach, stop, stock, your share, bag space and gold. Legal for
-- Ghosts (no crime).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Text = require(ReplicatedStorage.Shared.Util.Text)

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local CaravanController = {}

function CaravanController:Init(_registry) end

function CaravanController:Start()
	local gui = Ui.screen("Caravan", 30)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local panel = Ui.panel(gui, UDim2.fromOffset(400, 380), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	panel.Visible = false
	local title = Ui.label(panel, "", UDim2.new(1, -24, 0, 26), UDim2.fromOffset(12, 8), 18)
	title.Font = Enum.Font.GothamBold
	local note = Ui.label(panel, "", UDim2.new(1, -24, 0, 34), UDim2.fromOffset(12, 36), 12)
	note.TextWrapped = true
	note.TextXAlignment = Enum.TextXAlignment.Left
	local list = Ui.list(panel, UDim2.new(1, -24, 1, -130), UDim2.fromOffset(12, 74))
	local close = Ui.button(panel, Text.get("Ui.Caravan.Close"), UDim2.fromOffset(120, 36), function()
		panel.Visible = false
	end)
	close.Position = UDim2.new(1, -132, 1, -46)
	local status = Ui.label(panel, "", UDim2.fromOffset(240, 36), UDim2.new(0, 12, 1, -46), 12)
	status.TextXAlignment = Enum.TextXAlignment.Left

	Net.get("CaravanStock").OnClientEvent:Connect(function(snapshot: any)
		Ui.clearRows(list)
		title.Text = if snapshot.fallback
			then Text.format("Ui.Caravan.SupplyTitle", { name = snapshot.name })
			else snapshot.name
		note.Text = Text.get("Ui.Caravan.Note")
		status.Text = Text.format(
			"Ui.Caravan.Left",
			{ left = snapshot.left, mine = snapshot.mine, perPlayer = snapshot.perPlayer }
		)
		local open = snapshot.selling and snapshot.left > 0 and snapshot.mine < snapshot.perPlayer
		for _, offer in snapshot.offers do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -8, 0, 40)
			row.BackgroundTransparency = 1
			row.Parent = list
			local text = Text.format("Ui.Caravan.Offer", { name = offer.name, price = offer.price })
			local label = Ui.label(row, text, UDim2.new(1, -110, 1, 0), UDim2.fromOffset(0, 0), 13)
			label.TextXAlignment = Enum.TextXAlignment.Left
			if open then
				local buy = Ui.button(row, Text.get("Ui.Caravan.Buy"), UDim2.fromOffset(96, 34), function()
					Net.get("RequestCaravanBuy"):FireServer(snapshot.tripId, offer.index)
				end)
				buy.Position = UDim2.new(1, -100, 0, 3)
			end
		end
		panel.Visible = true
	end)
end

return CaravanController
