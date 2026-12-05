--!strict
-- 0.46 WP16 law UI (intent + display only; the server decides):
--   H  surrender (Red): a visible 3 s channel ("SurrenderEndsAt") - GC.B.22
--   Y  offer the nearest on-duty officer a bribe (the server sets it) - A16
--      (officers get an Accept / Refuse card from BribeOffer)
--   J  read the posted bounty board (districts only) - GC.B.18
--   Hostile / restricted zones are outlined and signed before you cross
--   (GC.B.2). On duty, the Watch sees each fresh "last seen" spot (coarse,
--   fades with the evidence) - M4.6.

local TouchActions = require(script.Parent.Parent.Parent.Util.TouchActions)
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local MapTags = require(Shared.Util.MapTags)
local Text = require(Shared.Util.Text)
local DisplayNames = require(Shared.Util.DisplayNames)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local Handbook = require(script.Parent.Parent.Parent.Util.Handbook)
local FeatureFlags = require(Shared.Util.FeatureFlags)

local LocalPlayer = Players.LocalPlayer
local LawController = {}

local BRIBE_RANGE = 12

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function nearestOfficer(): Player?
	local mine = rootOf(LocalPlayer)
	if not mine then
		return nil
	end
	local best: Player? = nil
	local bestDistance = BRIBE_RANGE
	for _, other in Players:GetPlayers() do
		local root = if other ~= LocalPlayer and other:GetAttribute("RunState") == "Police" then rootOf(other) else nil
		if root and (root.Position - mine.Position).Magnitude <= bestDistance then
			best, bestDistance = other, (root.Position - mine.Position).Magnitude
		end
	end
	return best
end

-- 0.49 F15: a restricted zone's outline and sign show only near its edge
-- (a red wire cube seen across the map read as a dev marker); far away the
-- map and the entry warning still tell you
local ZONE_SHOW_DISTANCE = 45 -- [DEFAULT] (0.49 autonomous design): studs from the zone's box
local zoneMarks: { [BasePart]: { box: SelectionBox, sign: BillboardGui } } = {}

local function distanceToZone(part: BasePart, point: Vector3): number
	local localPoint = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	local outside = Vector3.new(
		math.max(math.abs(localPoint.X) - half.X, 0),
		math.max(math.abs(localPoint.Y) - half.Y, 0),
		math.max(math.abs(localPoint.Z) - half.Z, 0)
	)
	return outside.Magnitude
end

local function updateZoneMarks()
	local root = rootOf(LocalPlayer)
	for part, mark in zoneMarks do
		if not part.Parent then
			zoneMarks[part] = nil
			continue
		end
		local near = root ~= nil and distanceToZone(part, root.Position) <= ZONE_SHOW_DISTANCE
		mark.box.Visible = near
		mark.sign.Enabled = near
	end
end

local function markZone(part: Instance)
	if not part:IsA("BasePart") or part:FindFirstChild("ZoneOutline") then
		return
	end
	local box = Instance.new("SelectionBox")
	box.Name = "ZoneOutline"
	box.Adornee = part
	box.Color3 = Color3.fromRGB(230, 60, 60)
	box.SurfaceColor3 = Color3.fromRGB(230, 60, 60)
	box.SurfaceTransparency = 0.92
	box.LineThickness = 0.15
	box.Parent = part
	local sign = Instance.new("BillboardGui")
	sign.Name = "ZoneSign"
	sign.Size = UDim2.fromOffset(240, 40)
	sign.StudsOffset = Vector3.new(0, part.Size.Y / 2 + 3, 0)
	sign.MaxDistance = 120
	sign.Adornee = part
	local name = part:GetAttribute("ZoneName")
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 120, 120)
	label.TextStrokeTransparency = 0.3
	label.Font = Enum.Font.GothamBold
	label.Text =
		Text.format("Ui.Law.RESTRICTEDEnteringIsA", { value = if typeof(name) == "string" then ": " .. name else "" })
	label.Parent = sign
	sign.Parent = part
	zoneMarks[part] = { box = box, sign = sign }
	box.Visible = false
	sign.Enabled = false
