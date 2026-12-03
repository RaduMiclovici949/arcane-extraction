--!strict
-- Squad / Watch communication controls (Update 0.45; server: CommsService).
-- Display and intent only: the server decides who is in which channel.
--   * Comms button (shown while you are in a channel, attribute
--     "CommsChannel"): preset quick messages, ping type, voice toggles.
--   * Ping: the Ping button or Z pings your aim point with the chosen type.
--   * Incoming pings: a marker for Comms.PingSeconds; incoming quick
--     messages: a short feed line (and the chat's channel tabs show the
--     text channels Roblox filters).
--   * Sends Roblox's own block list once, so blocked players never share a
--     voice channel with you (blocks also apply to Roblox chat).
-- Inert while SquadComms is off.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Comms = require(Shared.Config.Comms)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local CommsController = {}

local InputController: any

local PING_COLORS: { [string]: Color3 } = {
	Location = Color3.fromRGB(120, 190, 255),
	Danger = Color3.fromRGB(255, 80, 80),
	Target = Color3.fromRGB(255, 150, 60),
	Loot = Color3.fromRGB(255, 215, 90),
	Extract = Color3.fromRGB(110, 230, 140),
	Help = Color3.fromRGB(220, 140, 255),
}

local quickText: { [string]: string } = {}
for _, message in Comms.QuickMessages do
	quickText[message.key] = message.text
end

function CommsController:Init(registry)
	InputController = registry.InputController
end

local function sendBlockList()
	local ok, blocked = pcall(function()
		return StarterGui:GetCore("GetBlockedUserIds")
	end)
	if ok and typeof(blocked) == "table" then
		Net.get("RequestCommsSettings"):FireServer({ blocked = blocked })
	end
end

local function showPing(from: Player, position: Vector3, kind: string)
	local anchor = Instance.new("Part")
	anchor.Name = "CommsPing"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = position
	local billboard = Instance.new("BillboardGui")
	billboard.AlwaysOnTop = true
	billboard.Size = UDim2.fromOffset(140, 40)
	billboard.StudsOffset = Vector3.new(0, 3, 0)
	billboard.Parent = anchor
	local color = PING_COLORS[kind] or PING_COLORS.Location
	local label = Ui.label(billboard, `{kind}\n{from.DisplayName}`, UDim2.fromScale(1, 1), nil, 14, color)
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextStrokeTransparency = 0.3
	anchor.Parent = workspace
	task.delay(Comms.PingSeconds, function()
		anchor:Destroy()
	end)
end

