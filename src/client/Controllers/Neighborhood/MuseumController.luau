--!strict
-- 0.48 WP06 Trophy Gallery plaques (flag Loot048; PX04-33 / 36 / 40;
-- docs/audits/0.48/LOOT.md). Display only, for the owner and visitors alike:
-- a display model that DecorService drew with a "Plaque048" attribute (the
-- verified, privacy-filtered text from Shared/Util/MuseumRules) gets a small
-- plaque readable up close. Visitors see that text only: no stash, no uid
-- list, no other inventory (the server never sends them more).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FeatureFlags = require(ReplicatedStorage:WaitForChild("Shared").Util.FeatureFlags)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local MuseumController = {}

local READ_DISTANCE = 16 -- [DEFAULT] (0.48 autonomous design) studs

local gui: ScreenGui? = nil

local function attach(holder: Instance)
	if not holder:IsA("Model") then
		return
	end
	local text = holder:GetAttribute("Plaque048")
	local part = holder:FindFirstChildWhichIsA("BasePart", true)
	if typeof(text) ~= "string" or not part or not gui then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Name = "Plaque048"
	board.Size = UDim2.fromOffset(220, 64)
	board.StudsOffset = Vector3.new(0, 3, 0)
	board.MaxDistance = READ_DISTANCE
	board.AlwaysOnTop = false
	board.Adornee = part
	local panel = Ui.panel(board, UDim2.fromScale(1, 1), UDim2.new())
	local label = Ui.label(panel, text, UDim2.new(1, -8, 1, -4), UDim2.fromOffset(4, 2), 12)
	label.TextXAlignment = Enum.TextXAlignment.Center
	board.Parent = gui
	holder.Destroying:Connect(function()
		board:Destroy()
	end)
end

function MuseumController:Start()
	if not FeatureFlags.isEnabled("Loot048") then
		return
	end
	local screen = Ui.screen("Museum048", 2)
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = screen
	workspace.DescendantAdded:Connect(function(descendant: Instance)
		if descendant:IsA("Model") and descendant:GetAttribute("Plaque048") ~= nil then
			task.defer(attach, descendant) -- its parts are parented with it
		end
	end)
	for _, descendant in workspace:GetDescendants() do
		if descendant:IsA("Model") and descendant:GetAttribute("Plaque048") ~= nil then
			attach(descendant)
		end
	end
end

return MuseumController
