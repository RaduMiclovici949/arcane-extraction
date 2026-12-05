--!strict
-- 0.48 WP01 prologue HUD (Prologue048; display + intent only). Shows the
-- server's PrologueEvent facts: Holt's line, one contextual hint, the Flood
-- Bell inspection card (Take / Close), the "Carried · bring to the arch" chip
-- with a swinging clapper, the eight Town Hall Arch segments, the safe return
-- (the same bell on the Tavern counter + Keep card), the lesson list, the
-- Ward pulse / wand trial readouts, and shows the counter keepsake prompt
-- only to eligible players. Sends RequestPrologue intents (Take, Replay,
-- Leave, Lessons) and RequestTutorial("Skip") for the two-tap skip.
-- Muted play: every sound beat has a visual (clapper, segments, "Banked").
-- Reduced motion (Settings): no swinging, no flashes; static equivalents.
-- Touch: every action is a Ui button or a ProximityPrompt (tap). Placeholder
-- look (final art and audio 0.5).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local Prologue = require(Shared.Config.Prologue048)
local PrologueRules = require(Shared.Util.PrologueRules)
local Lineages = require(Shared.Config.Lineages)
local Modal = require(script.Parent.Parent.Parent.Util.Modal)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer
local PrologueController = {}

local RequestPrologue = Net.get("RequestPrologue")
local RequestTutorial = Net.get("RequestTutorial")

local BRONZE = Color3.fromRGB(176, 141, 87)

local function reducedMotion(): boolean
	return LocalPlayer:GetAttribute("ReducedMotion") == true
end

