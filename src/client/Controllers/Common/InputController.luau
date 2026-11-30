--!strict
local CollectionService = game:GetService("CollectionService")
-- Turns raw input (keyboard, mouse, touch) into game actions.
-- No game logic lives here; it just calls other controllers.
--
-- Shooter-style scheme:
--   PC:     Left click = cast selected spell (hold for beams)
--           1-4 = select slot,  scroll wheel / Q = cycle slots
--   Mobile: on-screen "Cast" button (aims at screen center, hold for
--           beams) + "Swap" button
-- The number of usable slots comes from the server ("SpellSlots" attribute:
-- 2 base, 3-4 with Third / Fourth Circle research, 4 for police).
--
-- Owns the "selected slot" state. Other controllers read it with
-- GetSelectedSlot() or listen with OnSlotChanged(). GetAimPoint() is where
-- the player is aiming right now (for held spells).

local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local AimAssist = require(script.Parent.Parent.Parent.Util.AimAssist)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerConfig = require(ReplicatedStorage:WaitForChild("Shared").Config.Player)

local LocalPlayer = Players.LocalPlayer

local InputController = {}
local SpellController

local AIM_DISTANCE = 500

local selectedSlot = 1
local slotChangedCallbacks: { (number) -> () } = {}

local function slotCount(): number
	local count = LocalPlayer:GetAttribute("SpellSlots")
	return if typeof(count) == "number"
		then math.clamp(count, 1, PlayerConfig.MaxSpellSlots)
		else PlayerConfig.BaseSpellSlots
end

function InputController:GetAimPoint(): Vector3
	local camera = workspace.CurrentCamera
	local screenPos: Vector2
	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		screenPos = camera.ViewportSize / 2
	else
		screenPos = UserInputService:GetMouseLocation()
	end
	local ray = camera:ViewportPointToRay(screenPos.X, screenPos.Y)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { LocalPlayer.Character :: Instance }

	-- 0.3 touch aim assist (setting "AimAssist", default on for touch): snap to
	-- the on-screen target nearest the aim point; the server still validates
	if UserInputService.TouchEnabled and LocalPlayer:GetAttribute("AimAssist") ~= false then
		local candidates: { AimAssist.Candidate } = {}
		local function consider(model: Instance?)
			local root = model and model:FindFirstChild("HumanoidRootPart") :: BasePart?
			local humanoid = model and model:FindFirstChildOfClass("Humanoid")
			if root and humanoid and humanoid.Health > 0 then
				local point, visible = camera:WorldToViewportPoint(root.Position)
				table.insert(
					candidates,
					{ screen = Vector2.new(point.X, point.Y), world = root.Position, onScreen = visible }
				)
			end
		end
		for _, other in Players:GetPlayers() do
			if other ~= LocalPlayer then
				consider(other.Character)
			end
		end
		for _, guard in CollectionService:GetTagged("Guard") do
			consider(guard)
		end
		local snapped = AimAssist.pick(candidates, screenPos)
		if snapped then
			return snapped
		end
	end
	local result = workspace:Raycast(ray.Origin, ray.Direction * AIM_DISTANCE, params)
	return if result then result.Position else ray.Origin + ray.Direction * AIM_DISTANCE
end

local function selectSlot(slot: number)
	-- wrap around so scrolling past the last slot goes back to the first
	local count = slotCount()
	slot = ((slot - 1) % count) + 1
	if slot == selectedSlot then
		return
	end
	selectedSlot = slot
	for _, callback in slotChangedCallbacks do
		task.spawn(callback, slot)
	end
end

function InputController:GetSelectedSlot(): number
	return selectedSlot
end

function InputController:OnSlotChanged(callback: (number) -> ())
	table.insert(slotChangedCallbacks, callback)
end

function InputController:Init(registry)
	SpellController = registry.SpellController
end

function InputController:Start()
	-- Cast (left click on PC, on-screen button on mobile). Held spells
	-- channel while the button is down.
	ContextActionService:BindAction("Cast", function(_, state)
		if state == Enum.UserInputState.Begin then
			SpellController:TryCast(selectedSlot, InputController:GetAimPoint())
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			SpellController:Release()
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.UserInputType.MouseButton1)
	ContextActionService:SetTitle("Cast", "Cast")

	-- Number keys select a slot directly (only usable slots)
	local numberKeys = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four }
	for slot = 1, PlayerConfig.MaxSpellSlots do
		local key = numberKeys[slot]
		if key then
			ContextActionService:BindAction(`SelectSlot{slot}`, function(_, state)
				if state == Enum.UserInputState.Begin and slot <= slotCount() then
					selectSlot(slot)
				end
				return Enum.ContextActionResult.Pass
			end, false, key)
		end
	end

	-- Mobile swap button (also bound to Q on PC as a quick-swap)
	ContextActionService:BindAction("SwapSpell", function(_, state)
		if state == Enum.UserInputState.Begin then
			selectSlot(selectedSlot + 1)
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.Q)
	ContextActionService:SetTitle("SwapSpell", "Swap")

	-- Scroll wheel cycles slots
	UserInputService.InputChanged:Connect(function(input, gameProcessed)
		if gameProcessed or input.UserInputType ~= Enum.UserInputType.MouseWheel then
			return
		end
		if input.Position.Z > 0 then
			selectSlot(selectedSlot - 1)
		elseif input.Position.Z < 0 then
			selectSlot(selectedSlot + 1)
		end
	end)

	-- Losing a slot (e.g. police loadout ends) moves the selection back in range
	LocalPlayer:GetAttributeChangedSignal("SpellSlots"):Connect(function()
		if selectedSlot > slotCount() then
			selectSlot(1)
		end
	end)
end

return InputController