function CommsController:Start()
	if not FeatureFlags.isEnabled("SquadComms") then
		return
	end
	-- Chat tabs show the squad / Watch Radio channels you belong to.
	pcall(function()
		local tabs = TextChatService:FindFirstChildOfClass("ChannelTabsConfiguration")
		if tabs then
			tabs.Enabled = true
		end
	end)

	local gui = Ui.screen("Comms", 6)
	local pingKind = Comms.PingKinds[1]
	local squadVoice, watchVoice = true, true

	local toggle = Ui.button(gui, Text.get("Ui.Comms.Comms"), UDim2.fromOffset(90, 30), function() end)
	toggle.Position = UDim2.new(0, 12, 1, -170)
	local pingButton = Ui.button(gui, Text.get("Ui.Comms.Ping"), UDim2.fromOffset(90, 30), function()
		Net.get("RequestPing"):FireServer(InputController:GetAimPoint(), pingKind)
	end)
	pingButton.Position = UDim2.new(0, 12, 1, -134)

	local panel = Ui.panel(gui, UDim2.fromOffset(260, 300), UDim2.new(0, 110, 1, -310))
	panel.Visible = false
	local title = Ui.label(panel, "", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 6), 15)
	local list = Ui.list(panel, UDim2.new(1, -16, 1, -36), UDim2.fromOffset(8, 32))

	local feed = Ui.label(gui, "", UDim2.fromOffset(320, 80), UDim2.new(0, 12, 1, -260), 14)
	feed.TextYAlignment = Enum.TextYAlignment.Bottom
	feed.TextStrokeTransparency = 0.4
	local lines: { string } = {}
	local function addLine(text: string)
		table.insert(lines, text)
		while #lines > 4 do
			table.remove(lines, 1)
		end
		feed.Text = table.concat(lines, "\n")
		task.delay(12, function()
			local index = table.find(lines, text)
			if index then
				table.remove(lines, index)
				feed.Text = table.concat(lines, "\n")
			end
		end)
	end

	local function render()
		Ui.clearRows(list)
		local channel = LocalPlayer:GetAttribute("CommsChannel")
		local onWatch = LocalPlayer:GetAttribute("CommsWatch") == true
		title.Text = if typeof(channel) == "string"
			then Text.format("Ui.Comms.Channel", { channel = channel })
			else Text.get("Ui.Comms.NoChannel")
		local order = 0
		local function add(text: string, onClick: () -> (), color: Color3?)
			order += 1
			local button = Ui.button(list, text, UDim2.new(1, -8, 0, 28), onClick, color)
			button.LayoutOrder = order
		end
		for _, message in Comms.QuickMessages do
			if not message.watch or onWatch then
				add(message.text, function()
					Net.get("RequestQuickMessage"):FireServer(message.key)
				end)
			end
		end
		for _, kind in Comms.PingKinds do
			add(
				if kind == pingKind
					then Text.format("Ui.Comms.PingType", { kind = kind })
					else Text.format("Ui.Comms.PingType2", { kind = kind }),
				function()
					pingKind = kind
					render()
				end,
				PING_COLORS[kind]
			)
		end
		if LocalPlayer:GetAttribute("CommsVoice") then
			local isWatch = onWatch
			local on = if isWatch then watchVoice else squadVoice
			add(if on then Text.get("Ui.Comms.ChannelVoiceOn") else Text.get("Ui.Comms.ChannelVoiceOff"), function()
				if isWatch then
					watchVoice = not watchVoice
				else
					squadVoice = not squadVoice
				end
				Net.get("RequestCommsSettings"):FireServer({ squadVoice = squadVoice, watchVoice = watchVoice })
				render()
			end)
		end
	end

	toggle.Activated:Connect(function()
		panel.Visible = not panel.Visible
		if panel.Visible then
			render()
		end
	end)

	local function refresh()
		local inChannel = typeof(LocalPlayer:GetAttribute("CommsChannel")) == "string"
		toggle.Visible = inChannel
		pingButton.Visible = inChannel
		if not inChannel then
			panel.Visible = false
		elseif panel.Visible then
			render()
		end
	end
	for _, attribute in { "CommsChannel", "CommsWatch", "CommsVoice" } do
		LocalPlayer:GetAttributeChangedSignal(attribute):Connect(refresh)
	end
	refresh()

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.Z and toggle.Visible then
			Net.get("RequestPing"):FireServer(InputController:GetAimPoint(), pingKind)
		end
	end)

	Net.get("SquadPing").OnClientEvent:Connect(function(from: Player, position: Vector3, kind: string?)
		if typeof(position) == "Vector3" then
			showPing(from, position, kind or Comms.PingKinds[1])
			addLine(`{from.DisplayName} pinged: {kind or Comms.PingKinds[1]}`)
		end
	end)
	Net.get("CommsMessage").OnClientEvent:Connect(function(from: Player, key: string, channel: string)
		local text = quickText[key]
		if text then
			addLine(`[{channel}] {from.DisplayName}: {text}`)
		end
	end)

	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	sendBlockList()
	-- blocking someone during the session (Roblox's own menu) applies at once
	pcall(function()
		local blockedEvent = StarterGui:GetCore("PlayerBlockedEvent")
		blockedEvent.Event:Connect(function(player: Player)
			Net.get("RequestCommsSettings"):FireServer({ mute = player.UserId })
		end)
	end)
end

return CommsController
