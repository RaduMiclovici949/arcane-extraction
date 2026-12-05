--!strict
-- 0.46 WP16 WS.53 / WS.56: what enemies are about to do, readable at a
-- glance (display only; AIService decides everything).
--   * over every enemy: its state from the replicated "AIState" attribute
--     ("?" searching, "!" hunting, "!!" attack coming, ...) with its rank.
--     Each state has its own glyph, badge shape and word, so it never relies
--     on colour (Config/EnemyBehavior.States, colour-blind-safe palette).
--   * EnemyTelegraph facts: a ground marker whose inner disc fills up until
--     the hit lands (step out of it to dodge), hazard zones for their
--     lifetime, and the name of a hazard combo where it happened.
--   * 0.47 E01 "Pattern" facts (Config/Enemies047 families): the shaped
--     strikes drawn with Util/ShapeFx from the same SpellPatterns geometry
--     the server hits with, safe areas in green, decoy silhouettes faint.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local MapTags = require(Shared.Util.MapTags)
local Behavior = require(Shared.Config.EnemyBehavior)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local ShapeFx = require(script.Parent.Parent.Parent.Util.ShapeFx)
local Text = require(Shared.Util.Text)
local FeedbackRules = require(Shared.Util.FeedbackRules)
local FeedbackFx = require(script.Parent.Parent.Parent.Util.FeedbackFx)

local SAFE = Color3.fromRGB(0, 158, 115) -- Okabe-Ito green: step here
local DECOY = Color3.fromRGB(190, 190, 190)
local RESTING_PLATE_DISTANCE = 40 -- [DEFAULT] (0.49 autonomous design): studs at which a resting enemy shows its name

local LocalPlayer = Players.LocalPlayer
local EnemyIntentController = {}

local folder: Folder
local guiFolder: ScreenGui
local feedbackOn = false -- 0.48 WP04 (Feedback048): hierarchy + personality; off = 0.47 unchanged

-- 0.48 WP04 PX03-017: the telegraph level of an attack (rank, elite, boss)
-- and its look; critical, so Effect intensity never reduces it.
local function tellCue(kind: string, model: Instance?, hazard: string?): FeedbackRules.Cue
	local info = {
		rank = if model then model:GetAttribute("EnemyRank") :: number? else nil,
		elite = model ~= nil and model:GetAttribute("EliteProfile") ~= nil,
		boss = model ~= nil and model:GetAttribute("EncounterId") ~= nil,
		hazard = hazard,
	}
	return FeedbackRules.cue(FeedbackRules.tellLevel(kind, info), FeedbackFx.fx())
end

-- 0.48 WP04 PX03-011: the family's own preparation motif on the attacker.
local function familyTell(model: Instance?)
	if not model or not model:IsA("Model") then
		return
	end
	local info = FeedbackRules.encounter({
		EnemyType = model:GetAttribute("EnemyType"),
		AuthoredEnemyId = model:GetAttribute("AuthoredEnemyId"),
		EncounterId = model:GetAttribute("EncounterId"),
	})
	if info then
		FeedbackFx.motif(info.tell, model:GetPivot().Position, Color3.fromRGB(255, 255, 255), 1, 3, 0.5, true)
	end
end

local function tellCaption(level: FeedbackRules.Cue)
	if level.caption then
		FeedbackFx.cue(if level.level >= 4 then "Tell.Deadly" else "Tell.Heavy", Text.get(level.caption))
	end
end

local function badge(parent: Instance, look: Behavior.StateLook): Frame
	local holder = Instance.new("Frame")
	holder.Name = "Badge"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.new(1, 0, 0, 36)
	holder.Parent = parent
	local shape = look.shape or "Circle"
	local back = Instance.new("Frame")
	back.Name = "Shape"
	back.AnchorPoint = Vector2.new(0.5, 0.5)
	back.Position = UDim2.fromScale(0.5, 0.5)
	back.Size = if shape == "Pill" then UDim2.fromOffset(52, 28) else UDim2.fromOffset(30, 30)
	back.BackgroundColor3 = look.color
	back.Rotation = if shape == "Diamond" then 45 else 0
	back.Parent = holder
	if shape == "Circle" or shape == "Pill" then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = back
	end
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Thickness = 2
	stroke.Parent = back
	local glyph = Instance.new("TextLabel")
	glyph.Name = "Glyph"
	glyph.BackgroundTransparency = 1
	glyph.AnchorPoint = Vector2.new(0.5, 0.5)
	glyph.Position = UDim2.fromScale(0.5, 0.5)
	glyph.Size = UDim2.fromOffset(52, 30)
	glyph.Font = Enum.Font.GothamBlack
	glyph.TextSize = 22
	glyph.TextColor3 = Color3.new(0, 0, 0)
	glyph.Text = look.icon
	glyph.Parent = holder
	return holder
