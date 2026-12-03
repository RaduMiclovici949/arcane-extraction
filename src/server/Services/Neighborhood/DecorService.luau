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

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Furniture = require(Shared.Config.Furniture)
local Text = require(Shared.Util.Text)
local HouseThemes = require(Shared.Config.HouseThemes)
local Placement = require(Shared.Util.Placement)
local EstateRules = require(Shared.Util.EstateRules)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local Build = require(Util.Build)

local DecorService = {}

local DataService: any
local HouseService: any
local UnlockService: any

local Notify = Net.get("Notify")
local canPlace = RateLimit.new(0.15)
local canRequest = RateLimit.new(0.4)

local DECOR_MODEL = "DecorModel"
local INTERIOR_FLOOR = 0.4 -- HouseService's floor thickness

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
	local model = Instance.new("Model")
	model.Name = DECOR_MODEL
	local top = plot.Size.Y / 2
	for _, piece in data.House.Decor do
		local def = Furniture.ById[piece.Id]
		if def then
			local lift = top + (if piece.Zone == "Interior" then INTERIOR_FLOOR else 0) + def.size.Y / 2
			local part = Build.part(
				model,
				def.displayName,
				def.size,
				plot.CFrame * CFrame.new(piece.X, lift, piece.Z) * CFrame.Angles(0, math.rad(piece.R), 0),
				def.color,
				Enum.Material.Fabric
			)
			part:SetAttribute("DecorId", piece.Id)
		end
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
}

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
	return {
		theme = { Interior = data.House.Theme.Interior, Exterior = data.House.Theme.Exterior },
		decor = table.clone(data.House.Decor),
		ownedThemes = owned,
		maxPieces = Furniture.Placement.MaxPieces[math.min(tier, #Furniture.Placement.MaxPieces)],
		canUndo = #(undoStacks[player] or {}) > 0,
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
	local why = Placement.check({
		pieces = data.House.Decor,
		candidate = piece,
		ignore = ignore,
		tier = data.House.Tier,
		plotX = plot.Size.X,
		plotZ = plot.Size.Z,
		owned = UnlockService:Has(player, `Furniture_{id}`),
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
		local why = Placement.check({
			pieces = decor,
			candidate = entry.piece,
			tier = data.House.Tier,
			plotX = plot.Size.X,
			plotZ = plot.Size.Z,
			owned = UnlockService:Has(player, `Furniture_{entry.piece.Id}`),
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
end

function DecorService:Start()
	Net.get("RequestPlaceDecor").OnServerEvent:Connect(onPlace)
	Net.get("RequestMoveDecor").OnServerEvent:Connect(onMove)
	Net.get("RequestRemoveDecor").OnServerEvent:Connect(onRemove)
	Net.get("RequestUndoDecor").OnServerEvent:Connect(onUndo)
	Net.get("RequestSetTheme").OnServerEvent:Connect(onSetTheme)
	Net.get("RequestBuyDecor").OnServerEvent:Connect(onBuy)
	Players.PlayerRemoving:Connect(function(player)
		undoStacks[player] = nil
	end)
end

return DecorService
