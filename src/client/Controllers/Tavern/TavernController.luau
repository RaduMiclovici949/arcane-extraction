--!strict
-- The Wizard's Tavern: a walkable lobby. Registers what each station does
-- (src/client/Util/Stations) and builds the Tavern-only windows:
--   Stash              : shared StashWindow
--   Shop               : shared ShopWindow (Tavern list) + brooms
--   Quartermaster      : free claims (starter kit, Frost Bolt)
--   MapBoard           : maps with gear score brackets
--   TravelNeighborhood : portal to your house
-- Every button only sends a Request*; the server decides. Display only.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local Maps = require(Shared.Config.Maps)
local Shops = require(Shared.Config.Shops)
local Brooms = require(Shared.Config.Brooms)
local Lore = require(Shared.Config.Lore)
local PlayerConfig = require(Shared.Config.Player)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local ItemUi = require(Util.ItemUi)
local Stations = require(Util.Stations)
local StashWindow = require(Util.StashWindow)
local ShopWindow = require(Util.ShopWindow)
local CraftingWindow = require(Util.CraftingWindow)

local LocalPlayer = Players.LocalPlayer

local TavernController = {}
local InventoryController

local RequestJoinMap = Net.get("RequestJoinMap")
local RequestClaim = Net.get("RequestClaim")
local RequestBuyBroom = Net.get("RequestBuyBroom")
local RequestTravel = Net.get("RequestTravel")

local latest: any = nil -- last inventory snapshot

function TavernController:Init(registry)
	InventoryController = registry.InventoryController
end

-- Free claims with a live cooldown on each button. Returns a refresh function.
local function buildQuartermaster(stations: Stations.Manager): () -> ()
	local body = stations:window("Quartermaster", "Free Gear", Vector2.new(420, 250))
	Ui.label(
		body,
		"Free gear is bound: it can't be sold and is lost if you die. Come back any time for a new starter kit.",
		UDim2.new(1, 0, 0, 40),
		UDim2.fromOffset(0, 0),
		13,
		Ui.Colors.Muted
	)
	local buttons: { [string]: TextButton } = {}
	for i, claimId in PlayerConfig.ClaimOrder do
		local claim = PlayerConfig.FreeClaims[claimId]
		local names = {}
		for _, grant in claim.items do
			local template = Items[grant.templateId]
			table.insert(names, if template then template.displayName else grant.templateId)
		end
		local y = 48 + (i - 1) * 70
		Ui.label(body, table.concat(names, ", "), UDim2.new(1, -170, 0, 40), UDim2.fromOffset(0, y + 8), 13)
		local button = Ui.button(body, "", UDim2.fromOffset(160, 44), function()
			RequestClaim:FireServer(claimId)
		end)
		button.Position = UDim2.new(1, -160, 0, y)
		buttons[claimId] = button
	end
	return function()
		local now = workspace:GetServerTimeNow()
		local readyAt = if latest then latest.claimsReadyAt or {} else {}
		for claimId, button in buttons do
			local claim = PlayerConfig.FreeClaims[claimId]
			local wait = (readyAt[claimId] or 0) - now
			if wait > 0 then
				button.Text = `{claim.displayName}\n{Ui.formatDuration(wait)}`
				button.BackgroundColor3 = Ui.Colors.PanelLight
			else
				button.Text = `Claim {claim.displayName}`
				button.BackgroundColor3 = Color3.fromRGB(60, 90, 140)
			end
		end
	end
end

-- Maps with gear score brackets. Returns a refresh(snapshot) function.
-- The lore book: every page of Hollowmere's story you've brought home
-- ("LorePages" attribute from UnlockService). Missing pages show as ???.
local function buildLoreBook(stations: Stations.Manager)
	local body = stations:window("LoreBook", "Lore of Hollowmere", Vector2.new(520, 420))
	local header = Ui.label(body, "", UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 0), 13, Ui.Colors.Muted)
	local list = Ui.list(body, UDim2.new(1, 0, 1, -26), UDim2.fromOffset(0, 26))
	local function refresh()
		Ui.clearRows(list)
		local found: { [string]: boolean } = {}
		for _, index in string.split((LocalPlayer:GetAttribute("LorePages") :: string?) or "", ",") do
			found[index] = true
		end
		local count = 0
		for index, page in Lore do
			local known = found[tostring(index)] == true
			count += if known then 1 else 0
			local text = if known then `{index}. {page.title}: {page.text}` else `{index}. ???`
			local label = Ui.label(
				list,
				text,
				UDim2.new(1, -8, 0, 40),
				nil,
				13,
				if known then Ui.Colors.Text else Ui.Colors.Muted
			)
			label.LayoutOrder = index
		end
		header.Text = `{count} / {#Lore} pages found. Find them in Hollowmere's containers; all of them earns a title.`
	end
	LocalPlayer:GetAttributeChangedSignal("LorePages"):Connect(refresh)
	refresh()
