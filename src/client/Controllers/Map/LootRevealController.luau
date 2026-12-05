--!strict
-- The loot reveal moment (UPDATE_0.2 WP9), display only:
--   * Search: while you hold a container's Search prompt, a ring of 16
--     dots around it lights up; your character crouches (placeholder pose).
--   * Reveal: every item from the server's LootFound pops up as a card with
--     its rarity color, condition badge and value, with a sound per rarity
--     (Config/Rarity Reveal). Epic: a burst. Legendary: a screen flash and
--     falling gold sparks (the server also tells everyone).
-- 0.48 WP06 (Loot048; Shared/Util/LootPresentation, Config/LootPresentation):
--   * each container family reads differently while searching (ring segments,
--     colour, a short "turning the dial" line) and says it opened on the
--     server's LootFound (PX03-051 / 052);
--   * the reveal is rarity-scaled, familiar finds are faster, a first
--     discovery (not yet in the Grimoire) is marked, a big haul folds into
--     "+N more" (Loot All itself is unchanged) (PX03-053..056, PX04-15 / 16);
--   * the find is stage one only: "Carried: extract to keep it". Legendary
--     and above get an anticipation glow, never the full-screen ceremony,
--     which waits for the verified extraction (LootCeremonyController);
--   * every burst goes through the photosensitivity flash gate
--     (Util/LootCeremony.burst = FeedbackRules.allowFlash), the WP04 seam.
-- Flag off = the 0.47 reveal exactly.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProximityPromptService = game:GetService("ProximityPromptService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CurseRules = require(Shared.Util.CurseRules)
local Text = require(Shared.Util.Text)
local Items = require(Shared.Config.Items)
local Rarity = require(Shared.Config.Rarity)
local ItemRules = require(Shared.Util.ItemRules)
local Identification = require(Shared.Util.Identification)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local Captions = require(script.Parent.Parent.Parent.Util.Captions)
local AudioGroups = require(script.Parent.Parent.Parent.Util.AudioGroups)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local LootPresentation = require(Shared.Util.LootPresentation)
local LootConfig = require(Shared.Config.LootPresentation)
local ItemCard = require(Shared.Util.ItemCard)
local GrimoireState = require(script.Parent.Parent.Parent.Util.GrimoireState)
local LootCeremony = require(script.Parent.Parent.Parent.Util.LootCeremony)

local LocalPlayer = Players.LocalPlayer

local LootRevealController = {}

local DOTS = 16
local CARD_SECONDS = 3.5
-- 0.49 F4 [DEFAULT] (0.49 autonomous design): the shortest beat between two
-- find cards (Config/LootPresentation staggers Commons at 0.12 s, which runs
-- a bigger haul together)
local MIN_STAGGER = 0.22

local gui: ScreenGui
local cards: Frame
local searchedFamily: string? = nil -- 0.48 WP06: the family of the container being searched

local function lootOn(): boolean
	return FeatureFlags.isEnabled("Loot048")
end

local function play(rarity: string)
	local reveal = Rarity.Reveal[rarity] or Rarity.Reveal.Common
	local sound = Instance.new("Sound")
	sound.SoundId = reveal.sound
	sound.Volume = reveal.volume
	sound.PlaybackSpeed = reveal.pitch
	AudioGroups.assign(sound, "UI") -- 0.48 Access: volume group (PX06-49)
	sound.Parent = SoundService
	sound:Play()
	Captions.cue(`[{rarity} find chime]`)
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	task.delay(3, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

---------------------------------------------------------------------------
-- Search ring + crouch
---------------------------------------------------------------------------

local ring: BillboardGui? = nil
local ringThread: thread? = nil

local function stopSearch()
	if ringThread then
		task.cancel(ringThread)
		ringThread = nil
	end
	if ring then
		ring:Destroy()
		ring = nil
	end
	local humanoid = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.CameraOffset = Vector3.zero
	end
end

local function startSearch(prompt: ProximityPrompt)
	stopSearch()
	local adornee = prompt.Parent
	if not adornee or not adornee:IsA("BasePart") then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(90, 90)
	board.AlwaysOnTop = true
	board.Adornee = adornee
	board.StudsOffset = Vector3.new(0, 3, 0)
	local dots: { Frame } = {}
	-- 0.48 WP06 (PX03-051): the container family sets the dial
	local count, idle = DOTS, Color3.fromRGB(60, 60, 70)
	if lootOn() then
		local familyName, family = LootPresentation.family(adornee:GetAttribute("ContainerType"))
		searchedFamily = familyName
		count, idle = family.dots, family.color
		board.Size = UDim2.fromOffset(160, 110)
		local verb = Ui.label(board, Text.get(family.verb), UDim2.new(1, 0, 0, 18), UDim2.new(0, 0, 1, -18), 12)
		verb.TextXAlignment = Enum.TextXAlignment.Center
		verb.TextStrokeTransparency = 0.5
	end
	for i = 1, count do
		local angle = (i - 1) / count * math.pi * 2 - math.pi / 2
		local dot = Instance.new("Frame")
		dot.Size = UDim2.fromOffset(9, 9)
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.new(0.5, math.cos(angle) * 36, 0.5, math.sin(angle) * 36)
		dot.BackgroundColor3 = idle
		dot.BorderSizePixel = 0
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = dot
		dot.Parent = board
		table.insert(dots, dot)
	end
	board.Parent = gui
	ring = board
	-- 0.49 F3: the ring only tells the best rarity inside to a Collector's
	-- Monocle wearer (its gear trait); everyone else finds out at the reveal
	local topRarity = if LocalPlayer:GetAttribute("Monocle") == true then adornee:GetAttribute("TopRarity") else nil
	local color = Ui.rarityColor(if typeof(topRarity) == "string" then topRarity else "Common")
		or Color3.fromRGB(255, 230, 150)
	local humanoid = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.CameraOffset = Vector3.new(0, -1.2, 0) -- placeholder crouch
	end
	local duration = math.max(prompt.HoldDuration, 0.05)
	ringThread = task.spawn(function()
		local started = os.clock()
		while true do
			local progress = math.clamp((os.clock() - started) / duration, 0, 1)
			for i, dot in dots do
				dot.BackgroundColor3 = if i / count <= progress then color else idle
			end
			if progress >= 1 then
				break
			end
			task.wait()
		end
	end)
end

---------------------------------------------------------------------------
-- Cards, burst, flash
---------------------------------------------------------------------------

local function burst(color: Color3)
	local circle = Instance.new("Frame")
	circle.AnchorPoint = Vector2.new(0.5, 0.5)
	circle.Position = UDim2.fromScale(0.5, 0.62)
	circle.Size = UDim2.fromOffset(40, 40)
	circle.BackgroundColor3 = color
	circle.BackgroundTransparency = 0.2
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = circle
	circle.Parent = gui
	TweenService:Create(circle, TweenInfo.new(0.6), { Size = UDim2.fromOffset(420, 420), BackgroundTransparency = 1 })
		:Play()
	task.delay(0.7, function()
		circle:Destroy()
	end)
end

local function flash()
	local white = Instance.new("Frame")
	white.Size = UDim2.fromScale(1, 1)
	white.BackgroundColor3 = Color3.fromRGB(255, 240, 190)
	white.BackgroundTransparency = 0.15
	white.ZIndex = 10
	white.Parent = gui
	TweenService:Create(white, TweenInfo.new(0.9), { BackgroundTransparency = 1 }):Play()
	task.delay(1, function()
		white:Destroy()
	end)
	local random = Random.new()
	for _ = 1, 40 do
		local spark = Instance.new("Frame")
		spark.Size = UDim2.fromOffset(6, 6)
		spark.Position = UDim2.fromScale(random:NextNumber(0.1, 0.9), -0.05)
		spark.BackgroundColor3 = Color3.fromRGB(255, random:NextInteger(180, 230), 60)
		spark.BorderSizePixel = 0
		spark.Rotation = random:NextNumber(0, 90)
		spark.ZIndex = 11
		spark.Parent = gui
		local fall = random:NextNumber(1.2, 2.4)
		TweenService:Create(spark, TweenInfo.new(fall, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = spark.Position + UDim2.fromScale(random:NextNumber(-0.1, 0.1), 1.1),
			Rotation = spark.Rotation + 360,
		}):Play()
		task.delay(fall, function()
			spark:Destroy()
		end)
	end
end

local function card(found: any, order: number)
	local template = Items[found.id]
	local color = Ui.rarityColor(found.rarity)
	local frame = Ui.panel(cards, UDim2.fromOffset(150, 96), UDim2.new())
	frame.LayoutOrder = order
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 3
	stroke.Parent = frame
	local name = Ui.label(
		frame,
		-- 0.47 E OB-E-22: a mysterious find shows its rarity teaser (FA-0.47-07)
		if found.u then Identification.name(found) elseif template then template.displayName else found.id,
		UDim2.new(1, -12, 0, 36),
		UDim2.fromOffset(6, 6),
		14
	)
	name.TextWrapped = true
	name.TextXAlignment = Enum.TextXAlignment.Center
	local rarity =
		Ui.label(frame, string.upper(found.rarity), UDim2.new(1, -12, 0, 16), UDim2.fromOffset(6, 44), 12, color)
	rarity.TextXAlignment = Enum.TextXAlignment.Center
	rarity.Font = Enum.Font.GothamBlack
	local condition = if found.c then ItemRules.conditionOf({ id = found.id, c = found.c }) else nil
	local bottom = Ui.label(
		frame,
		if found.u
			then Text.get("Ui.LootReveal.AppraiseToReveal")
			else (if condition then `{condition}  ·  ` else "") .. `{found.value}g`,
		UDim2.new(1, -12, 0, 18),
		UDim2.fromOffset(6, 68),
		13,
		Ui.Colors.Gold
	)
	bottom.TextXAlignment = Enum.TextXAlignment.Center
	-- 0.46 GC.D.13: a cursed find shows its penalty on the card (no silent curses)
	local curse = CurseRules.text({ id = found.id }, Items)
	if curse then
		frame.Size = UDim2.fromOffset(150, 136)
		local warning = Ui.label(
			frame,
			Text.format("Ui.LootReveal.CURSED", { curse = curse }),
			UDim2.new(1, -12, 0, 40),
			UDim2.fromOffset(6, 90),
			11,
			Ui.Colors.Bad
		)
		warning.TextWrapped = true
		warning.TextXAlignment = Enum.TextXAlignment.Center
	end
	-- pop in
	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = frame
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	play(found.rarity)
	local effect = (Rarity.Reveal[found.rarity] or Rarity.Reveal.Common).effect
	if effect == "burst" then
		burst(color)
	elseif effect == "flash" then
		burst(color)
		if not Players.LocalPlayer:GetAttribute("ReducedMotion") then -- 0.3 accessibility setting
			flash()
		end
	end
	task.delay(CARD_SECONDS, function()
		frame:Destroy()
	end)
end

-- 0.48 WP06: one stage-one card (find time) from a LootPresentation step.
local function card048(step: LootPresentation.Step, order: number)
	local found = step.card
	local template = Items[found.id]
	local color = Ui.rarityColor(step.rarity)
	local frame = Ui.panel(cards, UDim2.fromOffset(160, 128), UDim2.new())
	frame.LayoutOrder = order
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = if step.effect == "none" then 2 elseif step.effect == "glow" then 3 else 4
	stroke.Parent = frame
	local top = Ui.label(
		frame,
		if step.first then Text.get("Loot.Reveal.First") else Text.get(`Loot.Purpose.{ItemCard.purposeOf(found)}`),
		UDim2.new(1, -12, 0, 14),
		UDim2.fromOffset(6, 4),
		11,
		if step.first then Ui.Colors.Gold else Ui.Colors.Muted
	)
	top.TextXAlignment = Enum.TextXAlignment.Center
	local name = Ui.label(
		frame,
		if found.u then Identification.name(found) elseif template then template.displayName else found.id,
		UDim2.new(1, -12, 0, 34),
		UDim2.fromOffset(6, 18),
		14
	)
	name.TextXAlignment = Enum.TextXAlignment.Center
	local rarity =
		Ui.label(frame, string.upper(step.rarity), UDim2.new(1, -12, 0, 16), UDim2.fromOffset(6, 54), 12, color)
	rarity.TextXAlignment = Enum.TextXAlignment.Center
	rarity.Font = Enum.Font.GothamBlack
	local condition = if found.c then ItemRules.conditionOf({ id = found.id, c = found.c }) else nil
	local value = Ui.label(
		frame,
		if found.u
			then Text.get("Ui.LootReveal.AppraiseToReveal")
			else (if condition then `{condition}  ·  ` else "") .. `{found.value}g`,
		UDim2.new(1, -12, 0, 16),
		UDim2.fromOffset(6, 72),
		12,
		Ui.Colors.Gold
	)
	value.TextXAlignment = Enum.TextXAlignment.Center
	-- PX04-11: the find is not yours yet
	local carried = Ui.label(
		frame,
		Text.get("Loot.Reveal.Carried"),
		UDim2.new(1, -12, 0, 30),
		UDim2.fromOffset(6, 92),
		11,
		Ui.Colors.Muted
	)
	carried.TextXAlignment = Enum.TextXAlignment.Center
	local curse = CurseRules.text({ id = found.id }, Items) -- GC.D.13: no silent curses
	if curse then
		frame.Size = UDim2.fromOffset(160, 166)
		local warning = Ui.label(
			frame,
			Text.format("Ui.LootReveal.CURSED", { curse = curse }),
			UDim2.new(1, -12, 0, 36),
			UDim2.fromOffset(6, 124),
			11,
			Ui.Colors.Bad
		)
		warning.TextXAlignment = Enum.TextXAlignment.Center
	end
	local fx = LootCeremony.fx()
	if fx.motion then
		local scale = Instance.new("UIScale")
		scale.Scale = if step.familiar then 0.7 else 0.2
		scale.Parent = frame
		TweenService
			:Create(scale, TweenInfo.new(if step.familiar then 0.12 else 0.25, Enum.EasingStyle.Back), { Scale = 1 })
			:Play()
	end
	if step.sound then
		play(step.rarity)
	end
	if step.first then
		Captions.cue(Text.get("Loot.Reveal.FirstCaption"))
	end
	if step.effect == "burst" or step.effect == "anticipation" then
		LootCeremony.burst(gui, color) -- through the photosensitivity gate
	end
	if step.effect == "anticipation" and fx.motion then
		-- a slow glow, never a screen flash: the ceremony waits for extraction
		TweenService:Create(
			stroke,
			TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 2, true),
			{ Thickness = 7 }
		):Play()
	end
	task.delay(step.seconds, function()
		frame:Destroy()
	end)
end

local function reveal048(found: { any })
	stopSearch()
	local snapshot = GrimoireState.get()
	local entries = if type(snapshot) == "table" and type(snapshot.entries) == "table" then snapshot.entries else nil
	local plan = LootPresentation.plan(found, entries)
	local family = if searchedFamily then LootConfig.Families[searchedFamily] else nil
	if family then
		Captions.cue(Text.get(family.opened)) -- PX03-052: opened, on the server's fact
	end
	searchedFamily = nil
	task.spawn(function()
		if plan.more > 0 then
			local more = Ui.panel(cards, UDim2.fromOffset(110, 60), UDim2.new())
			more.LayoutOrder = 0
			local label = Ui.label(
				more,
				Text.format("Loot.Reveal.More", { count = plan.more }),
				UDim2.new(1, -8, 1, 0),
				UDim2.fromOffset(4, 0),
				13
			)
			label.TextXAlignment = Enum.TextXAlignment.Center
			task.delay(2.5, function()
				more:Destroy()
			end)
		end
		for i, step in plan.steps do
			card048(step, i)
			-- 0.49 F4: a 3-5 item haul still reads one card at a time
			task.wait(math.max(step.stagger, MIN_STAGGER))
		end
	end)
end

local function reveal(found: { any })
	if lootOn() then
		reveal048(found)
		return
	end
	stopSearch()
	-- best item last, so the reveal builds up
	local sorted = table.clone(found)
	table.sort(sorted, function(a, b)
		return (table.find(Rarity.Order, a.rarity) or 1) < (table.find(Rarity.Order, b.rarity) or 1)
	end)
	task.spawn(function()
		for i, item in sorted do
			card(item, i)
			task.wait(0.3)
		end
	end)
end

function LootRevealController:Start()
	gui = Ui.screen("LootReveal", 8)
	cards = Instance.new("Frame")
	cards.AnchorPoint = Vector2.new(0.5, 1)
	cards.Position = UDim2.new(0.5, 0, 1, -150)
	cards.Size = UDim2.fromOffset(800, 100)
	cards.BackgroundTransparency = 1
	cards.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = cards
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt)
		if prompt.ActionText == "Search" then
			startSearch(prompt)
		end
	end)
	ProximityPromptService.PromptButtonHoldEnded:Connect(stopSearch)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.ActionText == "Search" then
			task.delay(0.6, stopSearch) -- in case nothing was found
		end
	end)
	Net.get("LootFound").OnClientEvent:Connect(reveal)
end

return LootRevealController
