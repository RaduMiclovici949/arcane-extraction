--!strict
-- 0.48 WP08 (Ui048; PX06-25 modal discipline, PX06-29 interruption):
-- one modal surface (the menu, a station window, a sheet such as the stat
-- sheet) open at a time. Opening one closes the other, and death, a
-- teleport, the end of a run or a state change close what must not stay
-- open (Shared/Util/UiRules.closesOn), so no button can commit on stale
-- facts. Closing is presentation only: the server still validates every
-- request. While a modal is open, the "Modal" foreground layer hides
-- ordinary hint cards, the goal banner and the Guide card (Util/Foreground).
-- Flag off: every call is a no-op (the old behaviour).
--
--   Modal.register(name, kind, close, transactional?)  once per surface
--   Modal.opened(name) / Modal.closed(name)             when it shows / hides

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FeatureFlags = require(Shared.Util.FeatureFlags)
local UiRules = require(Shared.Util.UiRules)
local Foreground = require(script.Parent.Foreground)

local Modal = {}

type Entry = { kind: UiRules.ModalKind, close: () -> (), transactional: () -> boolean }

local entries: { [string]: Entry } = {}
local state = UiRules.newModals()
local watching = false

local function enabled(): boolean
	return FeatureFlags.isEnabled("Ui048")
end

local listeners: { () -> () } = {}
local lastOpen: string? = nil

local function sync()
	Foreground.want("Modal", state.open ~= nil)
	local now = if state.open then state.open.name else nil
	if now ~= lastOpen then
		lastOpen = now
		for _, listener in listeners do
			task.defer(listener)
		end
	end
end

-- Closes every open surface the event invalidates.
function Modal.interrupt(event: UiRules.Interrupt)
	if not enabled() then
		return
	end
	local open = state.open
	if not open then
		return
	end
	local entry = entries[open.name]
	if entry and UiRules.closesOn(event, entry.kind, entry.transactional()) then
		state.open = nil
		entry.close()
		sync()
	end
end

local function watch()
	if watching then
		return
	end
	watching = true
	local player = Players.LocalPlayer
	local function onCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
		if humanoid then
			humanoid.Died:Connect(function()
				Modal.interrupt("Death")
			end)
		end
	end
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	player.CharacterAdded:Connect(onCharacter)
	player.OnTeleport:Connect(function(teleportState)
		if teleportState == Enum.TeleportState.Started then
			Modal.interrupt("Teleport")
		end
	end)
	local inRun = player:GetAttribute("InRun") == true
	player:GetAttributeChangedSignal("InRun"):Connect(function()
		local now = player:GetAttribute("InRun") == true
		if inRun and not now then
			Modal.interrupt("RunEnd") -- extracted, died or arrested
		end
		inRun = now
	end)
	local runState = player:GetAttribute("RunState")
	player:GetAttributeChangedSignal("RunState"):Connect(function()
		local now = player:GetAttribute("RunState")
		if runState ~= nil and now ~= runState then
			Modal.interrupt("StateChange") -- Ghost -> Red, arrest, Watch
		end
		runState = now
	end)
end

-- Registers a modal surface. `close` hides it (without calling closed()).
function Modal.register(name: string, kind: UiRules.ModalKind, close: () -> (), transactional: (() -> boolean)?)
	entries[name] = {
		kind = kind,
		close = close,
		transactional = transactional or function()
			return kind == "station"
		end,
	}
	if enabled() then
		watch()
	end
end

-- `name` just became visible: the previous modal closes (one at a time).
function Modal.opened(name: string)
	if not enabled() or not entries[name] then
		return
	end
	local entry = entries[name]
	local previous = UiRules.openModal(state, name, entry.kind, false)
	if previous and entries[previous] then
		entries[previous].close()
	end
	sync()
end

-- `name` was hidden by its own Close / Back / walking away.
function Modal.closed(name: string)
	if not enabled() then
		return
	end
	UiRules.closeModal(state, name)
	sync()
end

-- Runs `listener` (deferred) whenever the open modal changes (opened,
-- replaced or closed). Foreground.onChanged only fires when the top layer
-- changes, which a tutorial card above the Modal layer would hide.
function Modal.onChanged(listener: () -> ())
	table.insert(listeners, listener)
end

function Modal.current(): string?
	return if state.open then state.open.name else nil
end

-- Founder 0.48 reassessment (keyboard conflict): surfaces that stay on screen
-- under a modal (the tutorial and prologue cards) give up keyboard / gamepad
-- selection while the modal is open, so Enter and the arrow keys act on the
-- modal (the menu) instead of advancing the tutorial. They take it back when
-- the modal closes. Mouse and touch still work on them. Flag off: no-op.
-- `root` is the surface's container; buttons added later are covered too.
-- `own` (0.48 final acceptance): the name of a modal drawn inside `root`
-- (the prologue / lesson card); while it is the open modal, `root` keeps
-- selection so its own buttons work by keyboard.
function Modal.yieldSelection(root: Instance, own: string?)
	if not enabled() then
		return
	end
	local GuiService = game:GetService("GuiService")
	local function set(button: Instance, open: boolean)
		if button:IsA("GuiButton") then
			button.Selectable = not open
			if open and GuiService.SelectedObject == button then
				GuiService.SelectedObject = nil
			end
		end
	end
	local function yielding(): boolean
		return state.open ~= nil and not (own ~= nil and state.open.name == own)
	end
	local function apply()
		local open = yielding()
		for _, button in root:GetDescendants() do
			set(button, open)
		end
	end
	apply()
	Modal.onChanged(apply)
	root.DescendantAdded:Connect(function(child)
		set(child, yielding())
	end)
end

return Modal
