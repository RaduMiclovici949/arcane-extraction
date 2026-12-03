--!strict
-- Squad-only spectating (0.3 completion, WP7). When your character is dead
-- or your run has ended while squad mates in THIS server are still in
-- theirs, the camera follows one of them (button cycles). Only squad
-- members ("SquadMembers" attribute set by the server) can be watched,
-- never strangers. Display only.

local Text = require(game:GetService("ReplicatedStorage").Shared.Util.Text)
local Players = game:GetService("Players")
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local SpectateController = {}

local function squadMates(): { Player }
	local raw = LocalPlayer:GetAttribute("SquadMembers")
	local mates = {}
	if typeof(raw) ~= "string" then
		return mates
	end
	for entry in string.gmatch(raw, "[^,]+") do
		local userId = tonumber(string.match(entry, "^(%d+):"))
		local player = userId and Players:GetPlayerByUserId(userId)
		if player and player ~= LocalPlayer and player:GetAttribute("InRun") then
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 then
				table.insert(mates, player)
			end
		end
	end
	return mates
end

function SpectateController:Start()
	local gui = Ui.screen("Spectate", 5)
	local index = 1
	local button = Ui.button(gui, Text.get("Ui.Spectate.WatchNextSquadMate"), UDim2.fromOffset(200, 30), function() end)
	button.Position = UDim2.new(0.5, -100, 1, -80)
	button.Visible = false
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	local function myselfOut(): boolean
		local humanoid = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
		return humanoid == nil or humanoid.Health <= 0 or not LocalPlayer:GetAttribute("InRun")
	end

	local function update()
		local mates = squadMates()
		local watching = myselfOut() and #mates > 0
		button.Visible = watching
		local camera = workspace.CurrentCamera
		if watching then
			index = (index - 1) % #mates + 1
			local character = mates[index].Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid and camera.CameraSubject ~= humanoid then
				camera.CameraSubject = humanoid
			end
		else
			local own = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
			if own and camera.CameraSubject ~= own then
				camera.CameraSubject = own
			end
		end
	end
	button.MouseButton1Click:Connect(function()
		index += 1
		update()
	end)
	task.spawn(function()
		while true do
			update()
			task.wait(1)
		end
	end)
end

return SpectateController
