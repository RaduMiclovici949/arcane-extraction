--!strict
-- Walk-up stations for lobby places (Tavern, Neighborhood).
--
-- A station is a BasePart tagged "Station" (Shared/Util/MapTags) with a
-- string attribute "Station". Each controller registers what its stations do:
--   * a window (opens on the prompt, closes when you walk away), or
--   * an action (e.g. travel through a portal).
-- Unknown station types are ignored, so one place can hold stations that
-- only another controller cares about.
--
--   local stations = Stations.new(gui)
--   local body = stations:window("Shop", "Shop", Vector2.new(520, 420))
--   stations:action("TravelNeighborhood", "Travel", "Neighborhood", function() ... end)
--   stations:start()
-- 0.48 WP08 (Ui048): every window is a modal surface (Util/Modal): opening
-- one closes the menu / another window, and death, a teleport, the end of a
-- run or a state change close it. Flag off: unchanged.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapTags = require(ReplicatedStorage:WaitForChild("Shared").Util.MapTags)
local FeatureFlags = require(ReplicatedStorage:WaitForChild("Shared").Util.FeatureFlags)
local Ui = require(script.Parent.Ui)
local Modal = require(script.Parent.Modal)

local LocalPlayer = Players.LocalPlayer

local PROMPT_DISTANCE = 14
local CLOSE_DISTANCE = 24

export type Window = { frame: Frame, body: Frame, station: BasePart? }

type Handler = {
	actionText: string,
	objectText: string,
	window: Window?,
	action: ((BasePart) -> ())?,
}

local Stations = {}
Stations.__index = Stations

export type Manager = typeof(setmetatable(
	{} :: { gui: ScreenGui, handlers: { [string]: Handler }, openName: string? },
	Stations
))

function Stations.new(gui: ScreenGui): Manager
	return setmetatable({ gui = gui, handlers = {}, openName = nil }, Stations)
end

local function hideAll(self: Manager)
	for _, handler in self.handlers do
		if handler.window then
			handler.window.frame.Visible = false
		end
	end
	self.openName = nil
end

function Stations.closeAll(self: Manager)
	local open = self.openName
	hideAll(self)
	if open then
		Modal.closed(`Station:{open}`)
	end
end

-- Registers a window for a station type. Returns the body frame to fill.
function Stations.window(self: Manager, stationType: string, title: string, size: Vector2): Frame
	local frame = Ui.panel(self.gui, UDim2.fromOffset(size.X, size.Y), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	frame.Visible = false
	Ui.fit(frame, size) -- 0.48 WP08: shrinks to a phone's safe area (Ui048)
	if FeatureFlags.isEnabled("Ui048") then
		-- 0.48 amendment: opaque, so world signs never show through the text
		frame.BackgroundTransparency = 0
	end
	local titleLabel = Ui.label(frame, title, UDim2.new(1, -60, 0, 30), UDim2.fromOffset(12, 8), 22)
	titleLabel.Font = Enum.Font.GothamBlack
	local close = Ui.button(frame, "X", UDim2.fromOffset(32, 32), function()
		self:closeAll()
	end)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -8, 0, 8)
	local body = Instance.new("Frame")
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(12, 44)
	body.Size = UDim2.new(1, -24, 1, -56)
	body.Parent = frame
	self.handlers[stationType] = {
		actionText = "Open",
		objectText = title,
		window = { frame = frame, body = body, station = nil },
	}
	Modal.register(`Station:{stationType}`, "station", function()
		if self.openName == stationType then
			hideAll(self)
		end
	end)
	return body
end

-- Registers an instant action for a station type (no window).
function Stations.action(
	self: Manager,
	stationType: string,
	actionText: string,
	objectText: string,
	callback: (BasePart) -> ()
)
	self.handlers[stationType] = { actionText = actionText, objectText = objectText, action = callback }
end

function Stations.open(self: Manager, stationType: string, station: BasePart)
	local handler = self.handlers[stationType]
	if not handler then
		return
	end
	if handler.action then
		handler.action(station)
		return
	end
	self:closeAll()
	local window = handler.window :: Window
	window.station = station
	window.frame.Visible = true
	self.openName = stationType
	Modal.opened(`Station:{stationType}`)
end

function Stations.isOpen(self: Manager, stationType: string): boolean
	return self.openName == stationType
end

local function addPrompt(self: Manager, instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local stationType = instance:GetAttribute("Station")
	local handler = if typeof(stationType) == "string" then self.handlers[stationType] else nil
	if not handler then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = handler.actionText
	prompt.ObjectText = handler.objectText
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false -- 0.49 F2: sight is PromptSightController's rule
	prompt.Parent = instance
	if instance:GetAttribute("ScheduledService") then
		local function update()
			prompt.Enabled = instance:GetAttribute("ServiceOpen") == true
			local w = handler.window
			if not prompt.Enabled and w and w.station == instance and self.openName == stationType then
				self:closeAll()
			end
		end
		instance:GetAttributeChangedSignal("ServiceOpen"):Connect(update)
		update()
	end
	prompt.Triggered:Connect(function()
		self:open(stationType :: string, instance)
	end)
end

-- Creates prompts for every tagged station (now and later) and auto-closes
-- the open window when the player walks away from its station.
function Stations.start(self: Manager)
	CollectionService:GetInstanceAddedSignal(MapTags.Station):Connect(function(instance)
		addPrompt(self, instance)
	end)
	for _, instance in CollectionService:GetTagged(MapTags.Station) do
		addPrompt(self, instance)
	end

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.5 then
			return
		end
		elapsed = 0
		local handler = self.openName and self.handlers[self.openName]
		local window = handler and handler.window
		local character = LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if
			window
			and window.station
			and root
			and (root.Position - window.station.Position).Magnitude > CLOSE_DISTANCE
		then
			self:closeAll()
		end
	end)
end

return Stations