end

function LawController:Start()
	local gui = Ui.screen("Law", 8)
	local surrenderBar = Ui.progressBar(
		gui,
		UDim2.fromOffset(240, 20),
		UDim2.new(0.5, 0, 1, -215),
		Vector2.new(0.5, 1),
		Color3.fromRGB(240, 240, 240),
		12
	)

	-- officer: bribe card
	local card = Ui.panel(gui, UDim2.fromOffset(280, 96), UDim2.new(0.5, 0, 0, 90), Vector2.new(0.5, 0))
	card.Visible = false
	local cardText = Ui.label(card, "", UDim2.new(1, -20, 0, 40), UDim2.fromOffset(10, 6), 13)
	local offerFrom: number? = nil
	local function answer(accept: boolean)
		if offerFrom then
			Net.get("RequestBribeRespond"):FireServer(offerFrom, accept)
		end
		offerFrom = nil
		card.Visible = false
	end
	local accept = Ui.button(card, Text.get("Ui.Law.TakeItCorrupt"), UDim2.fromOffset(124, 30), function()
		answer(true)
	end, Color3.fromRGB(150, 60, 60))
	accept.Position = UDim2.fromOffset(10, 56)
	local refuse = Ui.button(card, Text.get("Ui.Law.Refuse"), UDim2.fromOffset(124, 30), function()
		answer(false)
	end)
	refuse.Position = UDim2.fromOffset(146, 56)
	Net.get("BribeOffer").OnClientEvent
		:Connect(function(fromUserId: number, fromName: string, amount: number, seconds: number)
			if typeof(fromUserId) ~= "number" or typeof(amount) ~= "number" then
				return
			end
			offerFrom = fromUserId
			cardText.Text = Text.format("Ui.Law.OffersYouGoldTo", { fromName = fromName, amount = amount })
			card.Visible = true
			task.delay(if typeof(seconds) == "number" then seconds else 15, function()
				if offerFrom == fromUserId then
					offerFrom = nil
					card.Visible = false
				end
			end)
		end)

	-- bounty board
	local board = Ui.panel(gui, UDim2.fromOffset(260, 220), UDim2.new(1, -12, 0.5, 0), Vector2.new(1, 0.5))
	board.Visible = false
	Ui.label(board, Text.get("Ui.Law.BountyBoardByDistrict"), UDim2.new(1, -20, 0, 24), UDim2.fromOffset(10, 6), 14)
	if FeatureFlags.isEnabled("Ui048") then
		-- 0.48 Home lane: what wanted levels, witnesses and bounties mean
		Handbook.button(board, "Wanted").Position = UDim2.new(1, -32, 0, 6)
	end
	local rows = Ui.list(board, UDim2.new(1, -20, 1, -40), UDim2.fromOffset(10, 34))
	Net.get("BountyBoard").OnClientEvent:Connect(function(list: any)
		if type(list) ~= "table" then
			return
		end
		Ui.clearRows(rows)
		if #list == 0 then
			Ui.label(rows, Text.get("Ui.Law.NoFreshSightings"), UDim2.new(1, -8, 0, 20), nil, 12)
		end
		for index, row in list do
			local label = Ui.label(
				rows,
				Text.format(
					"Ui.Law.WantedLevel",
					{ district = DisplayNames.district(row.district), count = row.count, level = row.level }
				),
				UDim2.new(1, -8, 0, 20),
				nil,
				12
			)
			label.LayoutOrder = index
		end
		board.Visible = true
	end)

	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	TouchActions.bind("Surrender", "Surrender", 30, function(_, state)
		if state == Enum.UserInputState.Begin and LocalPlayer:GetAttribute("RunState") == "Red" then
			Net.get("RequestSurrender"):FireServer()
		end
		return Enum.ContextActionResult.Pass
	end, Enum.KeyCode.H)
	TouchActions.bind("Bribe", "Bribe", 31, function(_, state)
		if state == Enum.UserInputState.Begin and LocalPlayer:GetAttribute("RunState") == "Red" then
			local officer = nearestOfficer()
			if officer then
				Net.get("RequestBribeOffer"):FireServer(officer.UserId)
			end
		end
		return Enum.ContextActionResult.Pass
	end, Enum.KeyCode.Y)
	TouchActions.bind("BountyBoard", "Bounties", 32, function(_, state)
		if state == Enum.UserInputState.Begin then
			if board.Visible then
				board.Visible = false
			else
				Net.get("RequestBountyBoard"):FireServer()
			end
		end
		return Enum.ContextActionResult.Pass
	end, Enum.KeyCode.J)
	-- touch: Surrender / Bribe buttons only while Red
	local function lawButtons()
		local red = LocalPlayer:GetAttribute("RunState") == "Red"
		TouchActions.setVisible("Surrender", red)
		TouchActions.setVisible("Bribe", red)
	end
	LocalPlayer:GetAttributeChangedSignal("RunState"):Connect(lawButtons)
	lawButtons()

	for _, part in CollectionService:GetTagged(MapTags.HostileZone) do
		markZone(part)
	end
	CollectionService:GetInstanceAddedSignal(MapTags.HostileZone):Connect(markZone)

	-- last-seen markers for the on-duty Watch (client-only parts)
	local markers: { [Player]: Part } = {}
	local zoneCheck = 0
	RunService.Heartbeat:Connect(function(dt)
		zoneCheck += dt
		if zoneCheck >= 0.25 then
			zoneCheck = 0
			updateZoneMarks()
		end
		Ui.updateTimedBar(surrenderBar, LocalPlayer, "SurrenderEndsAt", "SurrenderDuration")
		if surrenderBar.frame.Visible then
			surrenderBar.text.Text = Text.get("Ui.Law.SurrenderingHandsUp")
		end
		local onDuty = LocalPlayer:GetAttribute("RunState") == "Police"
		for _, other in Players:GetPlayers() do
			local spot = other:GetAttribute("WantedLastKnown")
			local marker = markers[other]
			if onDuty and other ~= LocalPlayer and typeof(spot) == "Vector3" then
				if not marker then
					local made = Instance.new("Part")
					made.Name = "LastSeen"
					made.Anchored = true
					made.CanCollide = false
					made.CanQuery = false
					made.Transparency = 1
					made.Size = Vector3.new(1, 1, 1)
					local sign = Instance.new("BillboardGui")
					sign.Size = UDim2.fromOffset(160, 30)
					sign.AlwaysOnTop = true
					local label = Instance.new("TextLabel")
					label.Name = "Text"
					label.Size = UDim2.fromScale(1, 1)
					label.BackgroundTransparency = 1
					label.Font = Enum.Font.GothamBold
					label.TextScaled = true
					label.TextColor3 = Color3.fromRGB(255, 200, 90)
					label.Parent = sign
					sign.Parent = made
					made.Parent = workspace
					markers[other] = made
					marker = made
				end
				local m = marker :: Part
				m.Position = (spot :: Vector3) + Vector3.new(0, 8, 0)
				local district = other:GetAttribute("WantedDistrict")
				local label = (m:FindFirstChildOfClass("BillboardGui") :: BillboardGui):FindFirstChild(
						"Text"
					) :: TextLabel
				label.Text = Text.format(
					"Ui.Law.LastSeen",
					{ district = DisplayNames.district(if typeof(district) == "string" then district else nil) }
				)
			elseif marker then
				marker:Destroy()
				markers[other] = nil
			end
		end
		for player, marker in markers do
			if not player.Parent then
				marker:Destroy()
				markers[player] = nil
			end
		end
	end)
end

return LawController
