--!strict
-- 0.48 WP06 rare-item ceremony + the photosensitivity-safe loot effects
-- (flag Loot048; docs/audits/0.48/LOOT.md). Display only.
--   present(list, secured)  the homecoming line and one ceremony per verified
--                           Legendary / Mythical / Divine find, after the
--                           settlement (LootCeremonyController decides when:
--                           Shared/Util/LootPresentation.ceremonies)
--   replay(item)            PX04-17: the same ceremony for a held recorded
--                           find, clearly labelled "Replay" (never a new find)
--   burst(gui, color)       a rarity burst through the flash gate
-- Settings (FeedbackRules.effects): Reduced motion = still cards, no pop or
-- sparks; photosensitivity safe mode = at most one soft, never-white flash a
-- second (FeedbackRules.allowFlash / flashStyle, the WP04 gate). Every
-- ceremony can be skipped; nothing in it blocks play. Sound slots are empty
-- until 0.5; the caption still says what would play.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FeedbackRules = require(Shared.Util.FeedbackRules)
local LootPresentation = require(Shared.Util.LootPresentation)
local Config = require(Shared.Config.LootPresentation)
local Identification = require(Shared.Util.Identification)
local ItemRules = require(Shared.Util.ItemRules)
local Text = require(Shared.Util.Text)
local Ui = require(script.Parent.Ui)
local Captions = require(script.Parent.Captions)

local LootCeremony = {}

local fx: FeedbackRules.Fx = FeedbackRules.effects(nil)
local gate = FeedbackRules.gate()
local gui: ScreenGui? = nil
local queue: { { name: string, rarity: string, replay: boolean } } = {}
local showing = false

function LootCeremony.setPrefs(prefs: { [string]: any }?)
	fx = FeedbackRules.effects(prefs)
end

function LootCeremony.fx(): FeedbackRules.Fx
	return fx
end

local function screen(): ScreenGui
	local existing = gui
	if existing and existing.Parent then
		return existing
	end
	local made = Ui.screen("LootCeremony", 16)
	made.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = made
	return made
end

-- A rarity burst through the photosensitivity gate (the WP04 open seam):
-- a refused flash becomes a faint, still ring, so the rarity still reads.
function LootCeremony.burst(parent: Instance, color: Color3)
	local style = FeedbackRules.flashStyle(fx, FeedbackRules.allowFlash(gate, os.clock(), fx))
	local circle = Instance.new("Frame")
	circle.AnchorPoint = Vector2.new(0.5, 0.5)
	circle.Position = UDim2.fromScale(0.5, 0.62)
	circle.Size = UDim2.fromOffset(if fx.motion then 40 else 220, if fx.motion then 40 else 220)
	circle.BackgroundColor3 = if style.white then color else color:Lerp(Color3.new(0, 0, 0), 0.25)
	circle.BackgroundTransparency = math.max(0.2, style.transparency)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = circle
	circle.Parent = parent
	if fx.motion then
		TweenService
			:Create(circle, TweenInfo.new(0.6), { Size = UDim2.fromOffset(420, 420), BackgroundTransparency = 1 })
			:Play()
	else
		TweenService:Create(circle, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
	end
	task.delay(0.7, function()
		circle:Destroy()
	end)
end

local function nextCeremony()
	if showing or #queue == 0 then
		return
	end
	showing = true
	local entry = table.remove(queue, 1) :: any
	local root = screen()
	local color = Ui.rarityColor(entry.rarity)
	local panel = Ui.panel(root, UDim2.fromOffset(340, 170), UDim2.fromScale(0.5, 0.4), Vector2.new(0.5, 0.5))
	panel.Name = "Ceremony"
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 4
	stroke.Parent = panel
	local heading = Ui.label(
		panel,
		Text.get(if entry.replay then "Loot.Ceremony.Replay" else "Loot.Ceremony.Secured"),
		UDim2.new(1, -16, 0, 20),
		UDim2.fromOffset(8, 8),
		13,
		Ui.Colors.Muted
	)
	heading.TextXAlignment = Enum.TextXAlignment.Center
	local name = Ui.label(panel, entry.name, UDim2.new(1, -16, 0, 44), UDim2.fromOffset(8, 30), 20)
	name.TextXAlignment = Enum.TextXAlignment.Center
	name.Font = Enum.Font.GothamBlack
	local rarity =
		Ui.label(panel, string.upper(entry.rarity), UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 78), 15, color)
	rarity.TextXAlignment = Enum.TextXAlignment.Center
	rarity.Font = Enum.Font.GothamBlack
	Captions.cue(Text.format("Loot.Ceremony.Caption", { rarity = entry.rarity }))
	LootCeremony.burst(root, color)
	if fx.motion then
		local scale = Instance.new("UIScale")
		scale.Scale = 0.6
		scale.Parent = panel
		TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end
	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		panel:Destroy()
		showing = false
		nextCeremony()
	end
	local skip = Ui.button(panel, Text.get("Loot.Ceremony.Continue"), UDim2.fromOffset(120, 30), close)
	skip.Position = UDim2.new(0, 12, 1, -40)
	local skipAll = Ui.button(panel, Text.get("Loot.Ceremony.SkipAll"), UDim2.fromOffset(120, 30), function()
		table.clear(queue)
		close()
	end)
	skipAll.Position = UDim2.new(1, -132, 1, -40)
	skipAll.Visible = #queue > 0
	task.delay(Config.CeremonySeconds, close)
end

-- The homecoming line + the verified ceremonies (PX03-060, PX04-12).
function LootCeremony.present(list: { LootPresentation.Ceremony }, secured: number)
	if secured > 0 then
		local root = screen()
		local banner = Ui.label(
			root,
			Text.format("Loot.Homecoming", { count = secured }),
			UDim2.fromOffset(360, 30),
			UDim2.new(0.5, -180, 0, 70),
			16,
			Ui.Colors.Good
		)
		banner.TextXAlignment = Enum.TextXAlignment.Center
		banner.BackgroundTransparency = 0.3
		banner.BackgroundColor3 = Ui.Colors.Panel
		task.delay(4, function()
			banner:Destroy()
		end)
	end
	for _, ceremony in list do
		table.insert(queue, { name = ceremony.name, rarity = ceremony.rarity, replay = false })
	end
	nextCeremony()
end

function LootCeremony.canReplay(item: any): boolean
	return LootPresentation.replayable(item)
end

-- PX04-17: replay a held recorded find (labelled; grants and changes nothing).
function LootCeremony.replay(item: any)
	if not LootPresentation.replayable(item) then
		return
	end
	table.insert(queue, { name = Identification.name(item), rarity = ItemRules.rarityOf(item), replay = true })
	nextCeremony()
end

return LootCeremony
