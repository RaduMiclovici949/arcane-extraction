--!strict
-- 0.48 WP10 no-chat squad cues (Social048; docs/audits/0.48/SOCIAL.md).
-- Display + intent only:
--   * P opens a quick row of preset cues (RequestSquadCue); touch players use
--     the Social window's Cues tab (one touch button for the whole feature);
--   * ally markers over squad mates: name plus a status word (Downed,
--     Extracting) from their public attributes, so the state never depends on
--     colour or on chat (PX07-06 / 07);
--   * incoming SquadCue facts: a cue over the sender, the run-end / disconnect
--     status of a mate, a short celebration, a mate's fixture use;
--   * PX07-17 roles: near a marked fixture, "You can: <spell>" when your
--     loadout works it, and which squad mates' loadouts do (public Loadout
--     attributes); every fixture stays solvable alone.
-- Muted players (Util/SocialMute) are not shown. Reduced effects follow
-- FeedbackFx (intensity / reduced motion).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContextActionService = game:GetService("ContextActionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local Loadout = require(Shared.Util.Loadout)
local Spells = require(Shared.Config.Spells)
local Fixtures = require(Shared.Config.Fixtures)
local Config = require(Shared.Config.Social048)
local SocialRules = require(Shared.Util.SocialRules048)
local ClientUtil = script.Parent.Parent.Parent.Util
local Ui = require(ClientUtil.Ui)
local FeedbackFx = require(ClientUtil.FeedbackFx)
local SocialMute = require(ClientUtil.SocialMute)

local LocalPlayer = Players.LocalPlayer

local SquadCueController = {}

local CUE_SECONDS = 6 -- [DEFAULT] (0.48 autonomous design)
local ROLE_RANGE = 40 -- studs: fixtures this close show their role cue

local roster: { number } = {} -- map: squad mates from the server
local markers: { [number]: BillboardGui } = {}
local roleBoards: { [BasePart]: BillboardGui } = {}
local row: Frame? = nil

local function mates(): { Player }
	local out: { Player } = {}
	local ids: { number } = {}
	local raw = LocalPlayer:GetAttribute("SquadMembers")
	if typeof(raw) == "string" then
		for entry in string.gmatch(raw, "[^,]+") do
			local id = tonumber(string.match(entry, "^(%d+):"))
			if id then
				table.insert(ids, id)
			end
		end
	else
		ids = roster
	end
	for _, id in ids do
		local player = Players:GetPlayerByUserId(id)
		if player and player ~= LocalPlayer then
			table.insert(out, player)
		end
	end
	return out
end

local function headOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("Head") :: BasePart?
end

local function board(name: string, adornee: Instance, offset: Vector3, width: number): (BillboardGui, TextLabel)
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Size = UDim2.fromOffset(width, 30)
	gui.StudsOffsetWorldSpace = offset
	gui.AlwaysOnTop = true
	gui.MaxDistance = 250
	gui.Adornee = adornee
	local label = Instance.new("TextLabel")
	label.BackgroundColor3 = Color3.fromRGB(20, 16, 36)
	label.BackgroundTransparency = 0.35
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = gui
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	return gui, label
end

local function say(player: Player, text: string)
	local head = headOf(player)
	if not head or SocialMute.is(player.UserId) then
		return
	end
	local gui = board("SquadCueBubble", head, Vector3.new(0, 4.5, 0), 220)
	local label = gui:FindFirstChildOfClass("TextLabel") :: TextLabel
	label.Text = text
	task.delay(CUE_SECONDS, function()
		gui:Destroy()
	end)
end

-- Ally markers: a name and a status word over every squad mate.
local function refreshMarkers()
	local seen: { [number]: boolean } = {}
	for _, mate in mates() do
		seen[mate.UserId] = true
		local head = headOf(mate)
		local marker = markers[mate.UserId]
		if head and (not marker or marker.Adornee ~= head) then
			if marker then
				marker:Destroy()
			end
			local created = board("SquadAlly", head, Vector3.new(0, 3, 0), 170)
			markers[mate.UserId] = created
			marker = created
		end
		if marker then
			local status = if mate:GetAttribute("Downed")
				then Text.get("Ui.SquadCue.Downed")
				elseif mate:GetAttribute("ExtractEndsAt") then Text.get("Ui.SquadCue.Extracting")
				else Text.get("Ui.SquadCue.Ally")
			local label = marker:FindFirstChildOfClass("TextLabel") :: TextLabel
			label.Text = Text.format("Ui.SquadCue.Marker", { name = mate.DisplayName, status = status })
			label.TextColor3 = if mate:GetAttribute("Downed")
				then Color3.fromRGB(255, 170, 120)
				else Color3.new(1, 1, 1)
		end
	end
	for id, marker in markers do
		if not seen[id] then
			marker:Destroy()
			markers[id] = nil
		end
	end
end

-- PX07-17: role cues on nearby marked fixtures.
local function refreshRoles()
	local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local loadouts: { [number]: { string } } = {
		[LocalPlayer.UserId] = Loadout.decode(LocalPlayer:GetAttribute("Loadout") :: string?),
	}
	for _, mate in mates() do
		loadouts[mate.UserId] = Loadout.decode(mate:GetAttribute("Loadout") :: string?)
	end
	local live: { [BasePart]: boolean } = {}
	for _, part in CollectionService:GetTagged(MapTags.MagicFixture) do
		if part:IsA("BasePart") and root and (part.Position - root.Position).Magnitude <= ROLE_RANGE then
			local kind = part:GetAttribute("Fixture")
			local def = typeof(kind) == "string" and Fixtures.Kinds[kind] or nil
			if def then
				live[part] = true
				local spell = (Spells :: any)[def.spell]
				local names = {}
				for _, id in SocialRules.fixtureRoles(kind :: string, loadouts) do
					local who = Players:GetPlayerByUserId(id)
					table.insert(
						names,
						if id == LocalPlayer.UserId
							then Text.get("Ui.SquadCue.You")
							else (who and who.DisplayName or "")
					)
				end
				local text = if #names > 0
					then Text.format(
						"Ui.SquadCue.CanWork",
						{ names = table.concat(names, ", "), spell = spell and spell.displayName or def.spell }
					)
					else Text.format("Ui.SquadCue.Needs", { spell = spell and spell.displayName or def.spell })
				local existing = roleBoards[part]
				if not existing then
					existing = board("SquadRole", part, Vector3.new(0, 5, 0), 240)
					roleBoards[part] = existing
				end
				local label = existing:FindFirstChildOfClass("TextLabel") :: TextLabel
				label.Text = text
			end
		end
	end
	for part, gui in roleBoards do
		if not live[part] then
			gui:Destroy()
			roleBoards[part] = nil
		end
	end
end

local function toggleRow()
	if row then
		row.Visible = not row.Visible
		return
	end
	local gui = Ui.screen("SquadCues", 7)
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.new(0.5, 0, 1, -130)
	frame.Size = UDim2.fromOffset(#Config.Cues * 104, 32)
	frame.Parent = gui
	for index, cue in Config.Cues do
		local caption = string.format("%s %s", cue.icon, Text.get(`Social.Cue.{cue.key}`))
		local b = Ui.button(frame, caption, UDim2.fromOffset(100, 30), function()
			Net.get("RequestSquadCue"):FireServer(cue.key)
			frame.Visible = false
		end)
		b.Position = UDim2.fromOffset((index - 1) * 104, 0)
	end
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	row = frame
end

local function onCue(fact: any)
	if type(fact) ~= "table" then
		return
	end
	local from = if typeof(fact.from) == "number" then Players:GetPlayerByUserId(fact.from) else nil
	if fact.kind == "Roster" and type(fact.mates) == "table" then
		roster = fact.mates
	elseif fact.kind == "Cue" and from and Config.CueByKey[fact.key] then
		local cue = Config.CueByKey[fact.key]
		say(from, `{cue.icon} {Text.get(`Social.Cue.{cue.key}`)}`)
		FeedbackFx.cue(
			"Social.Cue",
			Text.format("Ui.SquadCue.Caption", { name = fact.name, cue = Text.get(`Social.Cue.{cue.key}`) })
		)
	elseif fact.kind == "Celebrate" then
		local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			FeedbackFx.motif("Stars", root.Position + Vector3.new(0, 3, 0), Color3.fromRGB(255, 220, 120), 1, 5, 1.2)
		end
	elseif fact.kind == "Fixture" and typeof(fact.at) == "Vector3" and not (from and SocialMute.is(from.UserId)) then
		local def = Fixtures.Kinds[fact.fixture]
		local spell = def and (Spells :: any)[def.spell]
		FeedbackFx.text(
			fact.at,
			Text.format("Ui.SquadCue.UsedFixture", { name = fact.name, spell = spell and spell.displayName or "" }),
			Color3.fromRGB(170, 210, 255),
			CUE_SECONDS,
			16
		)
	end
end

function SquadCueController:Init(_registry) end

function SquadCueController:Start()
	if not FeatureFlags.isEnabled("Social048") then
		return
	end
	Net.get("SquadCue").OnClientEvent:Connect(onCue)
	ContextActionService:BindAction("SquadCueRow", function(_, state)
		if state == Enum.UserInputState.Begin then
			toggleRow()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.P)
	task.spawn(function()
		while true do
			refreshMarkers()
			refreshRoles()
			task.wait(0.5)
		end
	end)
end

return SquadCueController
