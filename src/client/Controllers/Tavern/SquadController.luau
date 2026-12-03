--!strict
-- Squad UI in the Tavern (display + intent only):
--   * "Squad" button: your squad, Leave, and everyone else here with Invite
--   * invite popup with Accept / Decline when someone invites you
-- Squad state comes from the server's "SquadLeader"/"SquadMembers" attributes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Squads = require(Shared.Config.Squads)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local ItemUi = require(Util.ItemUi)

local LocalPlayer = Players.LocalPlayer

local SquadController = {}

local function parseMembers(): { { userId: number, name: string } }
	local result = {}
	local raw = LocalPlayer:GetAttribute("SquadMembers")
	if typeof(raw) ~= "string" then
		return result
	end
	for _, entry in string.split(raw, ",") do
		local id, name = string.match(entry, "^(%d+):(.*)$")
		if id then
			table.insert(result, { userId = tonumber(id) :: number, name = name :: string })
		end
	end
	return result
end

function SquadController:Start()
	local gui = Ui.screen("Squad", 7)

	local window = Ui.panel(gui, UDim2.fromOffset(380, 360), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	window.Visible = false
	local title = Ui.label(window, Text.get("Ui.Squad.Squad"), UDim2.new(1, -60, 0, 30), UDim2.fromOffset(12, 8), 22)
	title.Font = Enum.Font.GothamBlack
	local close = Ui.button(window, "X", UDim2.fromOffset(32, 32), function()
		window.Visible = false
	end)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -8, 0, 8)
	local membersHeader = ItemUi.header(window, "", 12, 44, 260)
	local leave = Ui.button(window, Text.get("Ui.Squad.Leave"), UDim2.fromOffset(80, 26), function()
		Net.get("RequestSquadLeave"):FireServer()
	end)
	leave.Position = UDim2.new(1, -92, 0, 42)
	local membersList = Ui.list(window, UDim2.new(1, -24, 0, 120), UDim2.fromOffset(12, 72))
	ItemUi.header(window, "Players here", 12, 200, 260)
	local playersList = Ui.list(window, UDim2.new(1, -24, 1, -240), UDim2.fromOffset(12, 228))

	local toggle = Ui.button(gui, Text.get("Ui.Squad.Squad"), UDim2.fromOffset(170, 32), function()
		window.Visible = not window.Visible
	end)
	toggle.Position = UDim2.fromOffset(12, 102)

	local function refresh()
		local members = parseMembers()
		local leaderId = LocalPlayer:GetAttribute("SquadLeader")
		local isLeader = #members == 0 or leaderId == LocalPlayer.UserId
		membersHeader.Text = if #members > 0
			then Text.format("Ui.Squad.YourSquad", { membersCount = #members, MaxSize = Squads.MaxSize })
			else Text.get("Ui.Squad.YoureSolo")
		leave.Visible = #members > 0
		toggle.Text = if #members > 0
			then Text.format("Ui.Squad.Squad2", { membersCount = #members })
			else Text.get("Ui.Squad.Squad")

		Ui.clearRows(membersList)
		for i, member in members do
			local tag = if member.userId == leaderId then "  (leader)" else ""
			ItemUi.row(membersList, i, member.name .. tag, 1, {})
		end
		if #members == 0 then
			Ui.label(
				membersList,
				Text.get("Ui.Squad.InvitePlayersBelowThe"),
				UDim2.new(1, -8, 0, 40),
				nil,
				12,
				Ui.Colors.Muted
			)
		end

		Ui.clearRows(playersList)
		local inSquad: { [number]: boolean } = {}
		for _, member in members do
			inSquad[member.userId] = true
		end
		local order = 0
		for _, other in Players:GetPlayers() do
			if other ~= LocalPlayer and not inSquad[other.UserId] then
				order += 1
				local actions: { ItemUi.Action } = {}
				if isLeader then
					table.insert(actions, {
						text = "Invite",
						onClick = function()
							Net.get("RequestSquadInvite"):FireServer(other.UserId)
						end,
					})
				end
				ItemUi.row(playersList, order, other.DisplayName, 1, actions)
			end
		end
		if order == 0 then
			Ui.label(
				playersList,
				Text.get("Ui.Squad.NobodyElseIsHere"),
				UDim2.new(1, -8, 0, 24),
				nil,
				12,
				Ui.Colors.Muted
			)
		end
	end

	-- Invite popup
	local popup = Ui.panel(gui, UDim2.fromOffset(320, 110), UDim2.new(0.5, 0, 0, 120), Vector2.new(0.5, 0))
	popup.Visible = false
	local popupText = Ui.label(popup, "", UDim2.new(1, -20, 0, 40), UDim2.fromOffset(10, 8), 15)
	local pendingFrom: number? = nil
	local function answer(accept: boolean)
		if pendingFrom then
			Net.get("RequestSquadRespond"):FireServer(pendingFrom, accept)
		end
		pendingFrom = nil
		popup.Visible = false
	end
	local accept = Ui.button(popup, Text.get("Ui.Squad.Accept"), UDim2.fromOffset(130, 36), function()
		answer(true)
	end, Color3.fromRGB(40, 120, 60))
	accept.Position = UDim2.fromOffset(20, 60)
	local decline = Ui.button(popup, Text.get("Ui.Squad.Decline"), UDim2.fromOffset(130, 36), function()
		answer(false)
	end)
	decline.Position = UDim2.fromOffset(170, 60)

	Net.get("SquadInvite").OnClientEvent:Connect(function(fromUserId: number, fromName: string)
		pendingFrom = fromUserId
		popupText.Text = Text.format("Ui.Squad.InvitedYouToTheir", { fromName = fromName })
		popup.Visible = true
		task.delay(Squads.InviteSeconds, function()
			if pendingFrom == fromUserId then
				pendingFrom = nil
				popup.Visible = false
			end
		end)
	end)

	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	LocalPlayer:GetAttributeChangedSignal("SquadMembers"):Connect(refresh)
	LocalPlayer:GetAttributeChangedSignal("SquadLeader"):Connect(refresh)
	Players.PlayerAdded:Connect(refresh)
	Players.PlayerRemoving:Connect(function()
		task.defer(refresh)
	end)
	refresh()
end

return SquadController
