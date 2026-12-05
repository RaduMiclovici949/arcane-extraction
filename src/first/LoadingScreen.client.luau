--!strict
-- Loading screen (0.3 RB.1 "Loading shows progress, tips and lore with
-- skip/continue; first-time and returning flows differ"; 0.46). Runs from
-- ReplicatedFirst before the game loads: replaces Roblox's default screen
-- with progress (assets still queued), a rotating tip and a lore line.
-- Skip closes it at once; Continue appears when the game has loaded. A
-- returning wizard (server "Level" attribute above 1) is welcomed back; a
-- new one gets the first-time line. Placeholder look (final art is 0.5).
-- Display only: it sends nothing to the server. Tips and lore lines are
-- Claude 0.46 text (inconsequential, no secrets). 0.48: closes by itself
-- once loaded during the protected opening (PX01-01). 0.48 founder
-- amendment (Entry048): when the main menu will take over (the client
-- attribute "EntryMenu", set by MainMenuController), it also closes by
-- itself once loaded, and the menu shows next.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")

local TIPS = {
	"Ghosts are protected. Breaking in, stealing or attacking a wizard turns you Red.",
	"Extraction takes 8 seconds at a Waygate. Stay out of sight while it channels.",
	"Death drops uninsured gear and loot. Arrest keeps your gear but takes the expedition loot.",
	"The free starter kit is always there in the Tavern. Losing it costs nothing.",
	"Forcing a door is loud. Lockpicks, keys and windows are quiet.",
	"Legal work pays too: couriers, gathering and hunting never turn you Red.",
}
local LORE = {
	"Magic comes at a price. Most wizards pay it in gold.",
	"The Arcane Watch keeps a ledger of every crime. It is a very long ledger.",
	"Four regions, four tiers: Hollowmere, Silverport, Moonspire and the Astral Dominion.",
}

local player = Players.LocalPlayer
local gui = Instance.new("ScreenGui")
gui.Name = "LoadingScreen"
gui.IgnoreGuiInset = true
gui.DisplayOrder = 100
gui.ResetOnSpawn = false

local back = Instance.new("Frame")
back.Size = UDim2.fromScale(1, 1)
back.BackgroundColor3 = Color3.fromRGB(18, 16, 30)
back.Parent = gui

local function label(text: string, y: number, size: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(0.8, 0, 0, size + 10)
	l.Position = UDim2.fromScale(0.1, y)
	l.Font = Enum.Font.GothamBold
	l.TextSize = size
	l.TextWrapped = true
	l.TextColor3 = color
	l.Text = text
	l.Parent = back
	return l
end

local title = label("Arcane Extraction", 0.22, 40, Color3.fromRGB(255, 215, 120))
local welcome = label("Welcome, apprentice.", 0.32, 20, Color3.new(1, 1, 1))
local tip = label(TIPS[math.random(#TIPS)], 0.55, 16, Color3.fromRGB(210, 210, 230))
local lore = label(LORE[math.random(#LORE)], 0.65, 14, Color3.fromRGB(170, 160, 210))
lore.Font = Enum.Font.GothamMedium

local bar = Instance.new("Frame")
bar.Size = UDim2.new(0.5, 0, 0, 10)
bar.Position = UDim2.fromScale(0.25, 0.45)
bar.BackgroundColor3 = Color3.fromRGB(50, 46, 70)
bar.BorderSizePixel = 0
bar.Parent = back
local fill = Instance.new("Frame")
fill.Size = UDim2.fromScale(0, 1)
fill.BackgroundColor3 = Color3.fromRGB(255, 215, 120)
fill.BorderSizePixel = 0
fill.Parent = bar

local function button(text: string, x: number): TextButton
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(140, 40)
	b.Position = UDim2.new(0.5, x, 0.78, 0)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 18
	b.Text = text
	b.TextColor3 = Color3.new(1, 1, 1)
	b.BackgroundColor3 = Color3.fromRGB(70, 60, 110)
	b.Parent = back
	return b
end
local skip = button("Skip", -150)
local proceed = button("Continue", 10)
proceed.Visible = false

local closed = false
local function close()
	if not closed then
		closed = true
		gui:Destroy()
	end
end
skip.Activated:Connect(close)
proceed.Activated:Connect(close)

gui.Parent = player:WaitForChild("PlayerGui")
ReplicatedFirst:RemoveDefaultLoadingScreen()

local function refreshWelcome()
	local level = player:GetAttribute("Level")
	if typeof(level) == "number" and level > 1 then
		welcome.Text = `Welcome back, level {level} wizard. Your next goal waits in the Tavern.`
	end
end
player:GetAttributeChangedSignal("Level"):Connect(refreshWelcome)
refreshWelcome()

local started = os.clock()
local peak = 1
local tipIndex = 0
while not closed do
	local queued = ContentProvider.RequestQueueSize
	peak = math.max(peak, queued)
	local loaded = game:IsLoaded()
	local progress = if loaded and queued == 0 then 1 else math.clamp(1 - queued / peak, 0, 0.95)
	fill.Size = UDim2.fromScale(progress, 1)
	if loaded and queued == 0 then
		-- 0.48 PX01-01 / PX05-58: in the protected opening (server attribute
		-- Prologue, Prologue048 only) control comes straight after loading;
		-- no Continue click. Returning players keep Skip / Continue (0.46).
		if player:GetAttribute("Prologue") ~= nil or player:GetAttribute("EntryMenu") == true then
			close()
			break
		end
		proceed.Visible = true
		skip.Visible = false
		title.Text = "Ready"
	end
	if os.clock() - started > 4 * (tipIndex + 1) then
		tipIndex += 1
		tip.Text = TIPS[tipIndex % #TIPS + 1]
	end
	if loaded and os.clock() - started > 60 then
		close() -- never trap a player behind it
	end
	task.wait(0.2)
end