end

local function caption(parent: Instance, text: string, y: number, size: number): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(0, y)
	label.Size = UDim2.new(1, 0, 0, size + 4)
	label.Font = Enum.Font.GothamBold
	label.TextSize = size
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.2
	label.Text = text
	label.Parent = parent
	return label
end

-- The state board over one enemy, rebuilt on every state change.
local function watch(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local head = model:WaitForChild("Head", 5) or model.PrimaryPart
	if not head or not head:IsA("BasePart") then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Name = "Intent"
	board.Adornee = head
	board.Size = UDim2.fromOffset(120, 72)
	board.StudsOffset = Vector3.new(0, 5.5, 0)
	board.AlwaysOnTop = true
	board.MaxDistance = 90
	board.Parent = guiFolder
	local function refresh()
		for _, child in board:GetChildren() do
			child:Destroy()
		end
		local state = model:GetAttribute("AIState")
		local look = if typeof(state) == "string" then (Behavior.States :: any)[state] else nil
		if not look or look.icon == "" then
			-- 0.49 CH01 D49-14: a resting enemy still shows who it is up
			-- close (name + rank), so a guard in the grass or behind a door
			-- reads as a threat before the player commits
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			local name = if humanoid and humanoid.DisplayName ~= "" then humanoid.DisplayName else model.Name
			if look and name ~= "" then
				board.Enabled = true
				board.MaxDistance = RESTING_PLATE_DISTANCE
				caption(board, name, 36, 13)
				local restingRankName = model:GetAttribute("EnemyRankName")
				local restingRank = model:GetAttribute("EnemyRank")
				if typeof(restingRankName) == "string" and typeof(restingRank) == "number" and restingRank > 1 then
					caption(board, `{restingRankName} {string.rep("^", restingRank - 1)}`, 54, 11)
				end
			else
				board.Enabled = false
			end
			return
		end
		board.Enabled = true
		board.MaxDistance = 90
		badge(board, look)
		caption(board, look.label, 36, 14)
		local rankName = model:GetAttribute("EnemyRankName")
		local rank = model:GetAttribute("EnemyRank")
		if typeof(rankName) == "string" and typeof(rank) == "number" and rank > 1 then
			caption(board, `{rankName} {string.rep("^", rank - 1)}`, 54, 11)
		end
		if feedbackOn then
			-- 0.48 WP04 PX03-013: the personality the canon gives it
			local info = FeedbackRules.encounter({
				EnemyType = model:GetAttribute("EnemyType"),
				AuthoredEnemyId = model:GetAttribute("AuthoredEnemyId"),
				EncounterId = model:GetAttribute("EncounterId"),
			})
			if info then
				board.Size = UDim2.fromOffset(140, 84)
				caption(board, Text.get(`Ui.Feedback.Personality.{info.personality}`), 68, 11)
			end
		end
	end
	model:GetAttributeChangedSignal("AIState"):Connect(refresh)
	model.Destroying:Connect(function()
		board:Destroy()
	end)
	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) then
			board:Destroy()
		end
	end)
	refresh()
end

