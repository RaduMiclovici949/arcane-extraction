--!strict
-- Authored site counter window (0.47 E closure OB-E-20, FieldKit047 flag).
-- Display + intent only: the server sends SiteCounterStock when you open a
-- site counter (or talk to its keeper on duty); Buy sends
-- RequestSiteCounterBuy(counterId, index) and the server re-checks the
-- counter, reach, your state, bag space and gold. Legal for Ghosts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local SiteCounterController = {}

function SiteCounterController:Init(_registry) end

function SiteCounterController:Start()
	local gui = Ui.screen("SiteCounter", 30)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local panel = Ui.panel(gui, UDim2.fromOffset(400, 300), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	panel.Visible = false
	local title = Ui.label(panel, "", UDim2.new(1, -24, 0, 26), UDim2.fromOffset(12, 8), 18)
	title.Font = Enum.Font.GothamBold
	local note = Ui.label(panel, "", UDim2.new(1, -24, 0, 34), UDim2.fromOffset(12, 36), 12)
	note.TextWrapped = true
	note.TextXAlignment = Enum.TextXAlignment.Left
	local list = Ui.list(panel, UDim2.new(1, -24, 1, -130), UDim2.fromOffset(12, 74))
	local close = Ui.button(panel, Text.get("Ui.SiteCounter.Close"), UDim2.fromOffset(120, 36), function()
		panel.Visible = false
	end)
	close.Position = UDim2.new(1, -132, 1, -46)

	Net.get("SiteCounterStock").OnClientEvent:Connect(function(snapshot: any)
		if type(snapshot) ~= "table" or type(snapshot.offers) ~= "table" then
			return
		end
		Ui.clearRows(list)
		title.Text = Text.format("Ui.SiteCounter.Title", { site = snapshot.site, keeper = snapshot.keeper })
		note.Text = Text.get("Ui.SiteCounter.Note")
		for _, offer in snapshot.offers do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -8, 0, 40)
			row.BackgroundTransparency = 1
			row.Parent = list
			local text = Text.format("Ui.SiteCounter.Offer", { name = offer.name, price = offer.price })
			local label = Ui.label(row, text, UDim2.new(1, -110, 1, 0), UDim2.fromOffset(0, 0), 13)
			label.TextXAlignment = Enum.TextXAlignment.Left
			local buy = Ui.button(row, Text.get("Ui.SiteCounter.Buy"), UDim2.fromOffset(96, 34), function()
				Net.get("RequestSiteCounterBuy"):FireServer(snapshot.counterId, offer.index)
			end)
			buy.Position = UDim2.new(1, -100, 0, 3)
		end
		panel.Visible = true
	end)
end

return SiteCounterController
