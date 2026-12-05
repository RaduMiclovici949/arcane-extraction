--!strict
-- 0.48 WP03 first-use hints (Bible §12, C-DISC; PX02-01..08, PX02-39..46).
-- Display + intent only. DiscoveryService owns the record and decides, from
-- real owner facts, when a feature was met; this controller shows the hint
-- the server asks for (DiscoverySnapshot.hint) and the hints of client-only
-- moments (opening a station, nearing a restricted area, a merchant sale or
-- a salvage quote), then reports what the player did:
--   * Brief mode / advanced topics: one quiet line through NotifyController
--     (NoticeRules "ambient", key "discovery:<id>": deduplicated, never a stack)
--   * Full mode / safety: a small card at the top centre with the short hint,
--     "More" (the advanced layer, PX02-03), "Got it" (Seen) and "Don't show
--     again" (Dismiss). Never modal: the game keeps running and nothing waits
--     on it (no gating, PX02-02). It closes on its own after CARD_SECONDS.
--   * a safety-critical first action always explains (PX02-42), whatever the
--     mode, until explained once; the crime warning and the Ascension preview
--     ARE that explanation, so opening them marks the topic read, no 2nd card.
-- Buttons are plain TextButtons (tap on touch, click on PC); no key binding,
-- so no TouchActions button is needed. Nothing shows with Discovery048 off
-- (no snapshot). Words: Config/Strings048/Discovery.
-- 0.48 WP08 (Ui048): the card is the "Hint" (or "Safety") foreground layer
-- (Util/Foreground): it waits while the tutorial panel or an open menu has
-- the floor and its read timer only runs while it is on screen.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Discovery = require(Shared.Config.Discovery)
local DiscoveryRules = require(Shared.Util.DiscoveryRules)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local TouchActions = require(script.Parent.Parent.Parent.Util.TouchActions)
local DiscoveryState = require(script.Parent.Parent.Parent.Util.DiscoveryState)
local Foreground = require(script.Parent.Parent.Parent.Util.Foreground)

local LocalPlayer = Players.LocalPlayer

local DiscoveryController = {}
DiscoveryController.OptionalDependencies = { "NotifyController" }

local CARD_SECONDS = 25 -- [DEFAULT] (0.48 autonomous design) a card never lingers
local RESTRICTED_STUDS = 14 -- [DEFAULT] (0.48 autonomous design) warn before the edge

local NotifyController: any = nil
local gui: ScreenGui? = nil
local card: Frame? = nil
local shownThisSession: { [string]: boolean } = {}
local cardToken = 0
local cardLayer: string? = nil

local function closeCard()
	cardToken += 1
	if card then
		card:Destroy()
		card = nil
	end
	if cardLayer then
		Foreground.want(cardLayer, false)
		cardLayer = nil
	end
end

local function showCard(id: string)
	closeCard()
	local token = cardToken
	local feature = Discovery.ById[id]
	local touch = TouchActions.enabled()
	local width = if touch then 320 else 380
	local expanded = false
	local frame =
		Ui.panel(gui :: ScreenGui, UDim2.fromOffset(width, 150), UDim2.new(0.5, 0, 0, 70), Vector2.new(0.5, 0))
	card = frame
	local layer = if feature and feature.safety then "Safety" else "Hint"
	cardLayer = layer
	Foreground.want(layer, true)
	frame.Visible = Foreground.allowed(layer)
	local heading = Text.get(`Discovery.Title.{id}`)
	if feature and feature.safety then
		heading = `{Text.get("Ui.Discovery.Safety")}: {heading}`
	end
	local title = Ui.label(frame, heading, UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 6), 15)
	title.TextColor3 = if feature and feature.safety then Ui.Colors.Gold else Ui.Colors.Text
	local body = Ui.label(frame, Text.get(`Discovery.Hint.{id}`), UDim2.new(1, -16, 0, 60), UDim2.fromOffset(8, 28), 13)
	body.TextYAlignment = Enum.TextYAlignment.Top
	local rowY = 150 - 36
	local buttonH = if touch then 32 else 26
	local function place(button: TextButton, x: number, w: number)
		button.Size = UDim2.fromOffset(w, buttonH)
		button.Position = UDim2.fromOffset(x, rowY)
	end
	local more: TextButton
	more = Ui.button(frame, Text.get("Ui.Discovery.More"), UDim2.fromOffset(70, buttonH), function()
		expanded = not expanded
		local height = if expanded then 230 else 150
		frame.Size = UDim2.fromOffset(width, height)
		body.Size = UDim2.new(1, -16, 0, height - 90)
		body.Text = if expanded
			then `{Text.get(`Discovery.Hint.{id}`)}\n\n{Text.get(`Discovery.More.{id}`)}`
			else Text.get(`Discovery.Hint.{id}`)
		more.Text = Text.get(if expanded then "Ui.Discovery.Less" else "Ui.Discovery.More")
		rowY = height - 36
		for _, child in frame:GetChildren() do
			if child:IsA("TextButton") then
				child.Position = UDim2.fromOffset(child.Position.X.Offset, rowY)
			end
		end
	end)
	place(more, 8, 70)
	local got = Ui.button(frame, Text.get("Ui.Discovery.Got"), UDim2.fromOffset(80, buttonH), function()
		DiscoveryState.request("Seen", id)
		closeCard()
	end)
	place(got, 84, 80)
	local never = Ui.button(frame, Text.get("Ui.Discovery.Never"), UDim2.fromOffset(width - 180, buttonH), function()
		DiscoveryState.request("Dismiss", id)
		closeCard()
	end)
	place(never, 170, width - 180)
	task.spawn(function()
		local shown = 0
		while cardToken == token and shown < CARD_SECONDS do
			local dt = task.wait(0.5)
			if card and card.Visible then
				shown += dt -- only time on screen counts (Ui048 may hold it)
			end
		end
		if cardToken == token then
			-- shown long enough to be read: counts as explained (PX02-04)
			DiscoveryState.request("Seen", id)
			closeCard()
		end
	end)