end

local function buildMapBoard(stations: Stations.Manager): (any) -> ()
	local body = stations:window("MapBoard", "Maps", Vector2.new(460, 300))
	local scoreLabel = Ui.label(body, "", UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 0), 14, Ui.Colors.Muted)
	local list = Ui.list(body, UDim2.new(1, 0, 1, -28), UDim2.fromOffset(0, 28))
	return function(snapshot)
		Ui.clearRows(list)
		local gearScore = snapshot.gearScore
		scoreLabel.Text = `Your gear score: {gearScore}  (free bound gear counts 0)`
		for i, mapId in Maps.Order do
			local map = Maps.ById[mapId]
			local allowed = gearScore >= map.gearScore.min and gearScore <= map.gearScore.max
			local row = Ui.panel(list, UDim2.new(1, -8, 0, 64), UDim2.new())
			row.BackgroundColor3 = Ui.Colors.PanelLight
			row.LayoutOrder = i
			Ui.label(row, map.displayName, UDim2.new(1, -170, 0, 24), UDim2.fromOffset(10, 6), 15).Font =
				Enum.Font.GothamBold
			Ui.label(
				row,
				`Gear score {map.gearScore.min}-{map.gearScore.max}  ·  up to {map.maxPlayers} players`,
				UDim2.new(1, -170, 0, 30),
				UDim2.fromOffset(10, 30),
				12,
				Ui.Colors.Muted
			)
			local join = Ui.button(row, if allowed then "Join" else "Locked", UDim2.fromOffset(70, 40), function()
				RequestJoinMap:FireServer(mapId, "Wizard")
			end, if allowed then Color3.fromRGB(40, 120, 60) else nil)
			join.AnchorPoint = Vector2.new(1, 0.5)
			join.Position = UDim2.new(1, -10, 0.5, 0)
			-- Police use an issued loadout: any map, solo, nothing to lose
			local police = Ui.button(row, "Police", UDim2.fromOffset(70, 40), function()
				RequestJoinMap:FireServer(mapId, "Police")
			end, Color3.fromRGB(50, 80, 160))
			police.AnchorPoint = Vector2.new(1, 0.5)
			police.Position = UDim2.new(1, -86, 0.5, 0)
		end
	end
end

-- Broom rows appended to the shop list; rebuilt when OwnedBrooms changes.
local function addBroomRows(list: ScrollingFrame)
	local broomHeader = Ui.label(list, "Brooms (permanent, never lost)", UDim2.new(1, -8, 0, 26), nil, 15)
	broomHeader.Font = Enum.Font.GothamBold
	broomHeader.LayoutOrder = 1000
	local rows: { Frame } = {}
	local function refresh()
		for _, row in rows do
			row:Destroy()
		end
		table.clear(rows)
		local owned = string.split((LocalPlayer:GetAttribute("OwnedBrooms") :: string?) or Brooms.Free, ",")
		for i, def in Brooms.List do
			local isOwned = table.find(owned, def.id) ~= nil
			local actions: { ItemUi.Action } = {}
			if not isOwned then
				table.insert(actions, {
					text = `{def.price} g`,
					onClick = function()
						RequestBuyBroom:FireServer(def.id)
					end,
				})
			end
			local text = `{def.displayName}  ·  speed {def.speed}` .. (if isOwned then "  ·  OWNED" else "")
			table.insert(rows, ItemUi.row(list, 1000 + i, text, def.tier, actions, 72))
		end
	end
	LocalPlayer:GetAttributeChangedSignal("OwnedBrooms"):Connect(refresh)
	refresh()
end

function TavernController:Start()
	local gui = Ui.screen("Tavern", 6)
	Ui.goldPanel(gui, LocalPlayer)

	local stations = Stations.new(gui)
	StashWindow.build(stations, InventoryController)
	local shopList = ShopWindow.build(stations, {
		stationType = "Shop",
		title = "Shop",
		note = "Bought gear goes to your stash. It counts toward gear score and is lost on death.",
		offers = Shops.Tavern,
	})
	addBroomRows(shopList)
	local refreshClaims = buildQuartermaster(stations)
	local refreshMaps = buildMapBoard(stations)
	buildLoreBook(stations)
	CraftingWindow.build(stations, InventoryController, {
		stationType = "Workbench",
		title = "Workbench",
		where = { "Tavern" },
		salvage = true,
	})
	stations:action("TravelNeighborhood", "Travel", "Your House", function()
		RequestTravel:FireServer("Neighborhood")
	end)

	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	stations:start()

	InventoryController:OnChanged(function(snapshot)
		latest = snapshot
		refreshMaps(snapshot)
		refreshClaims()
	end)

	-- Live claim cooldowns
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.5 then
			elapsed = 0
			refreshClaims()
		end
	end)
end

return TavernController
