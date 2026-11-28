--!strict
-- Turns raw input (keyboard, mouse, touch) into game actions.
-- No game logic lives here; it just calls other controllers.
-- PC: 1 / 2 or Left / Right click.  Mobile: on-screen buttons via
-- ContextActionService, aiming at the center of the screen.

local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")

local LocalPlayer = Players.LocalPlayer

local InputController = {}
local SpellController

local AIM_DISTANCE = 500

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

local function bindSlot(actionName: string, slot: number, ...: any)
	ContextActionService:BindAction(actionName, function(_, state)
		if state == Enum.UserInputState.Begin then
			SpellController:TryCast(slot, getAimPoint())
		end
		return Enum.ContextActionResult.Pass
	end, true, ...)
	ContextActionService:SetTitle(actionName, tostring(slot))
end

function InputController:Init(registry)
	SpellController = registry.SpellController
end

function InputController:Start()
	bindSlot("CastSlot1", 1, Enum.KeyCode.One, Enum.UserInputType.MouseButton1)
	bindSlot("CastSlot2", 2, Enum.KeyCode.Two, Enum.UserInputType.MouseButton2)
end

return InputController
