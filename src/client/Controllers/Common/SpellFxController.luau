--!strict
-- Placeholder visuals for every non-projectile spell effect (display only).
-- Colors and sizes come from Config/Spells (color / size), so a polish pass
-- can replace these with real effects without touching game logic.
--
--   SpellFx facts : Burst (ring/sphere), Marker (warning circle before a
--                   delayed hit), Chain (lightning between points), Dash /
--                   Teleport (trail), Reflect (flash), 0.47A Pattern (timed
--                   shaped strikes) and ZoneShape (rings/spokes/lanes), drawn
--                   by Util/ShapeFx from the server's own geometry
--   Beams         : any player with a "ChannelSpell" of kind Beam gets a beam
--                   from their character to their "ChannelAim"
--   Your channel  : a progress bar for timed channels (Recall, Bind, Knock)

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Spells = require(Shared.Config.Spells)
local Text = require(Shared.Util.Text)
local Projectile = require(Shared.Util.Projectile)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local ShapeFx = require(script.Parent.Parent.Parent.Util.ShapeFx)
local FeedbackFx = require(script.Parent.Parent.Parent.Util.FeedbackFx)

local LocalPlayer = Players.LocalPlayer

local SpellFxController = {}

local folder: Folder

local function fxPart(
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	transparency: number,
	life: number
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Transparency = transparency
	part.Parent = folder
	if life < math.huge then
		Debris:AddItem(part, life)
	end
	return part
end

local function fade(part: BasePart, life: number)
	task.spawn(function()
		local start = os.clock()
		local from = part.Transparency
		while part.Parent and os.clock() - start < life do
			part.Transparency = from + (1 - from) * ((os.clock() - start) / life)
			task.wait()
		end
	end)
end

local function line(a: Vector3, b: Vector3, width: number, color: Color3, life: number, transparency: number?)
	local length = (b - a).Magnitude
	if length < 0.05 then
		return
	end
	local part = fxPart(
		"Line",
		Vector3.new(width, width, length),
		CFrame.lookAt((a + b) / 2, b),
		color,
		transparency or 0.2,
		life
	)
	fade(part, life)
end

-- 0.48 WP04 photosensitivity audit (Feedback048 only): lightning chains and
-- the Mirror Shield flash go through the shared flash gate (at most 3 a
-- second, 1 and never white in safe mode); a refused flash stays visible as
-- a soft line / ball, so nothing about the spell is hidden. Flag off = 0.47.
local function flashLook(): { white: boolean, transparency: number }?
	if not FeedbackFx.enabled() then
		return nil
	end
	return FeedbackFx.flashStyle(os.clock())
end

local HANDLERS: { [string]: (Spells.SpellDef, { [string]: any }) -> () } = {
	Burst = function(spell, data)
		local radius = (data.radius or 4) :: number
		local position = data.position :: Vector3
		local ball = fxPart("Burst", Vector3.one * radius * 2, CFrame.new(position), spell.color, 0.5, 0.35)
		ball.Shape = Enum.PartType.Ball
		fade(ball, 0.35)
	end,
	Marker = function(spell, data)
		local radius = (data.radius or 4) :: number
		local position = data.position :: Vector3
		local duration = (data.duration or 1) :: number
		local disc = fxPart(
			"Marker",
			Vector3.new(0.3, radius * 2, radius * 2),
			CFrame.new(position + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			spell.color,
			0.6,
			duration
		)
		disc.Shape = Enum.PartType.Cylinder
	end,
	Chain = function(spell, data)
		local points = data.points :: { Vector3 }
		local look = flashLook()
		local transparency = if look then math.max(0.2, look.transparency) else nil
		for i = 1, #points - 1 do
			line(points[i], points[i + 1], 0.4 * (spell.size or 1), spell.color, 0.25, transparency)
		end
	end,
	Dash = function(spell, data)
		line(data.from :: Vector3, data.to :: Vector3, 1.2, spell.color, 0.4)
	end,
	Teleport = function(spell, data)
		for _, position in { data.from :: Vector3, data.to :: Vector3 } do
			local ball = fxPart("Teleport", Vector3.one * 5, CFrame.new(position), spell.color, 0.4, 0.4)
			ball.Shape = Enum.PartType.Ball
			fade(ball, 0.4)
		end
	end,
	Pattern = function(spell, data)
		if typeof(data.frame) == "CFrame" and type(data.strikes) == "table" then
			ShapeFx.pattern(folder, data.frame, data.strikes, spell.color)
		end
	end,
	ZoneShape = function(spell, data)
		if typeof(data.frame) == "CFrame" then
			ShapeFx.zone(folder, data, spell.color)
		end
	end,
	Reflect = function(spell, data)
		local look = flashLook()
		local color = if look and not look.white then spell.color else Color3.new(1, 1, 1)
		local transparency = if look then math.max(0.2, look.transparency) else 0.2
		local ball = fxPart("Reflect", Vector3.one * 4, CFrame.new(data.position :: Vector3), color, transparency, 0.25)
		ball.Shape = Enum.PartType.Ball
		fade(ball, 0.25)
	end,
}

-- Beams: one part per channeling player, updated every frame.
local beams: { [Player]: BasePart } = {}

local function updateBeams()
	for _, player in Players:GetPlayers() do
		local spellId = player:GetAttribute("ChannelSpell")
		local spell = if typeof(spellId) == "string" then Spells[spellId] else nil
		local aim = player:GetAttribute("ChannelAim")
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if spell and spell.kind == "Beam" and root then
			local origin = Projectile.castOrigin(root)
			local target = if typeof(aim) == "Vector3"
				then aim
				else origin + root.CFrame.LookVector * (spell.range or 10)
			local direction = target - origin
			local length = math.min(direction.Magnitude, spell.range or 10)
			if length > 0.1 then
				local width = if spell.coneAngle
					then math.tan(math.rad(spell.coneAngle / 2)) * length
					else (spell.width or 1)
				local beam = beams[player]
				if not beam then
					beam = fxPart("Beam", Vector3.one, CFrame.new(), spell.color, 0.45, math.huge)
					beams[player] = beam
				end
				local b = beam :: BasePart
				b.Color = spell.color
				b.Size = Vector3.new(width, math.max(0.6, width * 0.4), length)
				b.CFrame = CFrame.lookAt(origin, origin + direction.Unit) * CFrame.new(0, 0, -length / 2)
			end
		elseif beams[player] then
			beams[player]:Destroy()
			beams[player] = nil
		end
	end
	for player, beam in beams do
		if player.Parent ~= Players then
			beam:Destroy()
			beams[player] = nil
		end
	end
end

function SpellFxController:Start()
	folder = Instance.new("Folder")
	folder.Name = "SpellFx"
	folder.Parent = workspace

	Net.get("SpellFx").OnClientEvent:Connect(function(spellId: string, fx: string, data: { [string]: any })
		local spell = Spells[spellId]
		local handler = HANDLERS[fx]
		if spell and handler and typeof(data) == "table" then
			handler(spell, data)
		end
	end)

	local gui = Ui.screen("SpellChannel", 5)
	local bar = Ui.progressBar(
		gui,
		UDim2.fromOffset(260, 22),
		UDim2.new(0.5, 0, 1, -190),
		Vector2.new(0.5, 1),
		Color3.fromRGB(200, 160, 255),
		12
	)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	RunService.RenderStepped:Connect(function()
		updateBeams()
		if Ui.updateTimedBar(bar, LocalPlayer, "ChannelEndsAt", "ChannelDuration") then
			local spell = Spells[LocalPlayer:GetAttribute("ChannelSpell") :: string? or ""]
			bar.text.Text = if spell then `{spell.displayName}...` else Text.get("Ui.SpellFx.Channeling")
		end
	end)
end

return SpellFxController
