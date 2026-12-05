--!strict
-- ProximityPrompt helper with server-side checks.
--
-- Prompts are triggered by the client, so the server re-checks:
--   * distance from the player's character to the prompt's part
--   * that the player really held the button for (most of) HoldDuration,
--     measured on the server from PromptButtonHoldBegan
--   * a per-player cooldown against spam
-- Prompts work on touch, mouse and gamepad, which suits our mobile audience.
--
-- Studio only: ServerStorage.DebugPromptTrigger (BindableEvent) runs a
-- prompt's handler for a player as if they held it, with the distance check
-- still applied: Fire(prompt, player). Lets automated tests drive prompts
-- when the Studio window isn't rendering (prompts can't be shown then).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local MovementGuard = require(script.Parent.MovementGuard)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PromptSight = require(ReplicatedStorage.Shared.Util.PromptSight)

local Prompts = {}

local debugHandlers: { [ProximityPrompt]: (Player) -> () } = setmetatable({}, { __mode = "k" }) :: any
if RunService:IsStudio() then
	local event = Instance.new("BindableEvent")
	event.Name = "DebugPromptTrigger"
	event.Event:Connect(function(prompt: ProximityPrompt, player: Player)
		local handler = debugHandlers[prompt]
		if handler then
			handler(player)
		end
	end)
	event.Parent = ServerStorage
end

export type Options = {
	actionText: string,
	objectText: string?,
	holdDuration: number?,
	maxDistance: number, -- studs, also enforced on the server
	keyCode: Enum.KeyCode?,
	-- "BreakIn" / "Search": the hold time scales per player with their gear
	-- (setHoldMultiplier). The client shows the scaled time (PromptController).
	holdKind: string?,
	seeThrough: boolean?, -- 0.49 F2: skip the line-of-sight rule (default false)
}

local holdMultiplier: (Player, string) -> number = function(_player: Player, _holdKind: string): number
	return 1
end

-- Installs how hold times scale per player (GearService: break-in / search traits).
function Prompts.setHoldMultiplier(resolver: (Player, string) -> number)
	holdMultiplier = resolver
end

local HOLD_TOLERANCE = 0.8 -- accept holds of at least 80% of HoldDuration (latency)
local TRIGGER_COOLDOWN = 0.3

function Prompts.create(part: BasePart, options: Options): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = options.actionText
	prompt.ObjectText = options.objectText or ""
	prompt.HoldDuration = options.holdDuration or 0
	prompt.MaxActivationDistance = options.maxDistance
	-- 0.49 F2: no prompt through a wall. Roblox's own RequiresLineOfSight is
	-- not used: it aims at the part's centre, so a marker sunk into the ground
	-- (deep expedition pads, quest props) was hidden even when stood on. The
	-- client hides out-of-sight prompts with Shared/Util/PromptSight
	-- (PromptSightController) and the server re-checks it (inSight).
	-- `seeThrough` only for prompts meant to be used from any side.
	prompt.RequiresLineOfSight = false
	if options.seeThrough then
		prompt:SetAttribute("SeeThrough", true)
	end
	prompt.KeyboardKeyCode = options.keyCode or Enum.KeyCode.E
	if options.holdKind then
		prompt:SetAttribute("HoldKind", options.holdKind)
		prompt:SetAttribute("BaseHold", prompt.HoldDuration)
	end
	prompt.Parent = part
	return prompt
end

local function distanceOk(player: Player, part: BasePart, maxDistance: number): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return false
	end
	-- +4 studs slack: the client measures to the prompt, we measure to the part
	-- center. Measured from the server-accepted position (0.25 corrective H02).
	return MovementGuard.withinRange(player, part.Position, maxDistance + 4)
end

-- 0.49 F2: the player can see the prompt's part from their head (no wall
-- between). Characters are ignored. Prompts marked SeeThrough always pass.
function Prompts.inSight(player: Player, prompt: ProximityPrompt): boolean
	local part = prompt.Parent
	if not part or not part:IsA("BasePart") then
		return false
	end
	if prompt:GetAttribute("SeeThrough") == true then
		return true
	end
	local character = player.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	if not character or not head then
		return false
	end
	local exclude: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	return PromptSight.clear(head.Position, part, exclude)
end

-- 0.49 D49-13: is the player (alive) within this prompt's range right now?
-- Used when a server-side retry re-runs a prompt action (crime consent).
function Prompts.inRange(player: Player, prompt: ProximityPrompt): boolean
	local part = prompt.Parent
	if not part or not part:IsA("BasePart") then
		return false
	end
	return distanceOk(player, part, prompt.MaxActivationDistance) and Prompts.inSight(player, prompt)
end

-- Connects handler(player) with all server checks applied.
function Prompts.onTriggered(prompt: ProximityPrompt, handler: (Player) -> ())
	local holdStarted: { [Player]: number } = {}
	local holdEnded: { [Player]: number } = {}
	local lastTrigger: { [Player]: number } = {}

	prompt.PromptButtonHoldBegan:Connect(function(player)
		holdStarted[player] = os.clock()
		holdEnded[player] = nil
	end)
	prompt.PromptButtonHoldEnded:Connect(function(player)
		-- May arrive just before or after Triggered, so record it instead of clearing
		holdEnded[player] = os.clock()
	end)

	prompt.Triggered:Connect(function(player)
		local now = os.clock()
		if now - (lastTrigger[player] or 0) < TRIGGER_COOLDOWN then
			return
		end
		lastTrigger[player] = now

		local part = prompt.Parent
		if not part or not part:IsA("BasePart") then
			return
		end
		if not distanceOk(player, part, prompt.MaxActivationDistance) then
			return
		end
		if not Prompts.inSight(player, prompt) then
			return -- 0.49 F2: not through a wall
		end
		if prompt.HoldDuration > 0 then
			local started = holdStarted[player]
			local held = if started then (holdEnded[player] or now) - started else 0
			holdStarted[player] = nil
			holdEnded[player] = nil
			local holdKind = prompt:GetAttribute("HoldKind")
			local needed = prompt.HoldDuration
				* (if typeof(holdKind) == "string" then holdMultiplier(player, holdKind) else 1)
			if held < needed * HOLD_TOLERANCE then
				return -- triggered without holding long enough
			end
		end
		handler(player)
	end)

	local removing = Players.PlayerRemoving:Connect(function(player)
		holdStarted[player] = nil
		holdEnded[player] = nil
		lastTrigger[player] = nil
	end)
	-- authored content creates prompts all the time (events, arenas, NPC
	-- schedules): don't keep one connection per destroyed prompt (D10)
	prompt.Destroying:Connect(function()
		removing:Disconnect()
	end)

	if RunService:IsStudio() then
		debugHandlers[prompt] = function(player: Player)
			local part = prompt.Parent
			if
				part
				and part:IsA("BasePart")
				and prompt.Enabled
				and distanceOk(player, part, prompt.MaxActivationDistance)
			then
				handler(player)
			end
		end
	end
end

return Prompts
