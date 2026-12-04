--!strict
-- 0.47 E closure (OB-D-02): draws YOUR route marks (Survey / Signal Chalk,
-- server FieldKitService). Display only: the server sends each player the
-- marks they may see (RouteMarks remote): their own, plus the squad chalk
-- marks of their squad in this run (OB-E-19, labelled with the owner's
-- name); this draws them as local, non-replicated parts. A timed mark fades
-- at its expiresAt (server time); the server also sends an update.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)

local RouteMarkController = {}

local COLOR = Color3.fromRGB(120, 230, 255)

type Drawn = { part: BasePart, expiresAt: number? }

local folder: Folder? = nil
local drawn: { [number]: Drawn } = {}

function RouteMarkController:Init(_registry) end

local function labelFor(owner: unknown, index: number): string
	local me = Players.LocalPlayer
	if type(owner) == "number" and owner ~= me.UserId then
		local mate = Players:GetPlayerByUserId(owner)
		return Text.format("Ui.RouteMark.SquadLabel", { name = if mate then mate.DisplayName else tostring(owner) })
	end
	return Text.format("Ui.RouteMark.Label", { n = index })
end

local function draw(id: number, at: Vector3, text: string): BasePart
	local part = Instance.new("Part")
	part.Name = `RouteMark{id}`
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.Shape = Enum.PartType.Cylinder
	part.Material = Enum.Material.Neon
	part.Color = COLOR
	part.Transparency = 0.35
	part.Size = Vector3.new(6, 1.2, 1.2) -- a short upright pillar
	part.CFrame = CFrame.new(at + Vector3.new(0, 3, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(120, 28)
	gui.StudsOffset = Vector3.new(0, 4, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 400
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = COLOR
	label.TextStrokeTransparency = 0.4
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = text
	label.Parent = gui
	gui.Parent = part
	part.Parent = folder
	return part
end

local function onSnapshot(payload: any)
	if type(payload) ~= "table" or type(payload.marks) ~= "table" then
		return
	end
	for _, entry in drawn do
		entry.part:Destroy()
	end
	table.clear(drawn)
	for index, mark in payload.marks do
		if type(mark) == "table" and type(mark.id) == "number" and typeof(mark.at) == "Vector3" then
			drawn[mark.id] = {
				part = draw(mark.id, mark.at, labelFor(mark.owner, index)),
				expiresAt = if type(mark.expiresAt) == "number" then mark.expiresAt else nil,
			}
		end
	end
end

function RouteMarkController:Start()
	local f = Instance.new("Folder")
	f.Name = "MyRouteMarks"
	f.Parent = workspace
	folder = f
	Net.get("RouteMarks").OnClientEvent:Connect(onSnapshot)
	RunService.Heartbeat:Connect(function()
		local now = workspace:GetServerTimeNow()
		for id, entry in drawn do
			if entry.expiresAt and entry.expiresAt <= now then
				entry.part:Destroy()
				drawn[id] = nil
			end
		end
	end)
end

return RouteMarkController
