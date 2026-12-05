--!strict
-- 0.48 WP09 dynamic input detection (PX06-62, flag Access048). The input
-- family the player is using right now: "Touch" | "Gamepad" |
-- "KeyboardMouse" (AccessRules.inputKind of the last input type), so hints
-- switch when the player picks up a gamepad or touches the screen.
-- current() works with the flag off too: it then answers from the device's
-- capabilities only (the 0.46 rule: touch screen and no keyboard = touch).

local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AccessRules = require(Shared.Util.AccessRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)

local InputKind = {}

local listeners: { (string) -> () } = {}
local kind: string? = nil
local connected = false

local function compute(): string
	return AccessRules.inputKind(UserInputService:GetLastInputType().Name, UserInputService.TouchEnabled)
end

local function connect()
	if connected then
		return
	end
	connected = true
	kind = compute()
	UserInputService.LastInputTypeChanged:Connect(function()
		local now = compute()
		if now ~= kind then
			kind = now
			for _, listener in listeners do
				task.spawn(listener, now)
			end
		end
	end)
end

function InputKind.current(): string
	if not FeatureFlags.isEnabled("Access048") then
		return if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
			then "Touch"
			else "KeyboardMouse"
	end
	connect()
	return kind or compute()
end

function InputKind.onChanged(listener: (string) -> ())
	connect()
	table.insert(listeners, listener)
end

return InputKind
