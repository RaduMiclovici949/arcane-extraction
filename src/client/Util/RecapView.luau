--!strict
-- 0.48 WP07 expedition recap (RunResultController, Recovery048). Display +
-- intent only: the view is the server's read model (Shared/Util/
-- RecoveryRules.view of the saved settlement projection). It shows the
-- recorded outcome and reason, what was actually lost / given back / kept,
-- what is still yours, an optional detail report and the voluntary choices.
-- There is no rematch button and never a store, offer or purchase (PX05-10).
-- The kit claim shows pending -> done / not completed, and a missing answer
-- is "not confirmed yet", never a rejection (Shared/Util/TxAck).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Recovery048)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local TxAck = require(Shared.Util.TxAck)
local Ui = require(script.Parent.Ui)

local RecapView = {}

local RequestRecovery = Net.get("RequestRecovery")

local tx = TxAck.new()
local ackLabel: TextLabel? = nil

local function setAck(state: TxAck.State)
	local key = TxAck.textKey(state)
	if ackLabel and key then
		ackLabel.Text = Text.get(key)
		ackLabel.TextColor3 = if state == "Success"
			then Ui.Colors.Good
			elseif state == "Rejected" then Ui.Colors.Bad
			else Ui.Colors.Muted
	end
end

-- The server's answer to the kit claim (RecoveryState kind "Ack").
function RecapView.answer(seq: number, ok: boolean, key: string?)
	local state = TxAck.answer(tx, seq, ok, key)
	if state ~= "Stale" then
		setAck(state :: TxAck.State)
	end
end

local function rowText(row: any): string
	local args = { name = tostring(row.N), tier = tonumber(row.T) or 1 }
	return if row.F then Text.format("Recovery.RowFree", args) else Text.format("Recovery.Row", args)
end

local TITLE = {
	Extracted = "Ui.RunResult048.Title.Extracted",
	Died = "Ui.RunResult048.Title.Died",
	Arrested = "Ui.RunResult048.Title.Arrested",
	Returned = "Ui.RunResult048.Title.Returned",
}

