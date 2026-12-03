--!strict
-- Restoration Sigil shrine (0.46: A11 made reachable, M6.S1 gold Sigils).
-- Display + intent only. The window shows your credits, whether one is
-- armed for the next expedition, what it covers, and the gold quote for
-- covering what you would bring now (the server appraises it). Buy sends the
-- quoted price back; if the loadout changed the server refuses and re-quotes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Text = require(ReplicatedStorage.Shared.Util.Text)

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local Stations = require(script.Parent.Parent.Parent.Util.Stations)

local SigilController = {}

function SigilController:Init(_registry) end

function SigilController:Start()
	local gui = Ui.screen("Sigils", 6)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local stations = Stations.new(gui)
	local body = stations:window("SigilShrine", "Restoration Sigils", Vector2.new(460, 300))
	local info = Ui.label(body, Text.get("Ui.Sigil.Loading"), UDim2.new(1, 0, 0, 150), UDim2.fromOffset(0, 0), 14)
	info.TextWrapped = true
	info.TextXAlignment = Enum.TextXAlignment.Left
	info.TextYAlignment = Enum.TextYAlignment.Top
	local state: any = nil
	local arm = Ui.button(body, Text.get("Ui.Sigil.Arm"), UDim2.fromOffset(200, 40), function()
		if state then
			Net.get("RequestArmSigil"):FireServer(not state.armed)
		end
	end)
	arm.Position = UDim2.new(0, 0, 1, -96)
	arm.Name = "Arm"
	local buy = Ui.button(body, Text.get("Ui.Sigil.Buy"), UDim2.fromOffset(220, 40), function()
		if state then
			Net.get("RequestBuySigil"):FireServer(state.price)
		end
	end, Color3.fromRGB(110, 80, 160))
	buy.Position = UDim2.new(1, -220, 1, -96)
	buy.Name = "Buy"

	local function render()
		if not state then
			return
		end
		if not state.enabled then
			info.Text = Text.get("Ui.Sigil.RestorationSigilsAreNot")
			arm.Visible, buy.Visible = false, false
			return
		end
		info.Text = table.concat({
			`Sigils: {state.credits}{if state.armed then "  ·  ARMED for your next expedition" else ""}`,
			`The next one used covers up to {state.nextCover} gold of what you bring.`,
			"If you die, it restores the most valuable lost items you brought, up to that value.",
			"Bound / free-kit items are never covered; it is used up whatever happens.",
			`Your loadout now: appraised {state.appraisal} gold.`,
		}, "\n")
		arm.Visible = state.credits > 0
		arm.Text = if state.armed then Text.get("Ui.Sigil.Disarm") else Text.get("Ui.Sigil.ArmForNextRun")
		buy.Visible = state.price > 0 and state.goldPending == 0
		buy.Text = Text.format("Ui.Sigil.BuyArmGCovers", { price = state.price, cover = state.cover })
	end

	Net.get("SigilState").OnClientEvent:Connect(function(snapshot: any)
		state = snapshot
		render()
	end)
	Players.LocalPlayer:GetAttributeChangedSignal("SigilArmed"):Connect(function()
		if stations:isOpen("SigilShrine") then
			Net.get("RequestSigilState"):FireServer()
		end
	end)
	local frame = body.Parent :: Frame
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if frame.Visible then
			Net.get("RequestSigilState"):FireServer()
		end
	end)
	stations:start()
end

return SigilController
