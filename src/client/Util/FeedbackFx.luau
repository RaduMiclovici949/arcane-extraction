--!strict
-- 0.48 WP04 gameplay feedback: the client draw kit (flag Feedback048).
-- Placeholder parts for every Config/Feedback motif; 0.5 swaps the pieces
-- for real particles and sounds without touching the controllers.
-- Display only. Settings (FeedbackRules.effects):
--   * Effect intensity scales decorative pieces (Minimal = none);
--   * Reduced motion keeps every piece still (no rising, drifting, spinning);
--   * Photosensitivity safe mode: flashes go through a 1/s gate, never white.
-- Critical cues (telegraphs, hazard warnings, boss phase) are drawn by
-- `ring` / `text` with `critical = true`: intensity never removes them.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Feedback = require(Shared.Config.Feedback)
local FeedbackRules = require(Shared.Util.FeedbackRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Captions = require(script.Parent.Captions)
local Ui = require(script.Parent.Ui)
local AudioGroups = require(script.Parent.AudioGroups)
local AccessRules = require(Shared.Util.AccessRules)

local FeedbackFx = {}

local fx: FeedbackRules.Fx = FeedbackRules.effects(nil)
local gate = FeedbackRules.gate()
local folder: Folder? = nil
local textGui: ScreenGui? = nil

function FeedbackFx.enabled(): boolean
	return FeatureFlags.isEnabled("Feedback048")
end

-- Called by the Feedback controllers from SettingsController:Watch.
-- 0.48 Access: on a low-end device decorative intensity steps down one level
-- (AccessRules.effectPrefs; critical cues are never reduced).
function FeedbackFx.setPrefs(prefs: { [string]: any })
	local quality = (UserSettings():GetService("UserGameSettings") :: any).SavedQualityLevel.Value
	fx = FeedbackRules.effects(AccessRules.effectPrefs(prefs, quality, FeatureFlags.isEnabled("Access048")))
end

function FeedbackFx.fx(): FeedbackRules.Fx
	return fx
end

local function root(): Folder
	if folder and folder.Parent then
		return folder
	end
	local f = Instance.new("Folder")
	f.Name = "FeedbackFx"
	f.Parent = workspace
	folder = f
	return f
end

local function piece(
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	transparency: number,
	life: number
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Transparency = transparency
	p.Parent = root()
	Debris:AddItem(p, life + 0.05)
	return p
end

local function fadeTo(p: BasePart, life: number, goal: { [string]: any })
	goal.Transparency = 1
	TweenService:Create(p, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
end

local FLAT = CFrame.Angles(0, 0, math.rad(90))

-- One motif (Config/Feedback.Motifs) at `at`. `count` pieces before Effect
-- intensity; `critical` keeps at least one piece whatever the setting.
function FeedbackFx.motif(
	name: string,
	at: Vector3,
	color: Color3,
	scale: number?,
	count: number?,
	life: number?,
	critical: boolean?
)
	local def = Feedback.Motifs[name]
	if not def then
		return
	end
	local s = scale or 1
	local seconds = life or 0.6
	local n = FeedbackRules.decor(fx, count or 3)
	if critical and n < 1 then
		n = 1
	end
	local motion = if fx.motion then def.motion else "Still"
	for i = 1, n do
		local angle = (i / math.max(n, 1)) * math.pi * 2
		local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * def.spread * s * 0.5
		local start = at + (if def.spread > 0 then offset else Vector3.zero)
		local size = def.size * s
		local shapeSize: Vector3
		local cf = CFrame.new(start)
		if def.shape == "Ring" or def.shape == "Disc" then
			shapeSize = Vector3.new(0.12, size, size)
			cf = CFrame.new(start) * FLAT
		elseif def.shape == "Line" then
			shapeSize = Vector3.new(size, size, def.spread * s + 0.6)
			cf = CFrame.lookAt(start, start + offset + Vector3.new(0, 0.8, 0))
		elseif def.shape == "Wedge" then
			shapeSize = Vector3.new(size * 0.6, size * 1.6, size * 0.6)
			cf = CFrame.lookAt(start, start + offset + Vector3.new(0, 0.5, 0)) * CFrame.Angles(math.rad(90), 0, 0)
		else
			shapeSize = Vector3.one * size
		end
		local p = piece(`FeedbackFx.{name}`, shapeSize, cf, color, def.transparency, seconds)
		if def.neon then
			p.Material = Enum.Material.Neon
		end
		if def.shape == "Ball" or def.shape == "Disc" or def.shape == "Ring" then
			p.Shape = if def.shape == "Ball" then Enum.PartType.Ball else Enum.PartType.Cylinder
		end
		local goal: { [string]: any } = {}
		if motion == "Rise" then
			goal.CFrame = cf + Vector3.new(0, 2.2 * s, 0)
		elseif motion == "Fall" then
			goal.CFrame = cf - Vector3.new(0, 2 * s, 0)
		elseif motion == "Burst" then
			goal.CFrame = cf + offset * 1.5
		elseif motion == "Drift" then
			goal.CFrame = cf + Vector3.new(offset.Z, 0.8, -offset.X) * 0.6
		elseif motion == "Spin" then
			goal.CFrame = cf * CFrame.Angles(math.rad(120), 0, 0)
		end
		if def.shape == "Ring" and motion ~= "Still" then
			goal.Size = shapeSize + Vector3.new(0, size * 0.4, size * 0.4)
		end
		fadeTo(p, seconds, goal)
	end
end

-- A flat ring on the ground (telegraph outlines, landing ring). Critical
-- rings ignore Effect intensity; `pulseHz` (0 = static) is already capped
-- by FeedbackRules.cue.
function FeedbackFx.ring(
	at: Vector3,
	radius: number,
	color: Color3,
	life: number,
	transparency: number?,
	pulseHz: number?
): Part
	local p = piece(
		"FeedbackFx.Ring",
		Vector3.new(0.14, radius * 2, radius * 2),
		CFrame.new(at + Vector3.new(0, 0.18, 0)) * FLAT,
		color,
		transparency or 0.45,
		life
	)
	p.Shape = Enum.PartType.Cylinder
	p.Material = Enum.Material.Neon
	local hz = pulseHz or 0
	if hz > 0 and fx.motion then
		local half = 0.5 / hz
		local tween = TweenService:Create(
			p,
			TweenInfo.new(half, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Transparency = math.min(0.85, (transparency or 0.45) + 0.3) }
		)
		tween:Play()
	end
	return p
end

-- A flash (lightning, reveal, boss burst). At most Flash.MaxPerSecond a
-- second (1 in safe mode, never white); a refused flash becomes a soft mark.
function FeedbackFx.flash(at: Vector3, color: Color3, size: number, now: number)
	local allowed = FeedbackRules.allowFlash(gate, now, fx)
	local style = FeedbackRules.flashStyle(fx, allowed)
	local p = piece(
		"FeedbackFx.Flash",
		Vector3.one * size,
		CFrame.new(at),
		if style.white then Color3.new(1, 1, 1) else color,
		style.transparency,
		0.3
	)
	p.Shape = Enum.PartType.Ball
	p.Material = Enum.Material.Neon
	fadeTo(p, 0.3, {})
end

-- Shared gate for owned controllers (SpellFx chain / reflect, boss flashes):
-- returns how a flash should look now.
function FeedbackFx.flashStyle(now: number): { white: boolean, transparency: number }
	return FeedbackRules.flashStyle(fx, FeedbackRules.allowFlash(gate, now, fx))
end

local function gui(): ScreenGui
	if textGui and textGui.Parent then
		return textGui
	end
	local g = Ui.screen("FeedbackText", 3)
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	textGui = g
	return g
end

-- Floating words at a world point (result words, telegraph glyphs). Words
-- are critical information: never removed by Effect intensity.
function FeedbackFx.text(at: Vector3, text: string, color: Color3, life: number, size: number?)
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = at + Vector3.new(0, 2.5, 0)
	anchor.Parent = workspace.Terrain
	local board = Instance.new("BillboardGui")
	board.Name = "FeedbackText"
	board.Adornee = anchor
	board.Size = UDim2.fromOffset(220, 30)
	board.AlwaysOnTop = true
	board.MaxDistance = 120
	board.Parent = gui()
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = size or 18
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.Text = text
	label.Parent = board
	if fx.motion then
		TweenService:Create(board, TweenInfo.new(life), { StudsOffset = Vector3.new(0, 1.5, 0) }):Play()
	end
	Debris:AddItem(board, life)
	Debris:AddItem(anchor, life)
end

-- A screen banner line (boss phase, event stage). Critical when asked.
function FeedbackFx.banner(text: string, color: Color3, life: number)
	local g = gui()
	local label = Instance.new("TextLabel")
	label.Name = "FeedbackBanner"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.fromScale(0.5, 0.16)
	label.Size = UDim2.fromOffset(520, 36)
	label.BackgroundColor3 = Color3.new(0, 0, 0)
	label.BackgroundTransparency = 0.45
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 22
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.3
	label.Text = text
	label.Parent = g
	Debris:AddItem(label, life)
end

-- The audio-independent alternative of a sound slot: the caption shows
-- while "Sound captions" is on (CaptionController). The sound itself plays
-- once 0.5 fills Config/Feedback.Sounds (empty slot = silent now).
function FeedbackFx.cue(slot: string, caption: string?)
	local id = Feedback.Sounds[slot]
	if id and id ~= "" then
		local sound = Instance.new("Sound")
		sound.SoundId = id
		AudioGroups.assignSlot(sound, slot) -- 0.48 Access: volume group (PX06-49)
		sound.Parent = root()
		sound:Play()
		Debris:AddItem(sound, 5)
	end
	if caption then
		Captions.cue(caption)
	end
end

-- Ground point under `at` (marks lie flat; nil = in the air).
function FeedbackFx.groundBelow(at: Vector3, reach: number, ignore: { Instance }): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list = table.clone(ignore)
	table.insert(list, root())
	params.FilterDescendantsInstances = list
	local hit = workspace:Raycast(at + Vector3.new(0, 1, 0), Vector3.new(0, -(reach + 1), 0), params)
	return if hit then hit.Position else nil
end

return FeedbackFx
