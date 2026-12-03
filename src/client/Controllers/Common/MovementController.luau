--!strict
-- 0.46 WP16 combat feel (intent + display only; MovementService,
-- WandStrikeService and SpellService decide everything):
--   LeftShift (hold) = sprint, C = crouch toggle, X = dodge roll,
--   B = wand strike (only works out of mana). Touch gets buttons for each.
--   Shows the wind-up bar ("WindUpEndsAt"/"WindUpDuration") of powerful
--   spells (M5.3) and the dodge cooldown.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer
local MovementController = {}

local RequestMoveMode = Net.get("RequestMoveMode")
local RequestDodge = Net.get("RequestDodge")
local RequestWandStrike = Net.get("RequestWandStrike")

local crouching = false

local function rootPart(): BasePart?
	local character = LocalPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function aimPoint(): Vector3?
	local root = rootPart()
	if not root then
		return nil
	end
	local camera = workspace.CurrentCamera
	local look = if camera then camera.CFrame.LookVector else root.CFrame.LookVector
	return root.Position + Vector3.new(look.X, 0, look.Z) * 5
end

function MovementController:Start()
	ContextActionService:BindAction("Sprint", function(_, state)
		if state == Enum.UserInputState.Begin then
			crouching = false
			RequestMoveMode:FireServer("Sprint")
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			RequestMoveMode:FireServer(if crouching then "Crouch" else "Walk")
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)
	ContextActionService:SetTitle("Sprint", "Sprint")

	ContextActionService:BindAction("Crouch", function(_, state)
		if state == Enum.UserInputState.Begin then
			crouching = not crouching
			RequestMoveMode:FireServer(if crouching then "Crouch" else "Walk")
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.C, Enum.KeyCode.ButtonB)
	ContextActionService:SetTitle("Crouch", "Crouch")

	ContextActionService:BindAction("Dodge", function(_, state)
		if state == Enum.UserInputState.Begin then
			local character = LocalPlayer.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local root = rootPart()
			if humanoid and root then
				local direction = humanoid.MoveDirection
				if direction.Magnitude < 0.1 then
					direction = root.CFrame.LookVector
				end
				RequestDodge:FireServer(direction)
			end
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.X, Enum.KeyCode.ButtonX)
	ContextActionService:SetTitle("Dodge", "Dodge")

	ContextActionService:BindAction("WandStrike", function(_, state)
		if state == Enum.UserInputState.Begin then
			local aim = aimPoint()
			if aim then
				RequestWandStrike:FireServer(aim)
			end
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.B)
	ContextActionService:SetTitle("WandStrike", "Strike")

	LocalPlayer.CharacterAdded:Connect(function()
		crouching = false
	end)

	local gui = Ui.screen("CombatFeel", 6)
	local windUp = Ui.progressBar(
		gui,
		UDim2.fromOffset(200, 16),
		UDim2.new(0.5, 0, 1, -190),
		Vector2.new(0.5, 1),
		Color3.fromRGB(255, 200, 120),
		11
	)
	local dodge = Ui.label(gui, "", UDim2.fromOffset(160, 20), UDim2.new(0, 12, 1, -150), 12)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	RunService.RenderStepped:Connect(function()
		if Ui.updateTimedBar(windUp, LocalPlayer, "WindUpEndsAt", "WindUpDuration") then
			windUp.text.Text = "Winding up..."
		end
		local readyAt = LocalPlayer:GetAttribute("DodgeReadyAt")
		local wait = if typeof(readyAt) == "number" then readyAt - workspace:GetServerTimeNow() else 0
		dodge.Text = if wait > 0 then string.format("Dodge %.1fs", wait) else ""
	end)
end

return MovementController
