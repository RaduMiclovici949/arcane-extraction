--!strict
-- Turns raw input (keyboard, mouse, touch) into game actions.
-- No game logic lives here; it just calls other controllers.
--
-- Shooter-style scheme:
--   PC:     Left click = cast selected spell
--           1 / 2 = select slot,  scroll wheel = cycle slots
--   Mobile: on-screen "Cast" button (aims at screen center) + "Swap" button
--
-- Owns the "selected slot" state. Other controllers read it with
-- GetSelectedSlot() or listen with OnSlotChanged().

local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerConfig = require(ReplicatedStorage:WaitForChild("Shared").Config.Player)

local LocalPlayer = Players.LocalPlayer

local InputController = {}
local SpellController

local AIM_DISTANCE = 500
local SLOT_COUNT = PlayerConfig.SpellSlots

local selectedSlot = 1
local slotChangedCallbacks: { (number) -> () } = {}

local function getAimPoint(): Vector3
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

	local result = workspace:Raycast(ray.Origin, ray.Direction * AIM_DISTANCE, params)
	return if result then result.Position else ray.Origin + ray.Direction * AIM_DISTANCE
end

local function selectSlot(slot: number)
	-- wrap around so scrolling past the last slot goes back to the first
	slot = ((slot - 1) % SLOT_COUNT) + 1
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
	-- Cast (left click on PC, on-screen button on mobile)
	ContextActionService:BindAction("Cast", function(_, state)
		if state == Enum.UserInputState.Begin then
			SpellController:TryCast(selectedSlot, getAimPoint())
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.UserInputType.MouseButton1)
	ContextActionService:SetTitle("Cast", "Cast")

	-- Number keys select a slot directly
	local numberKeys = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four }
	for slot = 1, SLOT_COUNT do
		local key = numberKeys[slot]
		if key then
			ContextActionService:BindAction(`SelectSlot{slot}`, function(_, state)
				if state == Enum.UserInputState.Begin then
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
end

return InputController
