--!strict
-- 0.47 F professions: the service desk window (flag Professions047). Display +
-- intent only. The server sends ServiceDeskStock when you open a site desk /
-- talk to its keeper on duty (Map: ServiceDeskService, bag items) or open a
-- home Workshop's Restoration (Neighborhood: GardenService, stash items,
-- founder FA-0.47-11):
--   * material sinks: Deliver -> RequestMaterialSink(sinkId)
--   * restoration: Restore -> RequestRestore(profileId, uid)
-- The server re-checks reach, state, items, fee and the receipts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local ServiceDeskController = {}

function ServiceDeskController:Init(_registry) end

local function row(list: Instance, text: string, button: string?, enabled: boolean, onClick: (() -> ())?)
	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(1, -8, 0, 46)
	frame.BackgroundTransparency = 1
	frame.Parent = list
	local label = Ui.label(frame, text, UDim2.new(1, -116, 1, 0), UDim2.fromOffset(0, 0), 12)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	if button and onClick then
		local b = Ui.button(frame, button, UDim2.fromOffset(104, 36), onClick)
		b.Position = UDim2.new(1, -106, 0, 5)
		b.AutoButtonColor = enabled
		if not enabled then
			b.BackgroundTransparency = 0.6
		end
	end
end

function ServiceDeskController:Start()
	local gui = Ui.screen("ServiceDesk047", 30)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local panel = Ui.panel(gui, UDim2.fromOffset(520, 420), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	panel.Visible = false
	local title = Ui.label(panel, "", UDim2.new(1, -24, 0, 26), UDim2.fromOffset(12, 8), 18)
	title.Font = Enum.Font.GothamBold
	local note = Ui.label(panel, "", UDim2.new(1, -24, 0, 34), UDim2.fromOffset(12, 36), 12)
	note.TextWrapped = true
	note.TextXAlignment = Enum.TextXAlignment.Left
	local list = Ui.list(panel, UDim2.new(1, -24, 1, -130), UDim2.fromOffset(12, 74))
	local close = Ui.button(panel, Text.get("Ui.ServiceDesk.Close"), UDim2.fromOffset(120, 36), function()
		panel.Visible = false
	end)
	close.Position = UDim2.new(1, -132, 1, -46)

	Net.get("ServiceDeskStock").OnClientEvent:Connect(function(stock: any)
		if type(stock) ~= "table" or type(stock.sinks) ~= "table" or type(stock.restore) ~= "table" then
			return
		end
		Ui.clearRows(list)
		title.Text = if stock.keeper
			then Text.format("Ui.ServiceDesk.TitleKeeper", { site = stock.site, keeper = stock.keeper })
			else tostring(stock.site)
		note.Text = Text.get(if stock.where == "workshop" then "Ui.ServiceDesk.WorkshopNote" else "Ui.ServiceDesk.Note")
		for _, sink in stock.sinks do
			local text = Text.format("Ui.ServiceDesk.Sink", {
				action = sink.action,
				have = sink.have,
				need = sink.need,
				xp = sink.xp,
				rep = sink.reputation,
			})
			if sink.done then
				row(list, `{text}  ·  {Text.get("Ui.ServiceDesk.DoneToday")}`, nil, false, nil)
			else
				row(list, text, Text.get("Ui.ServiceDesk.Deliver"), sink.have >= sink.need, function()
					Net.get("RequestMaterialSink"):FireServer(sink.id)
				end)
			end
		end
		for _, r in stock.restore do
			local text = Text.format("Ui.ServiceDesk.Restore", {
				item = r.item,
				from = r.condition,
				to = r.next or "-",
				fee = r.fee,
				input = r.input,
				have = r.inputHave,
				need = r.inputNeed,
			})
			if r.why then
				text ..= `  ·  {r.why}`
			end
			local profileId = r.profile or stock.profile
			row(list, text, Text.get("Ui.ServiceDesk.RestoreButton"), r.why == nil, function()
				Net.get("RequestRestore"):FireServer(profileId, r.uid)
			end)
		end
		if #stock.sinks == 0 and #stock.restore == 0 then
			row(list, Text.get("Ui.ServiceDesk.Empty"), nil, false, nil)
		end
		panel.Visible = true
	end)
end

return ServiceDeskController
