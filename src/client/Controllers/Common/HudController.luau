--!strict
-- Minimal HUD: health bar + armor plates + shield, mana bar (+ free casts),
-- spell hotbar (2-4 slots, "SpellSlots" attribute). Display only, no game logic.
-- Mana comes from the server-owned "Mana" attribute; the selected slot
-- comes from InputController; cooldowns come from SpellController.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Spells = require(Shared.Config.Spells)
local Text = require(Shared.Util.Text)
local PlayerConfig = require(Shared.Config.Player)
local Loadout = require(Shared.Util.Loadout)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local CastState = require(Shared.Util.CastState)

local LocalPlayer = Players.LocalPlayer

local HudController = {}
local InputController
local SpellController

local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local SLOT_SIZE = Ui.Hotbar.slotSize
local SLOT_GAP = Ui.Hotbar.gap
local SELECTED_STROKE = Color3.fromRGB(255, 255, 255)
local IDLE_STROKE = Color3.fromRGB(60, 60, 80)

local SettingsController: any

function HudController:Init(registry)
	InputController = registry.InputController
	SpellController = registry.SpellController
	SettingsController = registry.SettingsController
end

-- Wizard level and XP to the next level (ProgressionService attributes)
local function makeLevel(parent: Instance)
	local label = Instance.new("TextLabel")
	label.Name = "Level"
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.new(0.5, 0, 1, -4)
	label.Size = UDim2.fromOffset(260, 16)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 12
	label.TextColor3 = Color3.fromRGB(255, 215, 120)
	label.TextStrokeTransparency = 0.5
	label.Parent = parent
	local function refresh()
		local level = LocalPlayer:GetAttribute("Level") or 1
		local xp = LocalPlayer:GetAttribute("XP") or 0
		local nextXp = LocalPlayer:GetAttribute("XPNext") or 0
		label.Text = if nextXp > 0
			then Text.format("Ui.Hud.LevelXP", { level = level, xp = xp, nextXp = nextXp })
			else Text.format("Ui.Hud.LevelMAX", { level = level })
	end
	for _, name in { "Level", "XP", "XPNext" } do
		LocalPlayer:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()
end

local function makeManaBar(parent: Instance)
	local back = Instance.new("Frame")
	back.Name = "ManaBar"
	back.AnchorPoint = Vector2.new(0.5, 1)
	back.Position = UDim2.new(0.5, 0, 1, -24)
	back.Size = UDim2.fromOffset(260, 14)
	back.BackgroundColor3 = Color3.fromRGB(20, 20, 35)
	back.BorderSizePixel = 0
	back.Parent = parent
	Instance.new("UICorner").Parent = back

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(90, 140, 255)
	fill.BorderSizePixel = 0
	fill.Parent = back
	Instance.new("UICorner").Parent = fill

	-- Overcharge: free casts left
	local freeLabel = Instance.new("TextLabel")
	freeLabel.BackgroundTransparency = 1
	freeLabel.Size = UDim2.fromScale(1, 1)
	freeLabel.Font = Enum.Font.GothamBold
	freeLabel.TextSize = 11
	freeLabel.TextColor3 = Color3.new(1, 1, 1)
	freeLabel.ZIndex = 2
	freeLabel.Parent = back

	local function refresh()
		local mana = (LocalPlayer:GetAttribute("Mana") :: number?) or 0
		local maxMana = (LocalPlayer:GetAttribute("MaxMana") :: number?) or 100
		fill.Size = UDim2.fromScale(math.clamp(mana / maxMana, 0, 1), 1)
		local free = (LocalPlayer:GetAttribute("FreeCasts") :: number?) or 0
		freeLabel.Text = if free > 0 then Text.format("Ui.Hud.OVERCHARGEDFree", { free = free }) else ""
	end
	LocalPlayer:GetAttributeChangedSignal("Mana"):Connect(refresh)
	LocalPlayer:GetAttributeChangedSignal("FreeCasts"):Connect(refresh)
	refresh()
end

