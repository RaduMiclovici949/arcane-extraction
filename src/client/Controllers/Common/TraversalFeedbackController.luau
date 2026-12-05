--!strict
-- 0.48 WP04 traversal feedback (flag Feedback048; docs/audits/0.48/FEEDBACK.md).
-- Display only, from replicated facts; no speed, handling or camera change:
--   * broom mount / dismount ("Flying" attribute, BroomService), PX03-021;
--   * flight streaks in the broom's own trail style ("BroomId", Config/Feedback
--     Brooms; cosmetic only), PX03-022 / 023;
--   * landing approach: a ring on the ground under you while you descend,
--     solid when it is close, PX03-024;
--   * sprint / jump / land / dodge transitions at your feet ("MoveMode",
--     humanoid states, "DodgeReadyAt"), PX03-030;
--   * the Waygate channel ("ExtractEndsAt"): a ring at your feet each second.
-- No camera shake or field-of-view change (PX03-029); decorations follow
-- Effect intensity and stay still under Reduced motion.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.Util.Text)
local Feedback = require(Shared.Config.Feedback)
local FeedbackRules = require(Shared.Util.FeedbackRules)
local FeedbackFx = require(script.Parent.Parent.Parent.Util.FeedbackFx)

local LocalPlayer = Players.LocalPlayer

local TraversalFeedbackController = {}

local SettingsController: any

local DUST = Color3.fromRGB(200, 190, 170)
local MOUNT = Color3.fromRGB(190, 220, 255)
local WAYGATE = Color3.fromRGB(140, 230, 210)

local landingRing: BasePart? = nil
local lastStreak = 0
local landingSaid = false

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function feet(root: BasePart): Vector3
	return root.Position - Vector3.new(0, 2.8, 0)
end

local function clearLanding()
	if landingRing then
		landingRing:Destroy()
		landingRing = nil
	end
	landingSaid = false
end

local function stepFlight(root: BasePart)
	local velocity = root.AssemblyLinearVelocity
	local now = os.clock()
	local fx = FeedbackFx.fx()
	-- streaks behind you in the broom's own style (cosmetic only)
	local flat = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	if flat >= Feedback.Flight.StreakSpeed and fx.scale > 0 then
		local every = Feedback.Flight.StreakEvery / fx.scale * (if fx.motion then 1 else 2)
		if now - lastStreak >= every then
			lastStreak = now
			local broom = FeedbackRules.broom(LocalPlayer:GetAttribute("BroomId"))
			FeedbackFx.motif(broom.trail, root.Position - velocity.Unit * 3, broom.color, 1, 2, 0.5)
		end
	end
	-- landing approach (PX03-024)
	local ground = FeedbackFx.groundBelow(root.Position, Feedback.Flight.ApproachStuds + 3, { root.Parent :: Instance })
	local height = if ground then (root.Position - ground).Y - 3 else math.huge
	local state = FeedbackRules.landing(height, velocity.Y)
	if state == "none" or not ground then
		clearLanding()
		return
	end
	if not landingRing or not landingRing.Parent then
		landingRing = FeedbackFx.ring(ground, 3, MOUNT, 60, 0.6)
	end
	local ring = landingRing :: BasePart
	ring.CFrame = CFrame.new(ground + Vector3.new(0, 0.18, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Transparency = if state == "imminent" then 0.2 else 0.6
	if state == "imminent" and not landingSaid then
		landingSaid = true
		FeedbackFx.cue("Broom.Land", Text.get("Ui.Feedback.Landing"))
	end
end

local function watchPlayer(player: Player)
	player:GetAttributeChangedSignal("Flying"):Connect(function()
		local root = rootOf(player)
		if not root then
			return
		end
		if player:GetAttribute("Flying") == true then
			local broom = FeedbackRules.broom(player:GetAttribute("BroomId"))
			FeedbackFx.motif(Feedback.Movement.Mount, root.Position, broom.color, 1.2, 8, 0.8)
			FeedbackFx.ring(feet(root), 3, MOUNT, 0.6, 0.4)
			if player == LocalPlayer then
				FeedbackFx.cue("Broom.Mount", Text.get("Ui.Feedback.Mount"))
			end
		else
			FeedbackFx.motif(Feedback.Movement.Dismount, feet(root), DUST, 1, 5, 0.6)
			if player == LocalPlayer then
				clearLanding()
				FeedbackFx.cue("Broom.Land", Text.get("Ui.Feedback.Dismount"))
			end
		end
	end)
	-- the Waygate channel (extraction gate reaction)
	player:GetAttributeChangedSignal("ExtractEndsAt"):Connect(function()
		local endsAt = player:GetAttribute("ExtractEndsAt")
		if typeof(endsAt) ~= "number" then
			return
		end
		if player == LocalPlayer then
			FeedbackFx.cue("Waygate.Channel", Text.get("Ui.Feedback.Waygate"))
		end
		task.spawn(function()
			while player.Parent and player:GetAttribute("ExtractEndsAt") == endsAt do
				local root = rootOf(player)
				if root then
					FeedbackFx.ring(feet(root), 4, WAYGATE, 0.9, 0.4)
					FeedbackFx.motif("Motes", root.Position, WAYGATE, 1, 3, 0.9)
				end
				task.wait(1)
			end
		end)
	end)
end

local function watchCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	local fallStart = 0
	humanoid.StateChanged:Connect(function(_old, new)
		local root = rootOf(LocalPlayer)
		if not root or LocalPlayer:GetAttribute("Flying") == true then
			return
		end
		if new == Enum.HumanoidStateType.Jumping then
			FeedbackFx.motif(Feedback.Movement.Jump, feet(root), DUST, 1, 3, 0.4)
		elseif new == Enum.HumanoidStateType.Freefall then
			fallStart = os.clock()
		elseif new == Enum.HumanoidStateType.Landed then
			-- a real drop (not a step down): the landing puff grows with the fall
			local fell = os.clock() - fallStart
			if fell >= Feedback.Movement.LandAfterSeconds then
				FeedbackFx.motif(Feedback.Movement.Land, feet(root), DUST, math.min(2, 1 + fell), 4, 0.5)
			end
		end
	end)
end

function TraversalFeedbackController:Init(registry)
	SettingsController = registry.SettingsController
end

function TraversalFeedbackController:Start()
	if not FeedbackFx.enabled() then
		return -- flag off: unchanged
	end
	FeedbackFx.setPrefs(SettingsController:All())
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	if LocalPlayer.Character then
		task.spawn(watchCharacter, LocalPlayer.Character)
	end
	LocalPlayer.CharacterAdded:Connect(watchCharacter)

	LocalPlayer:GetAttributeChangedSignal("MoveMode"):Connect(function()
		local root = rootOf(LocalPlayer)
		if root and LocalPlayer:GetAttribute("MoveMode") == "Sprint" then
			FeedbackFx.motif(Feedback.Movement.Sprint, feet(root), DUST, 1, 4, 0.5)
		end
	end)
	LocalPlayer:GetAttributeChangedSignal("DodgeReadyAt"):Connect(function()
		local root = rootOf(LocalPlayer)
		if root then
			FeedbackFx.motif(Feedback.Movement.Dodge, root.Position, Color3.fromRGB(200, 220, 255), 1, 1, 0.4)
		end
	end)

	RunService.Heartbeat:Connect(function()
		local root = rootOf(LocalPlayer)
		if root and LocalPlayer:GetAttribute("Flying") == true then
			stepFlight(root)
		elseif landingRing then
			clearLanding()
		end
	end)
end

return TraversalFeedbackController
