--!strict
-- 0.49 CH01 FA-0.49-02 F2: a prompt you can't see is not offered.
-- Every few frames, each prompt near the player is checked with
-- Shared/Util/PromptSight from the head, the same rule the server applies
-- on trigger (Util/Prompts.inSight). Out of sight, the prompt's
-- MaxActivationDistance is set to 0 on this client only (no other client
-- code touches it); back in sight, the server's distance returns. Prompts
-- with the SeeThrough attribute are left alone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PromptSight = require(ReplicatedStorage:WaitForChild("Shared").Util.PromptSight)

local LocalPlayer = Players.LocalPlayer

local PromptSightController = {}

local CHECK_EVERY = 0.15
local MARGIN = 3 -- studs beyond a prompt's range that are still checked

type Entry = { base: number, written: number? }
local tracked: { [ProximityPrompt]: Entry } = {}

local function partOf(prompt: ProximityPrompt): BasePart?
	local parent = prompt.Parent
	if parent and parent:IsA("BasePart") then
		return parent
	elseif parent and parent:IsA("Attachment") and parent.Parent and parent.Parent:IsA("BasePart") then
		return parent.Parent :: BasePart
	end
	return nil
end

local function track(instance: Instance)
	if not instance:IsA("ProximityPrompt") or tracked[instance] then
		return
	end
	local prompt = instance :: ProximityPrompt
	local entry: Entry = { base = prompt.MaxActivationDistance, written = nil }
	tracked[prompt] = entry
	prompt:GetPropertyChangedSignal("MaxActivationDistance"):Connect(function()
		if prompt.MaxActivationDistance ~= entry.written then
			entry.base = prompt.MaxActivationDistance -- the server changed it
		end
	end)
	prompt.Destroying:Connect(function()
		tracked[prompt] = nil
	end)
end

local function setDistance(prompt: ProximityPrompt, entry: Entry, distance: number)
	if prompt.MaxActivationDistance ~= distance then
		entry.written = distance
		prompt.MaxActivationDistance = distance
	end
end

local function check()
	local character = LocalPlayer.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	if not character or not head then
		return
	end
	local eye = head.Position
	local exclude: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	for prompt, entry in tracked do
		local part = partOf(prompt)
		if not part or prompt:GetAttribute("SeeThrough") == true then
			setDistance(prompt, entry, entry.base)
			continue
		end
		local distance = (part.Position - eye).Magnitude
		if distance > entry.base + MARGIN + math.max(part.Size.X, part.Size.Y, part.Size.Z) then
			setDistance(prompt, entry, entry.base) -- out of range anyway
			continue
		end
		local visible = PromptSight.clear(eye, part, exclude)
		setDistance(prompt, entry, if visible then entry.base else 0)
	end
end

function PromptSightController:Init(_registry) end

function PromptSightController:Start()
	for _, descendant in workspace:GetDescendants() do
		track(descendant)
	end
	workspace.DescendantAdded:Connect(track)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= CHECK_EVERY then
			elapsed = 0
			check()
		end
	end)
end

return PromptSightController
