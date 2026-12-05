--!strict
-- Emotes and inspect cards on screen (0.46 WP16: M11.5, M9.9, FD42.55.d).
-- Display + intent only:
--   emote bar (Wave / Cheer / Bow / Point) -> RequestEmote(id)
--   EmoteShown(userId, id) -> a short bubble over that player's head (the
--     server sends it only to viewers whose Emotes privacy allows it)
--   InspectCard(card) -> a card with level, lineage, Path, gear score, the
--     worn title and achievement badges (public facts only)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Achievements = require(Shared.Config.Achievements)
local Collections047 = require(Shared.Config.Collections047)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Cosmetics = require(Shared.Config.Cosmetics)
local SquadPlay = require(Shared.Config.SquadPlay)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local SocialController = {}

local EMOTES = { { "Wave", "👋" }, { "Cheer", "🎉" }, { "Bow", "🙇" }, { "Point", "👉" } }
local ICON: { [string]: string } = {}
for _, entry in EMOTES do
	ICON[entry[1]] = entry[2]
end

function SocialController:Init(_registry) end

local function bubble(userId: number, emoteId: string)
	local player = Players:GetPlayerByUserId(userId)
	local head = player and player.Character and player.Character:FindFirstChild("Head")
	if not head then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Name = "EmoteBubble"
	board.Size = UDim2.fromOffset(120, 40)
	board.StudsOffset = Vector3.new(0, 3.2, 0)
	board.AlwaysOnTop = true
	board.MaxDistance = 80
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.4
	label.Text = `{ICON[emoteId] or ""} {emoteId}`
	label.Parent = board
	board.Adornee = head
	board.Parent = head
	Debris:AddItem(board, 3)
end

function SocialController:Start()
	local gui = Ui.screen("Social", 20)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	-- emote bar: one toggle button, four emotes
	local bar = Instance.new("Frame")
	bar.BackgroundTransparency = 1
	bar.Size = UDim2.fromOffset(360, 32)
	-- 0.48 redesign: the Menu button is wider (HUD dock above it), so the
	-- emote bar starts after it instead of under it
	local touch = game:GetService("UserInputService").TouchEnabled
	local barX = if not FeatureFlags.isEnabled("Ui048") then 90 elseif touch then 126 else 112
	bar.Position = UDim2.new(0, barX, 1, if FeatureFlags.isEnabled("Ui048") and touch then -44 else -40)
	bar.Parent = gui
	local open = false
	local buttons: { TextButton } = {}
	local toggle = Ui.button(bar, Text.get("Ui.Social.Emotes"), UDim2.fromOffset(64, 30), function()
		open = not open
		for _, button in buttons do
			button.Visible = open
		end
	end)
	toggle.Position = UDim2.fromOffset(0, 0)
	for i, entry in EMOTES do
		local button = Ui.button(bar, entry[2], UDim2.fromOffset(44, 30), function()
			Net.get("RequestEmote"):FireServer(entry[1])
		end)
		button.Position = UDim2.fromOffset(70 + (i - 1) * 48, 0)
		button.Visible = false
		table.insert(buttons, button)
	end
	Net.get("EmoteShown").OnClientEvent:Connect(bubble)

	-- 0.46 FD42.54.a loot requests: ask teammates for a kind of loot; the
	-- server delivers only to eligible teammates (squad, blocks, privacy)
	local askOpen = false
	local askButtons: { TextButton } = {}
	local ask = Ui.button(bar, Text.get("Ui.Social.AskSquad"), UDim2.fromOffset(84, 30), function()
		askOpen = not askOpen
		for _, button in askButtons do
			button.Visible = askOpen
		end
	end)
	ask.Position = UDim2.fromOffset(266, 0)
	local kinds: { string } = {}
	for kind in SquadPlay.LootRequest.Kinds do
		if type(kind) == "string" then
			table.insert(kinds, kind)
		end
	end
	table.sort(kinds)
	for i, kind in kinds do
		local button = Ui.button(gui, kind, UDim2.fromOffset(84, 26), function()
			Net.get("RequestLootRequest"):FireServer(kind)
			askOpen = false
			for _, b in askButtons do
				b.Visible = false
			end
		end)
		button.Position = UDim2.new(0, 356, 1, -40 - i * 28)
		button.Visible = false
		table.insert(askButtons, button)
	end
	local function inSquad(): boolean
		local members = LocalPlayer:GetAttribute("SquadMembers")
		return (typeof(members) == "string" and members ~= "") or LocalPlayer:GetAttribute("InRun") == true
	end
	ask.Visible = inSquad()
	LocalPlayer:GetAttributeChangedSignal("SquadMembers"):Connect(function()
		ask.Visible = inSquad()
	end)
	LocalPlayer:GetAttributeChangedSignal("InRun"):Connect(function()
		ask.Visible = inSquad()
	end)
	local requests = Ui.label(gui, "", UDim2.fromOffset(320, 60), UDim2.new(0, barX, 1, -110), 14)
	requests.TextYAlignment = Enum.TextYAlignment.Bottom
	local askLines: { { text: string, at: number } } = {}
	Net.get("LootRequest").OnClientEvent:Connect(function(_userId: number, name: string, kind: string)
		local what = SquadPlay.LootRequest.Kinds[kind] or kind
		table.insert(askLines, { text = `{name} asks for {what}`, at = os.clock() })
		while #askLines > 3 do
			table.remove(askLines, 1)
		end
	end)
	task.spawn(function()
		while gui.Parent do
			task.wait(0.5)
			local shown = {}
			for i = #askLines, 1, -1 do
				if os.clock() - askLines[i].at > SquadPlay.LootRequest.ShowSeconds then
					table.remove(askLines, i)
				end
			end
			for _, line in askLines do
				table.insert(shown, line.text)
			end
			requests.Text = table.concat(shown, "\n")
		end
	end)

	-- inspect card
	local card = Ui.panel(gui, UDim2.fromOffset(320, 260), UDim2.fromScale(0.5, 0.4), Vector2.new(0.5, 0.5))
	card.Visible = false
	local body = Ui.label(card, "", UDim2.new(1, -20, 1, -56), UDim2.fromOffset(10, 8), 14)
	body.TextWrapped = true
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top
	local close = Ui.button(card, Text.get("Ui.Social.Close"), UDim2.fromOffset(100, 32), function()
		card.Visible = false
	end)
	close.Position = UDim2.new(1, -110, 1, -42)
	Net.get("InspectCard").OnClientEvent:Connect(function(info: any)
		local lines = { `{info.name}  ·  level {info.level}` }
		if info.title and Cosmetics[info.title] then
			table.insert(lines, `"{Cosmetics[info.title].displayName}"`)
		end
		table.insert(lines, `Lineage: {info.lineage or "unknown"}   Path: {info.path or "none"}`)
		table.insert(lines, `Gear score: {info.gearScore}`)
		-- 0.48 WP10 PX03-099 (Social048): what they visibly wear
		if type(info.gear) == "table" and #info.gear > 0 then
			table.insert(lines, Text.format("Ui.SocialHub.Wearing", { list = table.concat(info.gear, ", ") }))
		end
		local badges = {}
		for _, id in info.badges or {} do
			-- 0.47 G seams (OB-G-27): collection completion achievements by name too
			local achievement = Achievements.ById[id] or Collections047.AchievementById[id]
			table.insert(badges, if achievement then achievement.displayName else id)
		end
		table.insert(
			lines,
			`Achievements ({#badges}): {if #badges > 0 then table.concat(badges, ", ") else "none yet"}`
		)
		body.Text = table.concat(lines, "\n")
		card.Visible = true
	end)
end

return SocialController
