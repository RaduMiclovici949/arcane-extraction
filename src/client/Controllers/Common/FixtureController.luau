--!strict
-- 0.47A noncombat utility fixtures, display only: FixtureClue from the
-- server (Detect Resonance clue glyphs, Read Rune texts) floats a glyph with
-- its text above the fixture for a few seconds. Only the caster receives it.
-- Text is a Config/Strings key; a missing key shows nothing.
-- 0.48 Access (Access048, PX06-55): the clue stays for the player's reading
-- pace (AccessRules.readSeconds), and under Reduced motion it vanishes
-- without a fade.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Strings = require(Shared.Config.Strings)
local Text = require(Shared.Util.Text)
local AccessRules = require(Shared.Util.AccessRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local FixtureController = {}
local SettingsController: any

function FixtureController:Init(registry)
	SettingsController = registry.SettingsController
end

local MAX_SECONDS = 30
local GLYPH_COLOR = Color3.fromRGB(190, 160, 255)

local function known(key: unknown): boolean
	return type(key) == "string" and (Strings.en :: any)[key] ~= nil
end

local function show(position: Vector3, textKey: string, seconds: number, titleKey: string?)
	local anchor = Instance.new("Part")
	anchor.Name = "FixtureClue"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = position
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(280, 120)
	billboard.StudsOffset = Vector3.new(0, 2, 0)
	billboard.MaxDistance = 80
	billboard.LightInfluence = 0
	billboard.AlwaysOnTop = true
	billboard.Parent = anchor
	local title =
		Ui.label(billboard, Text.get(titleKey or "Ui.Fixture.ClueTitle"), UDim2.new(1, 0, 0, 30), nil, 22, GLYPH_COLOR)
	title.Font = Enum.Font.GothamBlack
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.TextStrokeTransparency = 0.3
	local body = Ui.label(billboard, Text.get(textKey), UDim2.new(1, 0, 1, -30), UDim2.fromOffset(0, 30), 16)
	body.TextXAlignment = Enum.TextXAlignment.Center
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.TextStrokeTransparency = 0.4
	anchor.Parent = workspace
	if FeatureFlags.isEnabled("Access048") then
		seconds = AccessRules.readSeconds(seconds, body.Text, SettingsController:Get("ReadingPace"))
	end
	local fade = if FeatureFlags.isEnabled("Access048") and SettingsController:Get("ReducedMotion") == true
		then 0
		else math.min(1, seconds / 4)
	task.delay(seconds - fade, function()
		local labels: { TextLabel } = if fade > 0 then { title, body } else {}
		for _, label in labels do
			TweenService:Create(label, TweenInfo.new(fade), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
		task.delay(fade, function()
			anchor:Destroy()
		end)
	end)
end

function FixtureController:Start()
	Net.get("FixtureClue").OnClientEvent
		:Connect(function(position: unknown, textKey: unknown, seconds: unknown, titleKey: unknown)
			if typeof(position) ~= "Vector3" or not known(textKey) or type(seconds) ~= "number" then
				return
			end
			show(
				position :: Vector3,
				textKey :: string,
				math.clamp(seconds :: number, 1, MAX_SECONDS),
				if known(titleKey) then titleKey :: string else nil
			)
		end)
end

return FixtureController
