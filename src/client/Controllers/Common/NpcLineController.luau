--!strict
-- 0.48 WP05 NPC lines, client presentation (World048). Shows the server's
-- NpcLine facts (NpcLineService) as a speech bubble above the NPC; a Talk
-- line also shows as a caption at the bottom of the screen, so it can be read
-- when the NPC is off screen. Display only: no request is ever sent.
--   * Text and UI scale (Settings TextScale) sizes the bubble and caption.
--   * Reduced motion: bubbles appear and vanish without fading.
--   * At most MAX_BUBBLES bubbles at once (the oldest goes first); a new line
--     from the same NPC replaces its bubble. Never modal, never blocks input.
--   * A harmless mishap adds a small cosmetic puff (FeedbackFx motif, which
--     follows Effect intensity / Reduced motion).

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Net)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local FeedbackFx = require(Util.FeedbackFx)

local NpcLineController = {}

local SettingsController: any
local MAX_BUBBLES = 2 -- [DEFAULT] (0.48 autonomous design)
local CAPTION_SECONDS = 5 -- [DEFAULT]
local BUBBLE_COLOR = Color3.fromRGB(250, 244, 228)
local INK = Color3.fromRGB(45, 35, 25)

local prefs: { [string]: any } = {}
local shown: { { model: Model, gui: BillboardGui } } = {}
local captionLabel: TextLabel? = nil
local captionSerial = 0

local function scale(): number
	local s = prefs.TextScale
	return if type(s) == "number" and s == s then math.clamp(s, 0.8, 1.4) else 1
end

local function lifetime(text: string): number
	return math.clamp(2.5 + #text / 18, 3, 8)
end

local function drop(model: Model?)
	for i = #shown, 1, -1 do
		local entry = shown[i]
		if model == nil or entry.model == model then
			entry.gui:Destroy()
			table.remove(shown, i)
			if model == nil then
				return -- the oldest only
			end
		end
	end
end

local function bubble(model: Model, text: string)
	local head = model:FindFirstChild("Head") or model.PrimaryPart
	if not head or not head:IsA("BasePart") then
		return
	end
	drop(model)
	while #shown >= MAX_BUBBLES do
		drop(nil)
	end
	local s = scale()
	local gui = Instance.new("BillboardGui")
	gui.Name = "NpcLineBubble"
	gui.Adornee = head
	gui.Size = UDim2.fromOffset(math.floor(260 * s), math.floor(66 * s))
	gui.StudsOffset = Vector3.new(0, 3.4, 0)
	gui.MaxDistance = 60
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Name = "Line"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = BUBBLE_COLOR
	label.BackgroundTransparency = 0.08
	label.TextColor3 = INK
	label.Font = Enum.Font.Gotham
	label.TextSize = math.floor(15 * s)
	label.TextWrapped = true
	label.Text = text
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = label
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	padding.Parent = label
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	if prefs.ReducedMotion ~= true then
		label.TextTransparency, label.BackgroundTransparency = 1, 1
		TweenService:Create(label, TweenInfo.new(0.15), { TextTransparency = 0, BackgroundTransparency = 0.08 }):Play()
	end
	table.insert(shown, { model = model, gui = gui })
	task.delay(lifetime(text), function()
		for i, entry in shown do
			if entry.gui == gui then
				table.remove(shown, i)
				break
			end
		end
		gui:Destroy()
	end)
end

local function caption(speaker: string, text: string)
	local label = captionLabel
	if not label then
		return
	end
	captionSerial += 1
	local serial = captionSerial
	label.TextSize = math.floor(17 * scale())
	label.Text = Text.format("Ui.NpcLineController.Speaker", { name = speaker, text = text })
	label.Visible = true
	task.delay(math.max(CAPTION_SECONDS, lifetime(text)), function()
		if serial == captionSerial then
			label.Visible = false
		end
	end)
end

local function onLine(model: any, text: any, kind: any, speaker: any, motif: any)
	if typeof(text) ~= "string" then
		return
	end
	local npc = if typeof(model) == "Instance" and model:IsA("Model") then model else nil
	if npc then
		bubble(npc, text)
	end
	if kind == "talk" then
		caption(if typeof(speaker) == "string" then speaker else "", text)
	end
	if kind == "mishap" and typeof(motif) == "string" and npc then
		local head = npc:FindFirstChild("Head") or npc.PrimaryPart
		if head and head:IsA("BasePart") then
			FeedbackFx.motif(motif, head.Position + Vector3.new(0, 1, 0), Color3.fromRGB(235, 235, 220), 0.8, 4, 1.2)
		end
	end
end

function NpcLineController:Init(registry)
	SettingsController = registry.SettingsController
end

function NpcLineController:Start()
	if not FeatureFlags.isEnabled("World048") then
		return -- flag off: NpcService's toast stays the only line
	end
	SettingsController:Watch(function(all: { [string]: any })
		prefs = all
		FeedbackFx.setPrefs(all)
	end)
	local gui = Ui.screen("NpcLines", 24)
	local label = Instance.new("TextLabel")
	label.Name = "TalkCaption"
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.new(0.5, 0, 1, -200)
	label.Size = UDim2.fromOffset(520, 44)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundColor3 = Color3.new(0, 0, 0)
	label.BackgroundTransparency = 0.35
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamMedium
	label.TextWrapped = true
	label.Visible = false
	label.Active = false
	label.Parent = gui
	captionLabel = label
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	Net.get("NpcLine").OnClientEvent:Connect(onLine)
end

return NpcLineController