-- Builds the recap panel in `gui` (replacing an older one). onClose runs when
-- the player closes it (the caller tells the server it was seen).
function RecapView.show(gui: ScreenGui, view: any, onClose: () -> ())
	local old = gui:FindFirstChild("Recap048")
	if old then
		old:Destroy()
	end
	local extracted = view.outcome == "Extracted"
	local loss = view.outcome == "Died" or view.outcome == "Arrested"
	local panel = Ui.panel(gui, UDim2.fromOffset(440, 470), UDim2.fromScale(0.5, 0.47), Vector2.new(0.5, 0.5))
	Ui.fit(panel, Vector2.new(440, 470)) -- 0.48 WP08: fits a phone's safe area (Ui048)
	panel.Name = "Recap048"
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = if extracted then Ui.Colors.Good elseif loss then Ui.Colors.Muted else Ui.Colors.Info
	stroke.Parent = panel
	local title = Ui.label(
		panel,
		Text.get(TITLE[view.outcome] or TITLE.Returned),
		UDim2.new(1, -20, 0, 34),
		UDim2.fromOffset(10, 8),
		26,
		stroke.Color
	)
	title.Font = Enum.Font.GothamBlack
	title.TextXAlignment = Enum.TextXAlignment.Center

	local list = Ui.list(panel, UDim2.new(1, -20, 1, -150), UDim2.fromOffset(10, 46))
	local order = 0
	local function line(text: string, color: Color3?, size: number?): TextLabel
		order += 1
		local label = Ui.label(list, text, UDim2.new(1, -8, 0, 0), nil, size or 13, color)
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.TextWrapped = true
		label.LayoutOrder = order
		return label
	end
	if view.technical then
		line(Text.get("Ui.RunResult048.Technical"), Ui.Colors.Info)
	end
	if view.police then
		line(Text.get("Recovery.Police"), Ui.Colors.Info)
	end
	line(Text.get(`Recovery.Why.{view.why}`), Ui.Colors.Text, 14)
	if typeof(view.cause) == "string" then
		line(Text.format("Recovery.Cause", { cause = view.cause }), Ui.Colors.Muted)
	end
	if view.goldKind then
		line(
			Text.format(`Recovery.Gold.{view.goldKind}`, { gold = tonumber(view.gold) or 0 }),
			if view.goldKind == "Banked" then Ui.Colors.Gold else Ui.Colors.Muted
		)
	end
	line(
		Text.get(if view.state == "Pending" then "Recovery.State.Pending" else "Recovery.State.Settled"),
		Ui.Colors.Muted,
		12
	)

	local function section(headingKey: string, rows: { any }, emptyKey: string?)
		if #rows == 0 and not emptyKey then
			return
		end
		line(Text.get(headingKey), Ui.Colors.Text, 14).Font = Enum.Font.GothamBold
		if #rows == 0 and emptyKey then
			line(Text.get(emptyKey), Ui.Colors.Muted)
		end
		for _, row in rows do
			line(`  {rowText(row)}`, Ui.TierColors[tonumber(row.T) or 1] or Ui.Colors.Text)
		end
	end
	if loss then
		section("Recovery.List.Lost", view.lost or {}, "Recovery.List.NoneLost")
		section("Recovery.List.Back", view.back or {}, nil)
		if view.outcome == "Arrested" then
			section("Recovery.List.Kept", view.kept or {}, nil)
		end
		if (tonumber(view.free) or 0) > 0 then
			line(Text.format("Recovery.List.Free", { count = view.free }), Ui.Colors.Muted)
		end
	else
		section("Recovery.List.Home", view.kept or {}, "Recovery.List.NoneHome")
	end
	if (tonumber(view.more) or 0) > 0 then
		line(Text.format("Recovery.List.More", { count = view.more }), Ui.Colors.Muted)
	end
	local retained = view.retained
	if typeof(retained) == "table" and retained.gold then
		line(
			Text.format(
				"Recovery.Retained",
				{ gold = retained.gold, stash = retained.stash or 0, level = retained.level or 1 }
			),
			Ui.Colors.Good
		)
		line(Text.get("Recovery.RetainedProgress"), Ui.Colors.Muted)
		if retained.house then
			line(Text.get("Recovery.RetainedHouse"), Ui.Colors.Muted)
		end
	end
	if typeof(view.suggestion) == "string" then
		line(Text.get(view.suggestion), Ui.Colors.Info)
	end
	if view.repeated then
		line(Text.get("Recovery.Repeated"), Ui.Colors.Info)
	end

	-- optional detail report (PX05-08), hidden until asked for
	local details: { TextLabel } = {}
	local function detail(text: string)
		local label = line(text, Ui.Colors.Muted, 12)
		label.Visible = false
		table.insert(details, label)
	end
	detail(Text.format("Recovery.Detail.Map", { map = view.map }))
	if typeof(view.duration) == "number" then
		detail(Text.format("Recovery.Detail.Duration", { time = Ui.formatDuration(view.duration) }))
	end
	detail(Text.format("Recovery.Detail.Items", {
		lost = #(view.lost or {}),
		back = #(view.back or {}),
		kept = #(view.kept or {}),
	}))
	local xp = view.xp
	if typeof(xp) == "table" then
		detail(Text.format("Recovery.Detail.Xp", {
			action = xp.action or 0,
			extraction = xp.extraction or 0,
			discoveries = xp.discoveries or 0,
			discoveryXp = xp.discoveryXp or 0,
		}))
	end

	-- choices (PX05-09): options only; nothing starts by itself
	local choiceNote = line("", Ui.Colors.Muted, 12)
	ackLabel = line("", Ui.Colors.Muted, 12)
	local bar = Instance.new("Frame")
	bar.BackgroundTransparency = 1
	bar.Size = UDim2.new(1, -20, 0, 36)
	bar.Position = UDim2.new(0, 10, 1, -96)
	bar.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.Parent = bar
	local close = function()
		panel:Destroy()
		ackLabel = nil
		onClose()
	end
	for _, choice in view.choices or {} do
		local button = Ui.button(bar, Text.get(choice.key), UDim2.fromOffset(100, 34), function()
			if typeof(choice.note) == "string" then
				choiceNote.Text = Text.get(choice.note)
			end
			if not choice.enabled then
				return
			end
			if choice.id == "Recover" and choice.key == "Recovery.Choice.Kit" then
				local seq = TxAck.send(tx, os.clock())
				setAck("Pending")
				RequestRecovery:FireServer("Claim", "StarterKit", seq)
				task.delay(Config.AckTimeoutSeconds, function()
					if tx.id == seq and TxAck.tick(tx, os.clock(), Config.AckTimeoutSeconds) == "Unknown" then
						setAck("Unknown")
					end
				end)
			elseif choice.id == "ChangeActivity" then
				if FeatureFlags.isEnabled("Guide048") then
					Net.get("RequestGuide"):FireServer("View")
				end
			elseif choice.id == "Leave" then
				close()
			end
		end, if choice.id == "Recover" then Color3.fromRGB(40, 120, 60) else nil)
		button.Name = choice.id
		button.TextWrapped = true
		button.TextSize = 12
	end
	local toggle = Ui.button(panel, Text.get("Ui.RunResult048.Details"), UDim2.fromOffset(120, 30), function() end)
	toggle.Name = "Details"
	toggle.Position = UDim2.new(0, 10, 1, -44)
	toggle.MouseButton1Click:Connect(function()
		local shown = not (details[1] and details[1].Visible)
		for _, label in details do
			label.Visible = shown
		end
		toggle.Text = Text.get(if shown then "Ui.RunResult048.HideDetails" else "Ui.RunResult048.Details")
	end)
	local closeButton = Ui.button(panel, Text.get("Ui.RunResult048.Close"), UDim2.fromOffset(120, 30), close)
	closeButton.Name = "Close"
	closeButton.AnchorPoint = Vector2.new(1, 0)
	closeButton.Position = UDim2.new(1, -10, 1, -44)
end

return RecapView
