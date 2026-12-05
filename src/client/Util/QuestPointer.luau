--!strict
-- 0.49 quest comprehension (FA-0.49-02 F8 / F9 / F17): ONE on-screen pointer
-- to where the next step happens, shared by the Journal's "Show the way"
-- (QuestController) and the active deep expedition (DeepExpeditionController).
-- Display only: it marks a place the client already sees (a tagged part or a
-- model), never moves the player, never asks the server anything.
--   * in view: a marker over the place, "<label> · <distance> m";
--   * out of view: an arrow at the top of the screen turned toward it,
--     with the same line (a compass pointer, like the map's Way out);
--   * it clears on arrival (ARRIVE studs), after its time, or when the
--     owner clears it. A newer point replaces an older one.
--   QuestPointer.point(owner, getTarget, label, seconds?)
--   QuestPointer.clear(owner?)   (nil = whatever is shown)
--   QuestPointer.owner()         -> string? the owner of the shown pointer
--   QuestPointer.attach(screen)  the screen it draws in (QuestController's
--                                "Quests" screen; no screen of its own)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Text = require(ReplicatedStorage:WaitForChild("Shared").Util.Text)
local Ui = require(script.Parent.Ui)

local QuestPointer = {}

local ARRIVE = 12 -- studs [DEFAULT] (0.49 autonomous design)
local DEFAULT_SECONDS = 90 -- [DEFAULT]
local GOLD = Color3.fromRGB(255, 205, 80)

type Current = {
	owner: string,
	target: () -> Vector3?,
	label: string,
	untilAt: number,
}

local current: Current? = nil
local gui: ScreenGui? = nil
local marker: BillboardGui? = nil
local markerLabel: TextLabel? = nil
local pin: Part? = nil
local arrow: Frame? = nil
local arrowGlyph: TextLabel? = nil
local arrowLabel: TextLabel? = nil
local connection: RBXScriptConnection? = nil

local attached: ScreenGui? = nil

function QuestPointer.attach(screen: ScreenGui)
	attached = screen
end

local function build(): boolean
	if gui then
		return true
	end
	local screen = attached
	if not screen then
		return false
	end
	gui = screen
	local part = Instance.new("Part")
	part.Name = "QuestPointerPin"
	part.Size = Vector3.one
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
	part.Transparency = 1
	pin = part
	local board = Instance.new("BillboardGui")
	board.Name = "QuestPointerMarker"
	board.Size = UDim2.fromOffset(220, 34)
	board.AlwaysOnTop = true
	board.StudsOffset = Vector3.new(0, 5, 0)
	board.Adornee = part
	local label = Ui.label(board, "", UDim2.fromScale(1, 1), nil, 15, GOLD)
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextStrokeTransparency = 0.3
	marker = board
	markerLabel = label
	-- the off-screen arrow, under the compass strip
	local holder = Instance.new("Frame")
	holder.Name = "QuestPointerArrow"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(260, 46)
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position = UDim2.new(0.5, 0, 0, 40)
	holder.Visible = false
	holder.Parent = screen
	local glyph = Ui.label(holder, "▲", UDim2.fromOffset(24, 24), UDim2.new(0.5, -12, 0, 0), 20, GOLD)
	glyph.TextXAlignment = Enum.TextXAlignment.Center
	glyph.TextStrokeTransparency = 0.3
	local line = Ui.label(holder, "", UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 24), 13, GOLD)
	line.TextXAlignment = Enum.TextXAlignment.Center
	line.TextStrokeTransparency = 0.3
	arrow = holder
	arrowGlyph = glyph
	arrowLabel = line
	return true
end

local function hide()
	if marker then
		marker.Parent = nil
	end
	if pin then
		pin.Parent = nil
	end
	if arrow then
		arrow.Visible = false
	end
end

local function step()
	local shown = current
	if not shown then
		hide()
		return
	end
	local character = Players.LocalPlayer.Character
	local me = character and character:GetPivot().Position
	local at = shown.target()
	if not at or not me then
		hide()
		return
	end
	local distance = (at - me).Magnitude
	if os.clock() > shown.untilAt or distance <= ARRIVE then
		current = nil
		hide()
		return
	end
	local text = Text.format("Guide049.Pointer", { label = shown.label, distance = math.floor(distance) })
	local board, part, label = marker :: BillboardGui, pin :: Part, markerLabel :: TextLabel
	part.Position = at + Vector3.yAxis * 3
	part.Parent = workspace
	board.Parent = gui
	label.Text = text
	-- off screen (behind or outside the view): turn the arrow toward the place
	local camera = workspace.CurrentCamera
	local holder, glyph, line = arrow :: Frame, arrowGlyph :: TextLabel, arrowLabel :: TextLabel
	if camera then
		local _, onScreen = camera:WorldToViewportPoint(at)
		holder.Visible = not onScreen
		if not onScreen then
			local look = camera.CFrame.LookVector
			local flatLook = Vector3.new(look.X, 0, look.Z)
			local flatTo = Vector3.new(at.X - me.X, 0, at.Z - me.Z)
			if flatLook.Magnitude > 0 and flatTo.Magnitude > 0 then
				local a, b = flatLook.Unit, flatTo.Unit
				local angle = math.deg(math.atan2(a.X * b.Z - a.Z * b.X, a.X * b.X + a.Z * b.Z))
				glyph.Rotation = angle
			end
			line.Text = text
		end
	end
end

function QuestPointer.point(owner: string, target: () -> Vector3?, label: string, seconds: number?)
	if not build() then
		return
	end
	current = {
		owner = owner,
		target = target,
		label = label,
		untilAt = os.clock() + (seconds or DEFAULT_SECONDS),
	}
	if not connection then
		local elapsed = 0
		connection = RunService.RenderStepped:Connect(function(dt)
			elapsed += dt
			if elapsed >= 0.1 then
				elapsed = 0
				step()
			end
		end)
	end
	step()
end

function QuestPointer.clear(owner: string?)
	if current and (owner == nil or current.owner == owner) then
		current = nil
		hide()
	end
end

function QuestPointer.owner(): string?
	return current and current.owner
end

return QuestPointer