-- Ground height under a point (markers lie flat on the floor).
local function ground(position: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { folder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	for _, model in CollectionService:GetTagged(MapTags.Guard) do
		table.insert(ignore, model)
	end
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(position + Vector3.new(0, 2, 0), Vector3.new(0, -14, 0), params)
	return if hit then hit.Position else position - Vector3.new(0, 3, 0)
end

local function disc(
	name: string,
	at: Vector3,
	radius: number,
	color: Color3,
	transparency: number,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Cylinder
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = material
	part.Color = color
	part.Transparency = transparency
	part.Size = Vector3.new(0.2, radius * 2, radius * 2)
	part.CFrame = CFrame.new(at + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90))
	part.Parent = folder
	return part
end

local function floatingText(at: Vector3, text: string, color: Color3, seconds: number)
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = at + Vector3.new(0, 3, 0)
	anchor.Parent = workspace.Terrain
	local board = Instance.new("BillboardGui")
	board.Adornee = anchor
	board.Size = UDim2.fromOffset(160, 34)
	board.AlwaysOnTop = true
	board.MaxDistance = 120
	board.Parent = guiFolder
	local label = caption(board, text, 0, 20)
	label.Size = UDim2.fromScale(1, 1)
	label.TextColor3 = color
	Debris:AddItem(board, seconds)
	Debris:AddItem(anchor, seconds)
end

local function onTelegraph(data: any)
	if type(data) ~= "table" or typeof(data.position) ~= "Vector3" then
		return
	end
	local radius = if type(data.radius) == "number" then math.clamp(data.radius, 1, 40) else 4
	local duration = if type(data.duration) == "number" then math.clamp(data.duration, 0.1, 15) else 1
	local kind = data.kind
	if kind == "Pattern" then
		if typeof(data.frame) ~= "CFrame" or type(data.strikes) ~= "table" then
			return
		end
		local color = Behavior.MarkerColors.Special
		local frame = CFrame.new(ground(data.frame.Position)) * data.frame.Rotation
		ShapeFx.pattern(folder, frame, data.strikes, color)
		for _, shape in (if type(data.safe) == "table" then data.safe else {}) :: { any } do
			ShapeFx.draw(folder, shape, frame, SAFE, 0.55, duration)
		end
		for _, shape in (if type(data.decoys) == "table" then data.decoys else {}) :: { any } do
			ShapeFx.draw(folder, shape, frame, DECOY, 0.8, duration)
		end
		if feedbackOn then
			local cue = tellCue("Pattern", data.model)
			local label = if type(data.label) == "string" then `{cue.glyph} {data.label}` else cue.glyph
			floatingText(frame.Position, label, color, duration)
			familyTell(data.model)
			tellCaption(cue)
		elseif type(data.label) == "string" then
			floatingText(frame.Position, data.label, color, duration)
		end
		return
	end
	local at = ground(data.position)
	if kind == "Hazard" then
		local def = if type(data.hazard) == "string" then Behavior.Hazards[data.hazard] else nil
		if not def then
			return
		end
		local zone = disc("Hazard", at, radius, def.color, 0.45, def.material)
		Debris:AddItem(zone, duration)
		floatingText(at, `{def.glyph} {def.displayName} {def.glyph}`, def.color, duration)
		return
	elseif kind == "Combo" then
		floatingText(
			at,
			if type(data.label) == "string" then data.label else "Combo!",
			Color3.fromRGB(255, 255, 255),
			duration
		)
		return
	end
	local color = Behavior.MarkerColors[kind] or Behavior.MarkerColors.Melee
	-- outer ring = where it will hit; the inner disc fills up until it lands
	local ring = disc("TellRing", at, radius, color, 0.55, Enum.Material.Neon)
	local fill = disc("TellFill", at, 0.2, color, 0.25, Enum.Material.Neon)
	TweenService:Create(fill, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
		Size = Vector3.new(0.22, radius * 2, radius * 2),
	}):Play()
	Debris:AddItem(ring, duration + 0.1)
	Debris:AddItem(fill, duration + 0.1)
	if feedbackOn then
		-- greater danger: more outlines, more marks, a (capped, motion-safe) pulse
		local cue = tellCue(kind, data.model)
		for i = 2, cue.outlines do
			local outline = FeedbackFx.ring(at, radius + (i - 1) * 0.5, color, duration, 0.5, cue.pulseHz)
			Debris:AddItem(outline, duration + 0.1)
		end
		floatingText(at, cue.glyph, color, duration)
		familyTell(data.model)
		tellCaption(cue)
	else
		floatingText(at, "!!", color, duration)
	end
end

function EnemyIntentController:Init(_registry) end

function EnemyIntentController:Start()
	feedbackOn = FeedbackFx.enabled()
	folder = Instance.new("Folder")
	folder.Name = "EnemyTells"
	folder.Parent = workspace
	guiFolder = Ui.screen("EnemyIntent", 2)
	guiFolder.Parent = LocalPlayer:WaitForChild("PlayerGui")
	CollectionService:GetInstanceAddedSignal(MapTags.Guard):Connect(function(model)
		task.spawn(watch, model)
	end)
	for _, model in CollectionService:GetTagged(MapTags.Guard) do
		task.spawn(watch, model)
	end
	Net.get("EnemyTelegraph").OnClientEvent:Connect(onTelegraph)
end

return EnemyIntentController
