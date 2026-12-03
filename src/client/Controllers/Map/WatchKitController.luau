--!strict
-- 0.46 WP16 GC.B.23: the Watch rank's issued kit, drawn on every on-duty
-- officer (RunState "Police") from the server's "WatchRankCosmetic" player
-- attribute (WatchRankService) and Config/Watch.IssuedKit. Look only: the
-- parts are massless, never collide, never block spells or queries, and no
-- stat anywhere reads them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Watch = require(ReplicatedStorage:WaitForChild("Shared").Config.Watch)

local WatchKitController = {}

local KIT_NAME = "WatchIssuedKit"

local function attachPart(character: Model, attach: string): BasePart?
	local names: { string } = if attach == "Head"
		then { "Head" }
		elseif attach == "LeftArm" then { "LeftUpperArm", "Left Arm" }
		else { "UpperTorso", "Torso" }
	for _, name in names do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			return part
		end
	end
	return nil
end

local function clear(character: Model)
	local old = character:FindFirstChild(KIT_NAME)
	if old then
		old:Destroy()
	end
end

local function render(player: Player)
	local character = player.Character
	if not character then
		return
	end
	clear(character)
	local cosmetic = player:GetAttribute("WatchRankCosmetic")
	local pieces = if typeof(cosmetic) == "string" then Watch.IssuedKit[cosmetic] else nil
	if player:GetAttribute("RunState") ~= "Police" or not pieces then
		return
	end
	local kit = Instance.new("Folder")
	kit.Name = KIT_NAME
	for _, piece in pieces do
		local base = attachPart(character, piece.attach)
		if base then
			local part = Instance.new("Part")
			part.Name = piece.name
			part.Size = piece.size
			part.Color = piece.color
			part.Material = piece.material
			part.Shape = if piece.shape == "Ball"
				then Enum.PartType.Ball
				elseif piece.shape == "Cylinder" then Enum.PartType.Cylinder
				else Enum.PartType.Block
			part.Massless = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.CFrame = base.CFrame * piece.offset
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = base
			weld.Part1 = part
			weld.Parent = part
			part.Parent = kit
		end
	end
	kit.Parent = character
end

local function track(player: Player)
	local function soon()
		task.defer(render, player)
	end
	player:GetAttributeChangedSignal("RunState"):Connect(soon)
	player:GetAttributeChangedSignal("WatchRankCosmetic"):Connect(soon)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Head", 5)
		render(player)
	end)
	if player.Character then
		soon()
	end
end

function WatchKitController:Init(_registry) end

function WatchKitController:Start()
	Players.PlayerAdded:Connect(track)
	for _, player in Players:GetPlayers() do
		track(player)
	end
end

return WatchKitController