end

local function showToast(id: string)
	local text = `{Text.get(`Discovery.Title.{id}`)}: {Text.get(`Discovery.Hint.{id}`)}`
	if NotifyController then
		NotifyController:Show(text, "info", { priority = "ambient", key = `discovery:{id}`, ttl = 8 })
	end
	DiscoveryState.request("Seen", id)
end

-- Present one feature's hint if its state, the mode and safety allow it.
function DiscoveryController:Offer(id: string)
	local snapshot = DiscoveryState.get()
	if not snapshot or not snapshot.live[id] or shownThisSession[id] then
		return
	end
	local how = DiscoveryRules.presentation(id, DiscoveryRules.state(snapshot.states, id), snapshot.mode)
	if not how then
		return
	end
	shownThisSession[id] = true
	if how == "card" then
		showCard(id)
	else
		showToast(id)
	end
end

-- A client moment whose own window already explains the topic: mark it read.
local function explainedBy(id: string)
	local snapshot = DiscoveryState.get()
	if snapshot and snapshot.live[id] and DiscoveryRules.state(snapshot.states, id) < 2 then
		DiscoveryState.request("Seen", id)
	end
end

-- Client trigger by Config/Discovery `client` id (MapController calls "MapOpen").
function DiscoveryController:Trigger(clientId: string)
	local featureId = Discovery.ByClient[clientId]
	if featureId then
		self:Offer(featureId)
	end
end

local function watchRestricted()
	-- PX02-63: a first warning before walking into a restricted area
	task.spawn(function()
		while task.wait(1) do
			local snapshot = DiscoveryState.get()
			local featureId = Discovery.ByClient.Restricted
			if snapshot and featureId and not shownThisSession[featureId] then
				local character = LocalPlayer.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root then
					for _, zone in CollectionService:GetTagged(MapTags.HostileZone) do
						if zone:IsA("BasePart") then
							local p = zone.CFrame:PointToObjectSpace(root.Position)
							local half = zone.Size / 2 + Vector3.new(RESTRICTED_STUDS, 40, RESTRICTED_STUDS)
							if math.abs(p.X) <= half.X and math.abs(p.Y) <= half.Y and math.abs(p.Z) <= half.Z then
								DiscoveryController:Offer(featureId)
								break
							end
						end
					end
				end
			end
		end
	end)
end

function DiscoveryController:Init(registry: any)
	NotifyController = registry.NotifyController
end

function DiscoveryController:Start()
	gui = Ui.screen("DiscoveryHints", 6)
	Foreground.onChanged(function()
		if card and cardLayer then
			card.Visible = Foreground.allowed(cardLayer)
		end
	end)
	DiscoveryState.listen(function(snapshot)
		if snapshot.hint then
			DiscoveryController:Offer(snapshot.hint)
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		local part = prompt.Parent
		local station = part and part:GetAttribute("Station")
		local featureId = if type(station) == "string" then Discovery.ByStation[station] else nil
		if featureId then
			DiscoveryController:Offer(featureId)
		end
	end)
	Net.get("CrimeWarning").OnClientEvent:Connect(function()
		local featureId = Discovery.ByClient.CrimeWarning
		if featureId then
			explainedBy(featureId)
		end
	end)
	Net.get("AscensionPreview").OnClientEvent:Connect(function()
		local featureId = Discovery.ByClient.AscensionPreview
		if featureId then
			explainedBy(featureId)
		end
	end)
	Net.get("BulkOpen").OnClientEvent:Connect(function(action: any)
		if action == "Sell" then
			DiscoveryController:Trigger("SellWindow")
		end
	end)
	Net.get("BulkQuote").OnClientEvent:Connect(function(quote: any)
		if type(quote) == "table" and quote.action == "Salvage" then
			DiscoveryController:Trigger("BulkSalvage")
		end
	end)
	if PlaceInfo.kind() == "Map" then
		watchRestricted()
	end
	-- the snapshot may have been sent before this controller started
	Net.get("RequestDiscovery"):FireServer("View")
end

return DiscoveryController
