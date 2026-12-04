--!strict
-- 0.47 H (OB-G-63): the evolution ceremony cue. When a wizard confirms a
-- lineage evolution at the Tavern School Archive (IdentityService), the
-- server sends EvolutionCeremony to everyone in the Tavern; this draws a
-- greybox ring of the new form's rarity colour around the archive and a line
-- naming the wizard and the form, for `seconds`. Display only (FA-0.47-08:
-- the per-family rarity visuals are 0.5 art). Never sends anything.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Lineages = require(Shared.Config.Lineages)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)

local EvolutionCeremonyController = {}

local function cue(info: any)
	if type(info) ~= "table" or typeof(info.at) ~= "Vector3" then
		return
	end
	local seconds = if type(info.seconds) == "number" then math.clamp(info.seconds, 1, 10) else 4
	local color = if typeof(info.color) == "Color3" then info.color else Color3.fromRGB(200, 200, 255)
	local ring = Instance.new("Part")
	ring.Name = "EvolutionCeremony"
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.4, 12, 12)
	ring.CFrame = CFrame.new(info.at - Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.35
	ring.Parent = workspace
	local who = Players:GetPlayerByUserId(tonumber(info.userId) or 0)
	local lineage = Lineages.ById[info.lineage]
	if who and lineage then
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(320, 50)
		gui.StudsOffset = Vector3.new(0, 7, 0)
		gui.MaxDistance = 80
		gui.Parent = ring
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.TextColor3 = color
		label.TextStrokeTransparency = 0.2
		label.Text = Text.format(
			"Ui.EvolutionCeremony.Line",
			{ name = who.DisplayName, lineage = lineage.displayName, rarity = lineage.rarity }
		)
		label.Parent = gui
	end
	Debris:AddItem(ring, seconds)
end

function EvolutionCeremonyController:Init(_registry) end

function EvolutionCeremonyController:Start()
	Net.get("EvolutionCeremony").OnClientEvent:Connect(cue)
end

return EvolutionCeremonyController