-- Health bar with armor plate segments above it (server-owned "PlateHP" /
-- "MaxPlateHP" attributes; one segment per plate).
local function makeVitals(parent: Instance)
	local back = Instance.new("Frame")
	back.Name = "HealthBar"
	back.AnchorPoint = Vector2.new(0.5, 1)
	back.Position = UDim2.new(0.5, 0, 1, -44)
	back.Size = UDim2.fromOffset(260, 14)
	back.BackgroundColor3 = Color3.fromRGB(35, 15, 15)
	back.BorderSizePixel = 0
	back.Parent = parent
	Instance.new("UICorner").Parent = back
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(220, 60, 60)
	fill.BorderSizePixel = 0
	fill.Parent = back
	Instance.new("UICorner").Parent = fill
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Font = Enum.Font.GothamBold
	text.TextSize = 11
	text.TextColor3 = Color3.new(1, 1, 1)
	text.ZIndex = 2
	text.Parent = back

	local plateRow = Instance.new("Frame")
	plateRow.Name = "Plates"
	plateRow.AnchorPoint = Vector2.new(0.5, 1)
	plateRow.Position = UDim2.new(0.5, 0, 1, -62)
	plateRow.Size = UDim2.fromOffset(260, 8)
	plateRow.BackgroundTransparency = 1
	plateRow.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 4)
	layout.Parent = plateRow

	local function refreshPlates()
		for _, child in plateRow:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local plateHealth = PlayerConfig.PlateHealth
		local hp = (LocalPlayer:GetAttribute("PlateHP") :: number?) or 0
		local max = (LocalPlayer:GetAttribute("MaxPlateHP") :: number?) or 0
		local count = math.floor(max / plateHealth + 0.5)
		for i = 1, count do
			local segment = Instance.new("Frame")
			segment.Size = UDim2.new(1 / math.max(count, 1), -4, 1, 0)
			segment.BackgroundColor3 = Color3.fromRGB(40, 45, 60)
			segment.BorderSizePixel = 0
			segment.Parent = plateRow
			Instance.new("UICorner").Parent = segment
			local amount = math.clamp((hp - (i - 1) * plateHealth) / plateHealth, 0, 1)
			local plateFill = Instance.new("Frame")
			plateFill.Size = UDim2.fromScale(amount, 1)
			plateFill.BackgroundColor3 = Color3.fromRGB(170, 200, 255)
			plateFill.BorderSizePixel = 0
			plateFill.Parent = segment
			Instance.new("UICorner").Parent = plateFill
		end
	end
	LocalPlayer:GetAttributeChangedSignal("PlateHP"):Connect(refreshPlates)
	LocalPlayer:GetAttributeChangedSignal("MaxPlateHP"):Connect(refreshPlates)
	refreshPlates()

	RunService.Heartbeat:Connect(function()
		local character = LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			fill.Size = UDim2.fromScale(math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1), 1)
			local shield = LocalPlayer:GetAttribute("ShieldHP") :: number?
			text.Text = `{math.ceil(humanoid.Health)} / {humanoid.MaxHealth}`
				.. (if shield then `  (+{shield} shield)` else "")
		end
	end)
end

type SlotUi = { box: Frame, stroke: UIStroke, cooldown: TextLabel, swatch: Frame, name: TextLabel, spellId: string }

-- Builds empty slot boxes; refreshHotbar fills them from the "Loadout" attribute.
local function makeHotbar(parent: Instance): { SlotUi }
	local count = PlayerConfig.MaxSpellSlots
	local width = count * SLOT_SIZE + (count - 1) * SLOT_GAP

	local bar = Instance.new("Frame")
	bar.Name = "Hotbar"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -76)
	bar.Size = UDim2.fromOffset(width, SLOT_SIZE)
	bar.BackgroundTransparency = 1
	bar.Parent = parent

	local slots: { SlotUi } = {}
	for i = 1, count do
		local box = Instance.new("Frame")
		box.Position = UDim2.fromOffset((i - 1) * (SLOT_SIZE + SLOT_GAP), 0)
		box.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
		box.BackgroundColor3 = Color3.fromRGB(20, 20, 35)
		box.BorderSizePixel = 0
		box.Parent = bar
		Instance.new("UICorner").Parent = box

		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Color = IDLE_STROKE
		stroke.Parent = box

		local swatch = Instance.new("Frame")
		swatch.AnchorPoint = Vector2.new(0.5, 0.5)
		swatch.Position = UDim2.fromScale(0.5, 0.42)
		swatch.Size = UDim2.fromOffset(26, 26)
		swatch.BorderSizePixel = 0
		swatch.Parent = box
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = swatch

		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.Position = UDim2.new(0, 0, 1, -18)
		name.Size = UDim2.new(1, 0, 0, 16)
		name.Font = Enum.Font.GothamMedium
		name.TextSize = 11
		name.TextColor3 = Color3.new(1, 1, 1)
		name.Parent = box

		local key = Instance.new("TextLabel")
		key.BackgroundTransparency = 1
		key.Position = UDim2.fromOffset(4, 2)
		key.Size = UDim2.fromOffset(14, 14)
		key.Font = Enum.Font.GothamBold
		key.TextSize = 11
		key.TextColor3 = Color3.fromRGB(180, 180, 200)
		key.Text = tostring(i)
		key.Parent = box

		local cooldown = Instance.new("TextLabel")
		cooldown.Size = UDim2.fromScale(1, 1)
		cooldown.BackgroundColor3 = Color3.new(0, 0, 0)
		cooldown.BackgroundTransparency = 0.4
		cooldown.Font = Enum.Font.GothamBold
		cooldown.TextSize = 18
		cooldown.TextColor3 = Color3.new(1, 1, 1)
		cooldown.Visible = false
		cooldown.Parent = box
		Instance.new("UICorner").Parent = cooldown

		slots[i] = { box = box, stroke = stroke, cooldown = cooldown, swatch = swatch, name = name, spellId = "" }
	end
	return slots
