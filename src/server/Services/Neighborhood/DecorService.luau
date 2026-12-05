--!strict
-- Owner of House.Theme and House.Decor (0.46 WP11). Neighborhood only.
--   M8.6  themes on the fixed house architecture (Config/HouseThemes):
--         RequestSetTheme(slot, themeId)  wear an owned theme ("" = free one)
--   FDL.R7.41 furniture / theme sources: RequestBuyDecor(kind, id) buys a
--         gold-priced "Theme" or "Furniture" as a permanent unlock (MOCK Robux
--         products, crafting, loot blueprints and achievements grant the same
--         unlocks elsewhere)
--   M8.7 / FD42.56 free placement inside the Interior / Garden zones
--         (Shared/Util/Placement validates zone, collision, limits and the
--         bounded, snapped transform):
--         RequestPlaceDecor(furnitureId, zone, x, z, rotation)
--         RequestMoveDecor(index, zone, x, z, rotation)   one step (FD42.56.c)
--         RequestRemoveDecor(index)                       back to your unlocks
--         RequestUndoDecor()                              undo the last action (FD42.56.e)
--         The preview with snapping and rotation is client-side (PlacementMode)
--         with the same rules; only the owner changes their own plot.
-- Draws the placed furniture on the plot (model "DecorModel"); HouseService
-- draws the house with the themes and sends everything in HomeSnapshot.
-- 0.47 F housing: every Config/Furniture.Placeable piece. Ownership follows
-- Shared/Util/FurnitureRules (unlocks, quest / chronicle rights, and for the
-- item-backed Trophy Gallery displays the actual items in your stash: each
-- drawn display carries the UID it shows; displays whose item left the stash
-- are taken down). Each 0.47 piece draws its own greybox (FurnitureRules
-- .greybox) with its name, or the drop-in Model ServerStorage
-- .FurnitureAssets.<id> (FA-0.47-08; pivot = footprint center on the floor).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Furniture = require(Shared.Config.Furniture)
local Text = require(Shared.Util.Text)
local HouseThemes = require(Shared.Config.HouseThemes)
local Placement = require(Shared.Util.Placement)
local FurnitureRules = require(Shared.Util.FurnitureRules)
local MuseumRules = require(Shared.Util.MuseumRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local EstateRules = require(Shared.Util.EstateRules)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local Build = require(Util.Build)

local DecorService = {}

local DataService: any
local HouseService: any
local UnlockService: any
local InventoryService: any
local SettingsService: any

local Notify = Net.get("Notify")
local canPlace = RateLimit.new(0.15)
local canRequest = RateLimit.new(0.4)

local DECOR_MODEL = "DecorModel"
local INTERIOR_FLOOR = 0.4 -- HouseService's floor thickness
local ASSET_FOLDER = "FurnitureAssets" -- FA-0.47-08 drop-in art (Model named by the piece id)

type Undo = { kind: "Place" | "Move" | "Remove", piece: Placement.Piece, before: Placement.Piece? }
local undoStacks: { [Player]: { Undo } } = {}

local function same(a: Placement.Piece?, b: Placement.Piece?): boolean
	return a ~= nil and b ~= nil and a.Id == b.Id and a.Zone == b.Zone and a.X == b.X and a.Z == b.Z and a.R == b.R
end

local function indexOf(list: { Placement.Piece }, piece: Placement.Piece): number?
	for index, other in list do
		if same(other, piece) then
			return index
		end
	end
	return nil
end

local function pushUndo(player: Player, entry: Undo)
	local stack = undoStacks[player] or {}
	undoStacks[player] = stack
	table.insert(stack, entry)
	while #stack > Furniture.Placement.UndoDepth do
		table.remove(stack, 1)
	end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local function stashOf(player: Player): { FurnitureRules.StashItem }
	return InventoryService:GetStash(player)
end

-- Displays whose item is no longer in the stash come down (the item was
-- sold, traded or packed; nothing to give back: the item itself moved).
local function pruneDisplays(player: Player, data: any)
	local _, orphans = FurnitureRules.assignDisplays(data.House.Decor, stashOf(player))
	for _, index in orphans do
		table.remove(data.House.Decor, index)
	end
	if #orphans > 0 then
		undoStacks[player] = nil
		Notify:FireClient(player, Text.format("Decor.DisplaysTakenDown", { count = #orphans }), "info")
	end
end

local function material(name: string): Enum.Material
	local ok, value = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	return if ok and value then value else Enum.Material.SmoothPlastic
end

-- One placed piece: drop-in art, else its greybox parts and a name label.
local function drawPiece(model: Model, piece: Placement.Piece, base: CFrame, uid: string?, plaque: string?)
	local def = Furniture.Placeable[piece.Id]
	local parts = FurnitureRules.greybox(piece.Id)
	if not def or not parts then
		return
	end
	local holder = Instance.new("Model")
	holder.Name = def.displayName
	holder:SetAttribute("DecorId", piece.Id)
	if uid then
		holder:SetAttribute("ItemUid", uid) -- the actual owned item this display shows
	end
	if plaque then
		holder:SetAttribute("Plaque048", plaque) -- 0.48 WP06: the visitor-safe plaque (MuseumRules)
	end
	local folder = ServerStorage:FindFirstChild(ASSET_FOLDER)
	local asset = folder and folder:FindFirstChild(piece.Id)
	if asset and asset:IsA("Model") then
		local skin = asset:Clone()
		skin:PivotTo(base)
		skin.Parent = holder
		holder:SetAttribute("DecorBody", "asset")
	else
		holder:SetAttribute("DecorBody", "greybox")
		local first: BasePart? = nil
		for _, p in parts do
			local at = base * CFrame.new(p.offset)
			if p.shape == "Cylinder" then
				at *= CFrame.Angles(0, 0, math.rad(90)) -- cylinders stand on their X axis
			end
			local made: BasePart
			if p.shape == "Wedge" then
				local wedge = Instance.new("WedgePart")
				wedge.Name = p.name
				wedge.Anchored = true
				wedge.Size = p.size
				wedge.CFrame = at
				wedge.Color = p.color
				wedge.Material = material(p.material)
				wedge.Parent = holder
				made = wedge
			else
				local block = Build.part(holder, p.name, p.size, at, p.color, material(p.material))
				if p.shape == "Cylinder" then
					block.Shape = Enum.PartType.Cylinder
				elseif p.shape == "Ball" then
					block.Shape = Enum.PartType.Ball
				end
				made = block
			end
			first = first or made
		end
		if first and def.row then
			Build.sign(first, def.displayName, Color3.new(1, 1, 1), { width = 160, height = 28, maxDistance = 30 })
		end
	end
	holder.Parent = model
end

function DecorService:Draw(player: Player)
	local plot = HouseService:GetPlot(player)
	if not plot then
		return
	end
	local old = plot:FindFirstChild(DECOR_MODEL)
	if old then
		old:Destroy()
	end
	local data = DataService:GetData(player)
	if not data or data.House.Tier <= 0 then
		return
	end
	pruneDisplays(player, data)
	local shown = FurnitureRules.assignDisplays(data.House.Decor, stashOf(player))
	-- 0.48 WP06 (Loot048, PX04-33 / 36 / 40): each display carries a plaque of
	-- verified facts only, in the owner's chosen detail ("Full" / "NameOnly")
	local plaques: { [number]: string } = {}
	if FeatureFlags.isEnabled("Loot048") then
		local byUid: { [string]: any } = {}
		for _, item in stashOf(player) do
			byUid[item.uid] = item
		end
		local prefs = if SettingsService then SettingsService:Get(player) else nil
		local mode = if prefs then prefs.MuseumPlaques else nil
		for index, uid in shown do
			if byUid[uid] then
				plaques[index] = MuseumRules.plaque(byUid[uid], mode)
			end
		end
	end
	local model = Instance.new("Model")
	model.Name = DECOR_MODEL
	local top = plot.Size.Y / 2
	for index, piece in data.House.Decor do
		local lift = top + (if piece.Zone == "Interior" then INTERIOR_FLOOR else 0)
		drawPiece(
			model,
			piece,
			plot.CFrame * CFrame.new(piece.X, lift, piece.Z) * CFrame.Angles(0, math.rad(piece.R), 0),
			shown[index],
			plaques[index]
		)
	end
	model.Parent = plot
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------

export type View = {
	theme: { Interior: string, Exterior: string },
	decor: { Placement.Piece },
	ownedThemes: { string },
	maxPieces: number,
	canUndo: boolean,
	-- 0.47 Trophy Gallery: displays placed, capacity, and which placed piece
	-- (index into decor) shows which owned item UID
	gallery: { count: number, capacity: number, shows: { { index: number, uid: string } } },
}

-- 0.47: every placeable piece this player owns (unlocks, quest / chronicle
-- rights, displays of items in the stash). HomeSnapshot.ownedFurniture.
function DecorService:OwnedFurniture(player: Player): { string }
	local data = DataService:GetData(player)
	return if data then FurnitureRules.ownedList(data, stashOf(player)) else {}
end

function DecorService:Describe(player: Player): View?
	local data = DataService:GetData(player)
	if not data or not data.House.Theme then
		return nil
	end
	local owned: { string } = {}
	for _, theme in HouseThemes.List do
		if EstateRules.themeOwned(theme, data.Unlocks, data.Level or 1) then
			table.insert(owned, theme.id)
		end
	end
	local tier = math.max(1, data.House.Tier)
	local shows: { { index: number, uid: string } } = {}
	for index, uid in (FurnitureRules.assignDisplays(data.House.Decor, stashOf(player))) do
		table.insert(shows, { index = index, uid = uid })
	end
	table.sort(shows, function(a, b)
		return a.index < b.index
	end)
	return {
		theme = { Interior = data.House.Theme.Interior, Exterior = data.House.Theme.Exterior },
		decor = table.clone(data.House.Decor),
		ownedThemes = owned,
		maxPieces = Furniture.Placement.MaxPieces[math.min(tier, #Furniture.Placement.MaxPieces)],
		canUndo = #(undoStacks[player] or {}) > 0,
		gallery = {
			count = FurnitureRules.galleryCount(data.House.Decor),
			capacity = Furniture.Gallery.Capacity,
			shows = shows,
		},
	}
end

-- After the house changed tier: pieces that no longer fit go back to your
-- unlocks (nothing is lost; furniture is a permanent unlock).
function DecorService:Revalidate(player: Player)
	local data = DataService:GetData(player)
	local plot = HouseService:GetPlot(player)
	if not data or not plot or not data.House.Decor then
		return
	end
	local misfits = Placement.misfits(data.House.Decor, data.House.Tier, plot.Size.X, plot.Size.Z)
	for _, index in misfits do
		table.remove(data.House.Decor, index)
	end
	if #misfits > 0 then
		undoStacks[player] = nil
		Notify:FireClient(player, Text.format("Decor.FurniturePieceSNo", { misfitsCount = #misfits }), "info")
	end
end

---------------------------------------------------------------------------
-- Remotes
---------------------------------------------------------------------------

-- Common checks for a placement request. Returns the data and plot, or nil.
local function editable(player: Player): (any, BasePart?)
	local data = DataService:GetData(player)
	if not data or data.Run or not data.House.Decor then
		return nil, nil
	end
	if data.House.Tier <= 0 then
		Notify:FireClient(player, Text.get("Decor.BuyAHouseFirst"), "bad")
		return nil, nil
	end
	local plot = HouseService:GetPlot(player)
	if not plot then
		Notify:FireClient(player, Text.get("Decor.YourLotIsntIn"), "bad")
		return nil, nil
	end
	return data, plot
end

local function isNumber(v: unknown): boolean
	return typeof(v) == "number" and v == v
end

-- Validates (types -> snapped transform -> rules) and returns the piece or nil.
local function candidate(
	player: Player,
	data: any,
	plot: BasePart,
	id: string,
	zone: string,
	x: number,
	z: number,
	r: number,
	ignore: number?
): Placement.Piece?
	local sx, sz, sr = Placement.snap(x, z, r)
	local piece: Placement.Piece = { Id = id, Zone = zone, X = sx, Z = sz, R = sr }
	local allowance = FurnitureRules.allowance(id, data, stashOf(player))
	local why = Placement.check({
		pieces = data.House.Decor,
		candidate = piece,
		ignore = ignore,
		tier = data.House.Tier,
		plotX = plot.Size.X,
		plotZ = plot.Size.Z,
		owned = allowance > 0,
		allowance = allowance,
	})
	if why then
		Notify:FireClient(player, Text.format("Decor.CantPlaceThat", { why = why }), "bad")
		return nil
	end
	return piece
end

local function changed(player: Player)
	DecorService:Draw(player)
	HouseService:PushSnapshot(player)
end

local function onPlace(player: Player, id: unknown, zone: unknown, x: unknown, z: unknown, r: unknown)
	if typeof(id) ~= "string" or typeof(zone) ~= "string" or #(id :: string) > 40 or #(zone :: string) > 16 then
		return
	end
	if not isNumber(x) or not isNumber(z) or not isNumber(r) or not canPlace(player) then
		return
	end
	local data, plot = editable(player)
	if not data or not plot then
		return
	end
	local piece = candidate(player, data, plot, id :: string, zone :: string, x :: number, z :: number, r :: number)
	if piece then
		table.insert(data.House.Decor, piece)
		pushUndo(player, { kind = "Place", piece = piece })
		changed(player)
	end
end

local function onMove(player: Player, index: unknown, zone: unknown, x: unknown, z: unknown, r: unknown)
	if typeof(index) ~= "number" or index % 1 ~= 0 or typeof(zone) ~= "string" or #(zone :: string) > 16 then
		return
	end
	if not isNumber(x) or not isNumber(z) or not isNumber(r) or not canPlace(player) then
		return
	end
	local data, plot = editable(player)
	local before = data and data.House.Decor[index :: number]
	if not data or not plot or not before then
		return
	end
	local piece =
		candidate(player, data, plot, before.Id, zone :: string, x :: number, z :: number, r :: number, index :: number)
	if piece then
		data.House.Decor[index :: number] = piece
		pushUndo(player, { kind = "Move", piece = piece, before = table.clone(before) })
		changed(player)
	end
end

local function onRemove(player: Player, index: unknown)
	if typeof(index) ~= "number" or index % 1 ~= 0 or not canPlace(player) then
		return
	end
	local data = editable(player)
	local piece = data and data.House.Decor[index :: number]
	if not data or not piece then
		return
	end
	table.remove(data.House.Decor, index :: number)
	pushUndo(player, { kind = "Remove", piece = piece })
	changed(player)
end

local function onUndo(player: Player)
	if not canPlace(player) then
		return
	end
	local data, plot = editable(player)
	local stack = undoStacks[player]
	local entry = stack and table.remove(stack)
	if not data or not plot or not entry then
		Notify:FireClient(player, Text.get("Decor.NothingToUndo"), "info")
		return
	end
	local decor: { Placement.Piece } = data.House.Decor
	local index = indexOf(decor, entry.piece)
	if entry.kind == "Place" then
		if index then
			table.remove(decor, index)
		end
	elseif entry.kind == "Move" and entry.before then
		local before = entry.before :: Placement.Piece
		if not index then
			return
		end
		local why = Placement.check({
			pieces = decor,
			candidate = before,
			ignore = index,
			tier = data.House.Tier,
			plotX = plot.Size.X,
			plotZ = plot.Size.Z,
			owned = true,
		})
		if why then
			Notify:FireClient(player, Text.format("Decor.CantUndo", { why = why }), "bad")
			return
		end
		decor[index] = before
	elseif entry.kind == "Remove" then
		local allowance = FurnitureRules.allowance(entry.piece.Id, data, stashOf(player))
		local why = Placement.check({
			pieces = decor,
			candidate = entry.piece,
			tier = data.House.Tier,
			plotX = plot.Size.X,
			plotZ = plot.Size.Z,
			owned = allowance > 0,
			allowance = allowance,
		})
		if why then
			Notify:FireClient(player, Text.format("Decor.CantUndo", { why = why }), "bad")
			return
		end
		table.insert(decor, entry.piece)
	end
	Notify:FireClient(player, Text.get("Decor.Undone"), "info")
	changed(player)
end

local function onSetTheme(player: Player, slot: unknown, themeId: unknown)
	if typeof(slot) ~= "string" or typeof(themeId) ~= "string" or #(themeId :: string) > 32 then
		return
	end
	if not table.find(HouseThemes.Slots, slot) or not canRequest(player) then
		return
	end
	local data = DataService:GetData(player)
	if not data or not data.House.Theme or data.House.Tier <= 0 then
		return
	end
	if themeId ~= "" then
		local theme = HouseThemes.ById[themeId :: string]
		if not theme or theme.slot ~= slot then
			return
		end
		if not EstateRules.themeOwned(theme, data.Unlocks, data.Level or 1) then
			Notify:FireClient(player, Text.format("Decor.YouDontOwnYet", { displayName = theme.displayName }), "bad")
			return
		end
	end
	data.House.Theme[slot :: string] = themeId
	HouseService:PushSnapshot(player)
end

-- Gold source for themes and furniture (FDL.R7.41, M8.6).
local function onBuy(player: Player, kind: unknown, id: unknown)
	if (kind ~= "Theme" and kind ~= "Furniture") or typeof(id) ~= "string" or #(id :: string) > 40 then
		return
	end
	if not canRequest(player) then
		return
	end
	local data = DataService:GetData(player)
	if not data or data.Run then
		return
	end
	local price: number? = nil
	local name = ""
	if kind == "Theme" then
		local theme = HouseThemes.ById[id :: string]
		price = if theme and theme.source.kind == "Gold" then theme.source.price else nil
		name = if theme then theme.displayName else ""
	else
		local def = Furniture.ById[id :: string]
		price = if def then def.sources.gold else nil
		name = if def then def.displayName else ""
	end
	if not price then
		return
	end
	local unlockId = `{kind}_{id}`
	if UnlockService:Has(player, unlockId) then
		Notify:FireClient(player, Text.format("Decor.YouAlreadyOwn", { name = name }), "info")
		return
	end
	if not DataService:TrySpendGold(player, price) then
		Notify:FireClient(player, Text.format("Decor.NotEnoughGoldNeeded", { price = price }), "bad")
		return
	end
	UnlockService:Grant(player, unlockId, `Bought {name}!`)
	HouseService:PushSnapshot(player)
end

function DecorService:Init(registry)
	DataService = registry.DataService
	HouseService = registry.HouseService
	UnlockService = registry.UnlockService
	InventoryService = registry.InventoryService
	SettingsService = registry.SettingsService
end

function DecorService:Start()
	Net.get("RequestPlaceDecor").OnServerEvent:Connect(onPlace)
	Net.get("RequestMoveDecor").OnServerEvent:Connect(onMove)
	Net.get("RequestRemoveDecor").OnServerEvent:Connect(onRemove)
	Net.get("RequestUndoDecor").OnServerEvent:Connect(onUndo)
	Net.get("RequestSetTheme").OnServerEvent:Connect(onSetTheme)
	Net.get("RequestBuyDecor").OnServerEvent:Connect(onBuy)
	-- 0.47 F-BENCH-1 (OB-F-08): a display whose item leaves the stash while
	-- the owner is home (salvaged, packed, traded) comes down at once, not at
	-- the next redraw, so the gallery never shows an item the owner lost
	InventoryService:OnChanged(function(player: Player)
		local data = DataService:GetData(player)
		if not data or data.House.Tier <= 0 then
			return
		end
		local _, orphans = FurnitureRules.assignDisplays(data.House.Decor, stashOf(player))
		if #orphans > 0 then
			DecorService:Draw(player)
			HouseService:PushSnapshot(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		undoStacks[player] = nil
	end)
	-- 0.48 WP06 (PX04-40): a new plaque privacy choice redraws the plaques
	if SettingsService then
		SettingsService:OnPrefChanged(function(player: Player, key: string)
			if key == "MuseumPlaques" and FeatureFlags.isEnabled("Loot048") then
				DecorService:Draw(player)
			end
		end)
	end
end

return DecorService
