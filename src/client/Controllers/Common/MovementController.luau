--!strict
-- 0.46 WP16 combat feel (intent + display only; MovementService,
-- WandStrikeService and SpellService decide everything):
--   LeftShift (hold) = sprint, C = crouch toggle, X = dodge roll,
--   B = wand strike (only works out of mana). Touch gets buttons for each.
--   Shows the wind-up bar ("WindUpEndsAt"/"WindUpDuration") of powerful
--   spells (M5.3) and the dodge cooldown.
-- 0.48 Access (WP09, Access048): "Sprint input" Hold (as before) or Toggle
-- (press once to sprint, again to walk) for every sprint input, same
-- mechanics (AccessRules.sprint); an interruption (Cancel, respawn, focus
-- lost) always stops a sprint. Off = hold only, as before.

local TouchActions = require(script.Parent.Parent.Parent.Util.TouchActions)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Text = require(ReplicatedStorage.Shared.Util.Text)
local AccessRules = require(ReplicatedStorage.Shared.Util.AccessRules)
local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)
local UserInputService = game:GetService("UserInputService")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer
local MovementController = {}
local SettingsController: any

local RequestMoveMode = Net.get("RequestMoveMode")
local RequestDodge = Net.get("RequestDodge")
local RequestWandStrike = Net.get("RequestWandStrike")

local crouching = false
local sprinting = false -- 0.48 Access: the sprint state the toggle flips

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

function MovementController:Init(registry)
	SettingsController = registry.SettingsController
end

local function walkMode(): string
	return if crouching then "Crouch" else "Walk"
end

function MovementController:Start()
	TouchActions.bind("Sprint", "Sprint", 1, function(_, state)
		if FeatureFlags.isEnabled("Access048") then
			local mode = SettingsController and SettingsController:Get("SprintMode")
			local next, request = AccessRules.sprint(mode, sprinting, state.Name)
			sprinting = next
			if request == "Sprint" then
				crouching = false
				RequestMoveMode:FireServer("Sprint")
			elseif request == "Walk" then
				RequestMoveMode:FireServer(walkMode())
			end
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			crouching = false
			RequestMoveMode:FireServer("Sprint")
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			RequestMoveMode:FireServer(if crouching then "Crouch" else "Walk")
		end
		return Enum.ContextActionResult.Pass
	end, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)

	TouchActions.bind("Crouch", "Crouch", 3, function(_, state)
		if state == Enum.UserInputState.Begin then
			crouching = not crouching
			sprinting = false
			RequestMoveMode:FireServer(if crouching then "Crouch" else "Walk")
		end
		return Enum.ContextActionResult.Pass
	end, Enum.KeyCode.C, Enum.KeyCode.ButtonB)

	TouchActions.bind("Dodge", "Dodge", 0, function(_, state)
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
	end, Enum.KeyCode.X, Enum.KeyCode.ButtonX)

	TouchActions.bind("WandStrike", "Strike", 2, function(_, state)
		if state == Enum.UserInputState.Begin then
			local aim = aimPoint()
			if aim then
				RequestWandStrike:FireServer(aim)
			end
		end
		return Enum.ContextActionResult.Pass
	end, Enum.KeyCode.B)

	LocalPlayer.CharacterAdded:Connect(function()
		crouching = false
		sprinting = false
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		if sprinting and FeatureFlags.isEnabled("Access048") then
			sprinting = false -- a toggled sprint never sticks after backgrounding
			RequestMoveMode:FireServer(walkMode())
		end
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
			windUp.text.Text = Text.get("Ui.Movement.WindingUp")
		end
		local readyAt = LocalPlayer:GetAttribute("DodgeReadyAt")
		local wait = if typeof(readyAt) == "number" then readyAt - workspace:GetServerTimeNow() else 0
		dodge.Text = if wait > 0 then string.format(Text.get("Ui.Movement.Dodge1fs"), wait) else ""
	end)
end

return MovementController