end

local function refreshHotbar(slots: { SlotUi })
	local spellIds = Loadout.decode(LocalPlayer:GetAttribute("Loadout") :: string?)
	local unlocked = (LocalPlayer:GetAttribute("SpellSlots") :: number?) or PlayerConfig.BaseSpellSlots
	-- Only usable slots are shown, centered under the bars
	local offset = (#slots - unlocked) * (SLOT_SIZE + SLOT_GAP) / 2
	for i, slot in slots do
		slot.box.Visible = i <= unlocked
		slot.box.Position = UDim2.fromOffset(offset + (i - 1) * (SLOT_SIZE + SLOT_GAP), 0)
		local spellId = spellIds[i] or ""
		local spell = if spellId ~= "" then Spells[spellId] else nil
		slot.spellId = spellId
		slot.swatch.Visible = spell ~= nil
		if spell then
			slot.swatch.BackgroundColor3 = spell.color
		end
		slot.name.Text = if spell then spell.displayName else Text.get("Ui.Hud.Empty")
		slot.name.TextTransparency = if spell then 0 else 0.5
	end
end

function HudController:Start()
	local gui = Ui.screen("Hud", 0) -- 0.46: saved UI scale + safe insets

	makeManaBar(gui)
	makeLevel(gui)
	makeVitals(gui)
	local slots = makeHotbar(gui)
	refreshHotbar(slots)
	LocalPlayer:GetAttributeChangedSignal("Loadout"):Connect(function()
		refreshHotbar(slots)
	end)
	LocalPlayer:GetAttributeChangedSignal("SpellSlots"):Connect(function()
		refreshHotbar(slots)
	end)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	-- 0.46 WP16 (FD42.42.b): HUD element toggles from saved settings
	SettingsController:Watch(function(prefs)
		local hotbar = gui:FindFirstChild("Hotbar") :: GuiObject?
		if hotbar then
			hotbar.Visible = prefs.Hud_Hotbar ~= false
		end
		for _, name in { "HealthBar", "ManaBar" } do
			local bar = gui:FindFirstChild(name) :: GuiObject?
			if bar then
				bar.Visible = prefs.Hud_Vitals ~= false
			end
		end
		-- 0.48 WP08 (Ui048, PX02-67 / 75): the minimal default HUD is health,
		-- mana, the spell bar, navigation and one objective; the level / XP
		-- line is part of the opt-in detailed HUD (Settings HudDetail)
		local level = gui:FindFirstChild("Level") :: GuiObject?
		if level and FeatureFlags.isEnabled("Ui048") then
			level.Visible = prefs.HudDetail == "Detailed"
		end
	end)

	local function highlight(selected: number)
		for i, slot in slots do
			slot.stroke.Color = if i == selected then SELECTED_STROKE else IDLE_STROKE
			slot.stroke.Thickness = if i == selected then 3 else 2
		end
	end
	InputController:OnSlotChanged(highlight)
	highlight(InputController:GetSelectedSlot())

	-- 0.48 Targeting048 (PX06-05 / PX06-06): tap a slot to select it (never
	-- casts) and see why a spell can't go right now. Flag off: no change.
	local states: { TextLabel } = {}
	if FeatureFlags.isEnabled("Targeting048") then
		for i, slot in slots do
			local tap = Instance.new("TextButton")
			tap.Name = "Select"
			tap.Text = ""
			tap.BackgroundTransparency = 1
			tap.Size = UDim2.fromScale(1, 1)
			tap.ZIndex = 5
			tap.Parent = slot.box
			tap.Activated:Connect(function()
				InputController:SelectSlot(i)
			end)
			local label = Instance.new("TextLabel")
			label.Name = "CastState"
			label.BackgroundTransparency = 1
			label.Position = UDim2.fromOffset(0, 2)
			label.Size = UDim2.new(1, 0, 0, 14)
			label.Font = Enum.Font.GothamBold
			label.TextSize = 11
			label.TextColor3 = Color3.fromRGB(255, 220, 140)
			label.TextStrokeTransparency = 0.4
			label.ZIndex = 4
			label.Visible = false
			label.Parent = slot.box
			states[i] = label
		end
	end

	RunService.RenderStepped:Connect(function()
		for i, slot in slots do
			local remaining = if slot.spellId ~= "" then SpellController:GetCooldownRemaining(slot.spellId) else 0
			slot.cooldown.Visible = remaining > 0
			if remaining > 0 then
				slot.cooldown.Text = string.format("%.1f", remaining)
			end
			local label = states[i]
			if label then
				local state = CastState.of(SpellController:GetSlotFacts(i))
				local key = CastState.labelKey(state)
				label.Visible = key ~= nil
				if key then
					label.Text = Text.get(key)
				end
				slot.swatch.BackgroundTransparency = if state == "NoMana" or state == "Unavailable" then 0.6 else 0
			end
		end
	end)
end

return HudController