function PrologueController:Start()
	local gui = Ui.screen("Prologue", 9)

	-- Top banner: Holt's line + the one hint + skip / leave
	local banner = Ui.panel(gui, UDim2.fromOffset(420, 78), UDim2.new(0.5, 0, 0, 64), Vector2.new(0.5, 0))
	banner.Name = "PrologueBanner"
	banner.Visible = false
	local line = Ui.label(banner, "", UDim2.new(1, -90, 0, 34), UDim2.fromOffset(10, 4), 14)
	line.TextYAlignment = Enum.TextYAlignment.Top
	local hint = Ui.label(banner, "", UDim2.new(1, -90, 0, 34), UDim2.fromOffset(10, 40), 14, Ui.Colors.Gold)
	hint.Font = Enum.Font.GothamBold
	hint.TextYAlignment = Enum.TextYAlignment.Top
	local replay = false
	local confirming = 0
	local skip: TextButton
	skip = Ui.button(banner, Text.get("Ui.Prologue.Skip"), UDim2.fromOffset(72, 30), function()
		if replay then
			RequestPrologue:FireServer("Leave")
			return
		end
		if confirming > os.clock() then
			confirming = 0
			RequestTutorial:FireServer("Skip")
			return
		end
		confirming = os.clock() + 3
		skip.Text = Text.get("Ui.Prologue.SkipConfirm")
		task.delay(3, function()
			if confirming <= os.clock() then
				skip.Text = Text.get(if replay then "Ui.Prologue.Leave" else "Ui.Prologue.Skip")
			end
		end)
	end, Color3.fromRGB(80, 80, 90))
	skip.Position = UDim2.new(1, -80, 0, 8)

	-- Carried chip (bell glyph + clapper) and the arch segments
	local chip = Ui.panel(gui, UDim2.fromOffset(260, 40), UDim2.new(0.5, 0, 0, 148), Vector2.new(0.5, 0))
	chip.Visible = false
	local bell = Instance.new("Frame")
	bell.Size = UDim2.fromOffset(22, 22)
	bell.Position = UDim2.fromOffset(10, 9)
	bell.BackgroundColor3 = BRONZE
	bell.Parent = chip
	local clapper = Instance.new("Frame")
	clapper.Size = UDim2.fromOffset(6, 8)
	clapper.AnchorPoint = Vector2.new(0.5, 0)
	clapper.Position = UDim2.new(0.5, 0, 1, -2)
	clapper.BackgroundColor3 = Color3.fromRGB(92, 64, 40)
	clapper.Parent = bell
	local chipText =
		Ui.label(chip, Text.get("Ui.Prologue.Carried"), UDim2.new(1, -44, 1, 0), UDim2.fromOffset(40, 0), 14)
	chipText.TextYAlignment = Enum.TextYAlignment.Center

	local gate = Ui.panel(gui, UDim2.fromOffset(300, 54), UDim2.new(0.5, 0, 1, -230), Vector2.new(0.5, 1))
	gate.Visible = false
	Ui.label(gate, Text.get("Ui.Prologue.Gate"), UDim2.new(1, -20, 0, 18), UDim2.fromOffset(10, 4), 13)
	local segs: { Frame } = {}
	for i = 1, Prologue.Segments do
		local seg = Instance.new("Frame")
		seg.Size = UDim2.new(1 / Prologue.Segments, -4, 0, 18)
		seg.Position = UDim2.new((i - 1) / Prologue.Segments, 2, 0, 28)
		seg.BackgroundColor3 = Color3.fromRGB(70, 80, 100)
		seg.BorderSizePixel = 0
		seg.Parent = gate
		segs[i] = seg
	end
	local channel: { endsAt: number, duration: number }? = nil

	-- Cards: inspection / safe return / lessons / readouts (one at a time)
	local card = Ui.panel(gui, UDim2.fromOffset(340, 210), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	card.Visible = false
	local cardTitle = Ui.label(card, "", UDim2.new(1, -20, 0, 22), UDim2.fromOffset(10, 8), 17)
	cardTitle.Font = Enum.Font.GothamBold
	local cardBody = Ui.label(card, "", UDim2.new(1, -20, 0, 130), UDim2.fromOffset(10, 34), 13)
	cardBody.TextYAlignment = Enum.TextYAlignment.Top
	local buttons = Instance.new("Frame")
	buttons.BackgroundTransparency = 1
	buttons.Size = UDim2.new(1, -20, 0, 34)
	buttons.Position = UDim2.new(0, 10, 1, -42)
	buttons.Parent = card
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 8)
	layout.Parent = buttons

	-- 0.48 final acceptance: the card is a modal sheet, so the book and a
	-- station window never draw over it (opening one closes the other) and no
	-- press on it can cast (client/Util/CastGuard).
	local function hideCard()
		card.Visible = false
	end
	Modal.register("PrologueCard", "sheet", hideCard)
	local function closeCard()
		if card.Visible then
			card.Visible = false
			Modal.closed("PrologueCard")
		end
	end
	local function showCard(title: string, body: string, actions: { { text: string, onClick: () -> () } })
		for _, child in buttons:GetChildren() do
			if child:IsA("GuiButton") then
				child:Destroy()
			end
		end
		cardTitle.Text = title
		cardBody.Text = body
		for _, action in actions do
			Ui.button(buttons, action.text, UDim2.fromOffset(150, 32), action.onClick)
		end
		-- every button fits on the card (the lesson list has four)
		card.Size = UDim2.fromOffset(math.max(340, #actions * 158 + 12), 210)
		card.Visible = true
		Modal.opened("PrologueCard")
	end

	local function bellLines(value: any): string
		local lines = {
			Text.get("Ui.Prologue.Card.Keepsake"),
			Text.get("Ui.Prologue.Card.Story"),
			Text.get("Ui.Prologue.Card.Keep"),
		}
		if typeof(value) == "number" then
			table.insert(lines, Text.format("Ui.Prologue.Card.Value", { gold = value }))
		end
		return table.concat(lines, "\n")
	end

	local lineUntil = 0
	local function setLine(key: string?)
		line.Text = if key then Text.get(key) else ""
		lineUntil = os.clock() + 6
	end

	-- The same bell on the warm Tavern counter (client-only display)
	local counterBell: Model? = nil
	local function placeCounterBell()
		if counterBell then
			counterBell:Destroy()
		end
		for _, part in CollectionService:GetTagged(MapTags.Station) do
			if part:IsA("BasePart") and part:GetAttribute("Station") == "Shop" and part:IsDescendantOf(workspace) then
				local model = Instance.new("Model")
				model.Name = "CounterFloodBell"
				local top = part.CFrame * CFrame.new(-3, part.Size.Y / 2 + 0.9, 0)
				local body = Instance.new("Part")
				body.Shape = Enum.PartType.Cylinder
				body.Size = Vector3.new(1.4, 1.3, 1.3)
				body.CFrame = top * CFrame.Angles(0, 0, math.rad(90))
				body.Color = BRONZE
				body.Material = Enum.Material.Metal
				body.Anchored = true
				body.CanCollide = false
				body.Parent = model
				local mud = body:Clone()
				mud.Size = Vector3.new(0.12, 1.36, 1.36)
				mud.CFrame = top * CFrame.new(0, -0.2, 0) * CFrame.Angles(0, 0, math.rad(90))
				mud.Color = Color3.fromRGB(92, 64, 40)
				mud.Material = Enum.Material.SmoothPlastic
				mud.Parent = model
				model.Parent = workspace
				counterBell = model
				task.delay(90, function()
					if counterBell == model then
						model:Destroy()
						counterBell = nil
					end
				end)
				return
			end
		end
	end

	-- Keepsake prompt: shown only to eligible players (the server re-checks)
	local eligible = false
	local function applyOffer()
		for _, part in CollectionService:GetTagged(Prologue.KeepsakeTag) do
			local prompt = part:FindFirstChildOfClass("ProximityPrompt")
			if prompt then
				prompt.Enabled = eligible
			end
		end
	end
	CollectionService:GetInstanceAddedSignal(Prologue.KeepsakeTag):Connect(function()
		task.defer(applyOffer)
	end)

	-- Readout panel for the Ward lane and the wand trial
	local readout = Ui.panel(gui, UDim2.fromOffset(280, 64), UDim2.new(1, -16, 0.5, 0), Vector2.new(1, 0.5))
	readout.Visible = false
	local readoutText = Ui.label(readout, "", UDim2.new(1, -20, 1, -8), UDim2.fromOffset(10, 4), 13)
	readoutText.TextYAlignment = Enum.TextYAlignment.Top

	local warn = Ui.panel(gui, UDim2.fromOffset(180, 30), UDim2.new(0.5, 0, 0, 30), Vector2.new(0.5, 0))
	warn.Visible = false
	warn.BackgroundColor3 = Color3.fromRGB(120, 60, 20)
	local warnText = Ui.label(warn, Text.get("Prologue.Sign.Sweep"), UDim2.fromScale(1, 1), nil, 14)
	warnText.TextXAlignment = Enum.TextXAlignment.Center

	local hit = Instance.new("Frame")
	hit.Size = UDim2.fromScale(1, 1)
	hit.BackgroundTransparency = 1
	hit.Visible = false
	hit.Parent = gui
	local hitStroke = Instance.new("UIStroke")
	hitStroke.Color = Color3.fromRGB(230, 90, 60)
	hitStroke.Thickness = 10
	hitStroke.Parent = hit

	local stage: string? = nil
	Net.get("PrologueEvent").OnClientEvent:Connect(function(data: any)
		if typeof(data) ~= "table" or typeof(data.kind) ~= "string" then
			return
		end
		local kind = data.kind
		if kind == "Stage" then
			-- PX01-03 personality before statistics: who you are, no numbers
			if stage == nil and data.stage == "Fight" and data.replay ~= true then
				local lineage = Lineages.ById[LocalPlayer:GetAttribute("Lineage") :: any]
				if lineage then
					line.Text = Text.format("Ui.Prologue.Identity", {
						lineage = lineage.displayName,
						family = lineage.family,
					})
					lineUntil = os.clock() + 6
				end
			end
			stage = data.stage
			replay = data.replay == true
			skip.Text = Text.get(if replay then "Ui.Prologue.Leave" else "Ui.Prologue.Skip")
			banner.Visible = true
			if stage ~= "Carry" then
				chip.Visible = false
			end
		elseif kind == "Say" and typeof(data.key) == "string" then
			setLine(data.key)
		elseif kind == "Hint" then
			hint.Text = if typeof(data.key) == "string" then Text.get(data.key) else ""
		elseif kind == "Inspect" then
			showCard(Text.get("Ui.Prologue.Card.Title"), bellLines(data.value), {
				{
					text = Text.get("Ui.Prologue.Card.Take"),
					onClick = function()
						RequestPrologue:FireServer("Take")
						closeCard()
					end,
				},
				{ text = Text.get("Ui.Prologue.Card.Close"), onClick = closeCard },
			})
		elseif kind == "Carried" then
			chip.Visible = data.on == true
		elseif kind == "Channel" then
			if data.active and typeof(data.endsAt) == "number" and typeof(data.duration) == "number" then
				channel = { endsAt = data.endsAt, duration = data.duration }
				gate.Visible = true
			else
				channel = nil
				gate.Visible = false
			end
		elseif kind == "Sweep" then
			warn.Visible = true
			task.delay(typeof(data.seconds) == "number" and data.seconds or 1.5, function()
				warn.Visible = false
			end)
		elseif kind == "SweepHit" then
			hit.Visible = true
			hitStroke.Transparency = if reducedMotion() then 0.5 else 0
			task.delay(0.4, function()
				hit.Visible = false
			end)
		elseif kind == "Home" then
			stage, channel = nil, nil
			banner.Visible, chip.Visible, gate.Visible, warn.Visible = false, false, false, false
			hint.Text = ""
			if data.why == "banked" then
				placeCounterBell()
				showCard(
					Text.get("Ui.Prologue.Home.Title"),
					`{Text.get("Ui.Prologue.Banked")}\n{bellLines(data.value)}`,
					{
						{ text = Text.get("Ui.Prologue.Home.Keep"), onClick = closeCard },
					}
				)
			end
		elseif kind == "Lessons" and typeof(data.list) == "table" then
			local actions = {}
			for _, id in data.list do
				if typeof(id) == "string" and Prologue.LessonById[id] then
					table.insert(actions, {
						text = Text.get(`Ui.Prologue.Lesson.{id}`),
						onClick = function()
							RequestPrologue:FireServer("Replay", id)
							closeCard()
						end,
					})
				end
			end
			table.insert(actions, { text = Text.get("Ui.Prologue.Close"), onClick = closeCard })
			showCard(Text.get("Ui.Prologue.Lessons.Title"), Text.get("Ui.Prologue.Lessons.Note"), actions)
		elseif kind == "Offer" then
			eligible = data.eligible == true
			applyOffer()
		elseif kind == "Ward" then
			readout.Visible = data.active == true
			readoutText.Text = Text.get("Prologue.Ward.Started")
		elseif kind == "Pulse" then
			readout.Visible = true
			readoutText.Text = if data.caught
				then Text.get("Prologue.Ward.Caught")
				else Text.format("Prologue.Ward.Hit", { amount = tonumber(data.amount) or 0 })
		elseif kind == "Trial" then
			local phase = data.phase
			readout.Visible = phase ~= "Ended"
			if phase == "Oak" then
				readoutText.Text = Text.get("Prologue.Trial.Start")
			elseif phase == "OakPlus" then
				readoutText.Text = Text.get("Prologue.Trial.Next")
			elseif phase == "Done" then
				readoutText.Text = Text.format("Prologue.Trial.Result", {
					a = tonumber(data.a) or 0,
					b = tonumber(data.b) or 0,
					ma = string.format("%.2f", tonumber(data.ma) or 1),
					mb = string.format("%.2f", tonumber(data.mb) or 1),
				})
			end
		end
	end)

	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	Modal.yieldSelection(gui, "PrologueCard")

	-- PX08-53 (no empty panels): when Holt has nothing to say and no hint is
	-- up, the banner shows the stage's plain goal instead of an empty box
	local GOAL = { Fight = "Prologue.Hint.Aim", Recess = "Prologue.Hint.Recess", Carry = "Prologue.Hint.Arch" }
	local goalShown: string? = nil
	RunService.Heartbeat:Connect(function()
		if line.Text ~= "" and goalShown == nil and os.clock() > lineUntil then
			line.Text = ""
		end
		local goal = if stage and hint.Text == "" then GOAL[stage] else nil
		if goalShown and (goal ~= goalShown or os.clock() <= lineUntil) then
			if os.clock() > lineUntil then
				line.Text = ""
			end
			goalShown = nil
		end
		if goal and goalShown == nil and line.Text == "" then
			line.Text = Text.get(goal)
			goalShown = goal
		end
		if channel then
			local now = workspace:GetServerTimeNow()
			local elapsed = channel.duration - math.max(0, channel.endsAt - now)
			local filled = PrologueRules.segments(elapsed, channel.duration)
			for i, seg in segs do
				seg.BackgroundColor3 = if i <= filled
					then Color3.fromRGB(150, 210, 255)
					else Color3.fromRGB(70, 80, 100)
			end
		end
		-- the carried bell's clapper swings (static while reduced motion is on)
		if chip.Visible and not reducedMotion() then
			clapper.Rotation = math.sin(os.clock() * 3) * 18
		else
			clapper.Rotation = 0
		end
	end)
	-- other panels stay quiet while the opening runs (PX01-17): the attribute
	-- "Prologue" is the shared seam (TutorialController, IdentityController)
	LocalPlayer:GetAttributeChangedSignal("Prologue"):Connect(function()
		if LocalPlayer:GetAttribute("Prologue") == nil and stage == nil then
			banner.Visible = false
		end
	end)
end

return PrologueController
