--!strict
-- 0.48 WP10 Social window (Social048; docs/audits/0.48/SOCIAL.md). Display +
-- intent only; every fact comes from the server's read models.
--   Squad   SquadReadiness: each member's admission (the queue's own words),
--           gear, kit, packing and Ready mark; maps open to everyone;
--           matchmaking status; quiet-server alternatives; personal credit
--           rules; regroup (re-invite through the normal RequestSquadInvite).
--   Cues    preset squad cues (RequestSquadCue), no typing.
--   Play    wizard emotes / harmless magic play (RequestMagicPlay), hubs only.
--   Stories your verified accomplishments (StoriesSnapshot).
--   Safety  Quiet session, and per player: mute (this session), block
--           (Roblox's own prompt) and how to report (Roblox's own menu).
-- Opens with U or the touch "Social" button; never modal, always closable.
-- Placeholder look (final art 0.5).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local DisplayNames = require(Shared.Util.DisplayNames)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Maps = require(Shared.Config.Maps)
local Config = require(Shared.Config.Social048)
local ClientUtil = script.Parent.Parent.Parent.Util
local Ui = require(ClientUtil.Ui)
local TouchActions = require(ClientUtil.TouchActions)
local SocialMute = require(ClientUtil.SocialMute)

local LocalPlayer = Players.LocalPlayer

local SocialHubController = {}

local TABS = { "Squad", "Cues", "Play", "Stories", "Safety" }
local TONE: { [string]: Color3 } = {
	Good = Color3.fromRGB(150, 230, 160),
	Warn = Color3.fromRGB(255, 200, 120),
	Info = Color3.fromRGB(225, 225, 235),
}

local gui: ScreenGui
local panel: Frame
local list: ScrollingFrame
local tab = "Squad"
local readiness: any = nil
local stories: any = nil
local safety: any = nil

local function rowHeight(): number
	return if TouchActions.enabled() then 40 else 28
end

local function line(text: string, color: Color3?, height: number?)
	local label = Ui.label(list, text, UDim2.new(1, -8, 0, height or 20), nil, 13, color)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.LayoutOrder = #list:GetChildren()
	return label
end

local function header(key: string)
	local label = line(Text.get(key), Ui.Colors.Gold, 22)
	label.Font = Enum.Font.GothamBold
end

local function button(text: string, onClick: () -> ()): TextButton
	local b = Ui.button(list, text, UDim2.new(1, -8, 0, rowHeight()), onClick)
	b.LayoutOrder = #list:GetChildren()
	return b
end

local function lines(rows: any)
	for _, row in (if type(rows) == "table" then rows else {}) :: { any } do
		line(`• {row.text}`, TONE[row.tone] or TONE.Info)
	end
end

local render: () -> ()

local function renderSquad()
	if not readiness then
		line(Text.get("Ui.SocialHub.Loading"))
		return
	end
	line(Text.format("Ui.SocialHub.ForMap", { name = readiness.mapName }), Ui.Colors.Gold)
	for _, id in Maps.Order do
		if id ~= readiness.mapId then
			local map = Maps.ById[id]
			button(
				Text.format("Ui.SocialHub.CheckMap", { name = map and map.displayName or DisplayNames.region(id) }),
				function()
					Net.get("RequestSquadReady"):FireServer("View", id)
				end
			)
		end
	end
	if readiness.summary then
		line(readiness.summary.text, TONE[readiness.summary.tone])
	end
	for _, row in readiness.rows do
		local mark = if row.ready then Text.get("Ui.SocialHub.ReadyMark") else Text.get("Ui.SocialHub.NotReadyMark")
		line(`{row.name}  ·  {mark}`, Ui.Colors.Text).Font = Enum.Font.GothamBold
		lines(row.lines)
	end
	button(Text.get(if readiness.ready then "Ui.SocialHub.Unready" else "Ui.SocialHub.Ready"), function()
		Net.get("RequestSquadReady"):FireServer("Ready", not readiness.ready)
	end)
	if readiness.mentoring then
		line(readiness.mentoring, TONE.Good)
	end
	header("Ui.SocialHub.SharedMaps")
	if #readiness.maps == 0 then
		line(Text.get("Ui.SocialHub.NoSharedMaps"), TONE.Warn)
	end
	for _, map in readiness.maps do
		line(`• {map.name}`, TONE.Good)
	end
	header("Ui.SocialHub.Matchmaking")
	lines(readiness.match)
	if #readiness.alternatives > 0 then
		header("Ui.SocialHub.Alternatives")
		for _, text in readiness.alternatives do
			line(`• {text}`)
		end
	end
	if #readiness.regroup > 0 and PlaceInfo.kind() == "Tavern" then
		header("Ui.SocialHub.Regroup")
		for _, row in readiness.regroup do
			button(Text.format("Ui.SocialHub.InviteAgain", { name = row.name }), function()
				Net.get("RequestSquadInvite"):FireServer(row.userId)
			end)
		end
	end
	header("Ui.SocialHub.Credit")
	lines(readiness.credit)
end

local function renderCues()
	line(Text.get("Ui.SocialHub.CuesHelp"))
	if safety and safety.presetWords == false then
		line(Text.get("Ui.SocialHub.CuesUnavailable"), TONE.Warn)
		return
	end
	for _, cue in Config.Cues do
		button(`{cue.icon}  {Text.get(`Social.Cue.{cue.key}`)}`, function()
			Net.get("RequestSquadCue"):FireServer(cue.key)
		end)
	end
end

local function nearestOther(): Player?
	local me = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local best: Player?, bestDistance = nil, Config.PlayRange
	for _, other in Players:GetPlayers() do
		local root = other.Character and other.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if other ~= LocalPlayer and me and root then
			local distance = (root.Position - me.Position).Magnitude
			if distance <= bestDistance then
				best, bestDistance = other, distance
			end
		end
	end
	return best
end

local function renderPlay()
	line(Text.get("Ui.SocialHub.PlayHelp"))
	if not Config.PlaySpaces[PlaceInfo.kind()] then
		line(Text.get("Social.Play.Space"), TONE.Warn)
		return
	end
	for _, play in Config.Plays do
		local label = Text.get(`Social.Play.Name.{play.id}`)
		button(`{play.icon}  {label}`, function()
			if play.targeted then
				local target = nearestOther()
				if target then
					Net.get("RequestMagicPlay"):FireServer(play.id, target.UserId)
				else
					line(Text.get("Social.Play.NoTarget"), TONE.Warn)
				end
			else
				Net.get("RequestMagicPlay"):FireServer(play.id)
			end
		end)
	end
end

local function renderStories()
	if not stories then
		line(Text.get("Ui.SocialHub.Loading"))
		return
	end
	for _, text in stories.totals do
		line(text, Ui.Colors.Gold)
	end
	if #stories.entries == 0 then
		line(Text.get("Ui.SocialHub.NoStories"))
	end
	for _, entry in stories.entries do
		line(`{os.date("%Y-%m-%d", entry.at)}  {entry.text}`)
	end
end

local function renderSafety()
	local quiet = safety and safety.quiet == true
	line(Text.get(if quiet then "Ui.SocialHub.QuietOn" else "Ui.SocialHub.QuietOff"))
	button(Text.get(if quiet then "Ui.SocialHub.EndQuiet" else "Ui.SocialHub.StartQuiet"), function()
		Net.get("RequestSocialSafety"):FireServer("Quiet", not quiet)
	end)
	line(Text.get("Ui.SocialHub.PrivacyHint"))
	line(Text.get("Ui.SocialHub.ReportHow"), TONE.Info)
	for _, other in Players:GetPlayers() do
		if other ~= LocalPlayer then
			line(other.DisplayName, Ui.Colors.Text).Font = Enum.Font.GothamBold
			local muted = SocialMute.is(other.UserId)
			button(Text.get(if muted then "Ui.SocialHub.Unmute" else "Ui.SocialHub.Mute"), function()
				SocialMute.set(other.UserId, not muted)
				-- the existing voice-channel mute (CommsService) too
				Net.get("RequestCommsSettings"):FireServer({ [if muted then "unmute" else "mute"] = other.UserId })
				render()
			end)
			button(Text.get("Ui.SocialHub.Block"), function()
				pcall(function()
					StarterGui:SetCore("PromptBlockPlayer", other)
				end)
			end)
		end
	end
end

render = function()
	if not panel or not panel.Visible then
		return
	end
	Ui.clearRows(list)
	if tab == "Squad" then
		renderSquad()
	elseif tab == "Cues" then
		renderCues()
	elseif tab == "Play" then
		renderPlay()
	elseif tab == "Stories" then
		renderStories()
	else
		renderSafety()
	end
end

local function open(name: string)
	tab = name
	panel.Visible = true
	if name == "Squad" then
		Net.get("RequestSquadReady"):FireServer("View")
	elseif name == "Stories" then
		Net.get("RequestStories"):FireServer()
	elseif name == "Safety" or name == "Cues" then
		Net.get("RequestSocialSafety"):FireServer("View")
	end
	render()
end

function SocialHubController:Init(_registry) end

function SocialHubController:Start()
	if not FeatureFlags.isEnabled("Social048") then
		return -- flag off: no window, no key, no button
	end
	gui = Ui.screen("SocialHub", 8)
	local touch = TouchActions.enabled()
	panel = Ui.panel(
		gui,
		UDim2.fromOffset(if touch then 340 else 420, if touch then 300 else 440),
		UDim2.fromScale(0.5, 0.5),
		Vector2.new(0.5, 0.5)
	)
	panel.Visible = false
	local tabWidth = 1 / #TABS
	for index, name in TABS do
		local b = Ui.button(
			panel,
			Text.get(`Ui.SocialHub.Tab.{name}`),
			UDim2.new(tabWidth, -4, 0, rowHeight()),
			function()
				open(name)
			end
		)
		b.Position = UDim2.new(tabWidth * (index - 1), 2, 0, 4)
	end
	list = Ui.list(panel, UDim2.new(1, -12, 1, -(rowHeight() + 52)), UDim2.fromOffset(6, rowHeight() + 10))
	local close = Ui.button(panel, Text.get("Ui.SocialHub.Close"), UDim2.fromOffset(100, rowHeight()), function()
		panel.Visible = false
	end)
	close.Position = UDim2.new(1, -106, 1, -(rowHeight() + 6))
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	Net.get("SquadReadiness").OnClientEvent:Connect(function(view: any)
		if type(view) == "table" then
			readiness = view
			if tab == "Squad" then
				render()
			end
		end
	end)
	Net.get("StoriesSnapshot").OnClientEvent:Connect(function(view: any)
		if type(view) == "table" then
			stories = view
			if tab == "Stories" then
				render()
			end
		end
	end)
	Net.get("SocialSafety").OnClientEvent:Connect(function(state: any)
		if type(state) == "table" then
			safety = state
			if tab == "Safety" or tab == "Cues" then
				render()
			end
		end
	end)
	TouchActions.bind("SocialHub", Text.get("Ui.SocialHub.Toggle"), 64, function(_, state)
		if state == Enum.UserInputState.Begin then
			if panel.Visible then
				panel.Visible = false
			else
				open(tab)
			end
		end
		return Enum.ContextActionResult.Pass
	end, Enum.KeyCode.U)
end

return SocialHubController
