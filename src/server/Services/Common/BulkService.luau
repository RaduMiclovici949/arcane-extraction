--!strict
-- Bulk actions and View All Storage (0.46 WP16: FD42.27.a-c, QOL.4.c,
-- QOL.8-QOL.11, M8.9, FD42.35.b). Every bulk action is quote -> confirm:
--   RequestBulkQuote(action, uids, from?, to?)            -> BulkQuote(quote)
--   RequestBulkCommit(action, uids, version, from?, to?)  -> BulkDone(action)
--     or a fresh BulkQuote when anything changed (stock, room, prices): an
--     older version is never committed (QOL.9). A quote changes nothing, so
--     cancelling = not committing (QOL.11).
--   action "Sell"    expedition merchant (MerchantService, Map, sale session)
--          "Salvage" Tavern workbench / Wand Workshop (CraftingService)
--          "Move"    between containers (stash, Eternal Vault, chests); each
--                    owner hands out its container (InventoryService /
--                    StorageService / PropertyService :Container(s)), the move
--                    is one non-yielding step after a fresh plan
--   Protected (QOL.10): locked, bound, items an active quest asks for, and
--   anything the action or destination doesn't take, listed with the reason.
--   RequestStorageOverview() -> StorageOverview({ containers }) (M8.9)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Quests = require(Shared.Config.Quests)
local Text = require(Shared.Util.Text)
local BulkQuote = require(Shared.Util.BulkQuote)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local BulkService = {}
BulkService.OptionalDependencies = { "MerchantService", "StorageService", "PropertyService" }

local DataService: any
local InventoryService: any
local CraftingService: any
local MerchantService: any
local StorageService: any
local PropertyService: any
local Notify = Net.get("Notify")
local QuoteRemote = Net.get("BulkQuote")
local canQuote = RateLimit.new(0.25)
local canCommit = RateLimit.new(0.5)
local canOverview = RateLimit.new(1)

local ACTIONS = { Sell = true, Salvage = true, Move = true }

-- Items an active quest asks for (protected from bulk actions).
function BulkService.questItems(data: any): { [string]: boolean }
	local items: { [string]: boolean } = {}
	for questId in (data and data.Quests and data.Quests.Active) or {} do
		local quest = Quests.ById and Quests.ById[questId]
		if quest and quest.task and quest.task.item then
			items[quest.task.item] = true
		end
	end
	return items
end

-- Every container this player can use here (stash first).
local function containers(player: Player): { any }
	local list = {}
	local stash = InventoryService:Container(player)
	if stash then
		table.insert(list, stash)
	end
	local eternal = StorageService and StorageService:Container(player)
	if eternal then
		table.insert(list, eternal)
	end
	if PropertyService then
		for _, chest in PropertyService:Containers(player) do
			table.insert(list, chest)
		end
	end
	return list
end

local function containerById(player: Player, id: string): any?
	for _, container in containers(player) do
		if container.id == id then
			return container
		end
	end
	return nil
end

-- The move quote: destination rules + capacity projection (QOL.4.c).
local function quoteMove(
	player: Player,
	uids: { string },
	fromId: string,
	toId: string,
	questItems: any
): BulkQuote.Quote?
	if fromId == toId then
		return nil
	end
	local from, to = containerById(player, fromId), containerById(player, toId)
	if not from or not to then
		return nil
	end
	local options: BulkQuote.Options = { accepts = to.accepts, questItems = questItems }
	local first = BulkQuote.build("Move", from.items, uids, options)
	local after, full = BulkQuote.projection(#from.items, #to.items, to.capacity, #first.lines)
	local quote = BulkQuote.build("Move", from.items, uids, options, {
		from = fromId,
		to = toId,
		fromAfter = after.from,
		toAfter = after.to,
		toCapacity = after.capacity,
	})
	quote.blocked = quote.blocked or full
	return quote
end

local function quote(player: Player, action: string, uids: { string }, fromId: string?, toId: string?): BulkQuote.Quote?
	local data = DataService:GetData(player)
	if not data then
		return nil
	end
	local questItems = BulkService.questItems(data)
	if action == "Sell" then
		return MerchantService and MerchantService:QuoteSale(player, uids, questItems)
	elseif action == "Salvage" then
		return CraftingService:QuoteSalvage(player, uids, questItems)
	end
	return quoteMove(player, uids, fromId or "", toId or "", questItems)
end

local function move(player: Player, q: BulkQuote.Quote): boolean
	local from = containerById(player, q.extra.from)
	local to = containerById(player, q.extra.to)
	if not from or not to then
		return false
	end
	-- one non-yielding step: take each quoted item out of `from`, append to `to`
	local moving: { any } = {}
	for _, line in q.lines do
		for index, item in from.items do
			if item.uid == line.uid then
				table.insert(moving, table.remove(from.items, index))
				break
			end
		end
	end
	if #moving ~= #q.lines then
		for _, item in moving do
			table.insert(from.items, item) -- never half a move
		end
		return false
	end
	for _, item in moving do
		table.insert(to.items, item)
	end
	from.changed()
	to.changed()
	Notify:FireClient(player, Text.format("Bulk.MovedItemSTo", { movingCount = #moving, label = to.label }), "good")
	return true
end

-- types -> ranges -> rate limit -> state -> rules (CLAUDE.md rule 5)
local function cleanUids(uids: unknown): { string }?
	if typeof(uids) ~= "table" then
		return nil
	end
	local list: { string } = {}
	for index, uid in uids :: { any } do
		if typeof(index) ~= "number" or typeof(uid) ~= "string" or #uid > 64 or #list >= BulkQuote.MaxItems then
			return nil
		end
		table.insert(list, uid)
	end
	return if #list > 0 then list else nil
end

local function cleanId(id: unknown): string?
	return if typeof(id) == "string" and #id <= 24 then id else nil
end

local function send(player: Player, action: string, q: BulkQuote.Quote?)
	if q then
		QuoteRemote:FireClient(player, q)
	else
		Notify:FireClient(player, Text.format("Bulk.IsntAvailableHere", { action = action }), "bad")
	end
end

local function onQuote(player: Player, action: unknown, uids: unknown, fromId: unknown, toId: unknown)
	local list = cleanUids(uids)
	if typeof(action) ~= "string" or not ACTIONS[action] or not list or not canQuote(player) then
		return
	end
	send(player, action :: string, quote(player, action :: string, list, cleanId(fromId), cleanId(toId)))
end

local function onCommit(
	player: Player,
	action: unknown,
	uids: unknown,
	version: unknown,
	fromId: unknown,
	toId: unknown
)
	local list = cleanUids(uids)
	if typeof(action) ~= "string" or not ACTIONS[action] or not list or typeof(version) ~= "string" then
		return
	end
	if #version > 16 or not canCommit(player) then
		return
	end
	local data = DataService:GetData(player)
	local questItems = BulkService.questItems(data)
	local stale: BulkQuote.Quote? = nil
	if action == "Sell" then
		if not MerchantService then
			return send(player, "Sell", nil)
		end
		stale = MerchantService:SellSelected(player, list, version :: string, questItems)
		if not stale then
			Net.get("BulkDone"):FireClient(player, "Sell")
			return
		end
	elseif action == "Salvage" then
		local ok, fresh = CraftingService:SalvageSelected(player, list, version :: string, questItems)
		if ok then
			Net.get("BulkDone"):FireClient(player, "Salvage")
			return
		end
		stale = fresh
	else
		local q = quoteMove(player, list, cleanId(fromId) or "", cleanId(toId) or "", questItems)
		if q and q.version == version and not q.blocked and move(player, q) then
			Net.get("BulkDone"):FireClient(player, "Move")
			return
		end
		stale = q
	end
	if stale then
		Notify:FireClient(player, Text.get("Bulk.SomethingChangedStockRoom"), "info")
	end
	send(player, action :: string, stale)
end

local function overview(player: Player)
	local list = {}
	for _, container in containers(player) do
		table.insert(list, {
			id = container.id,
			label = container.label,
			capacity = container.capacity,
			items = table.clone(container.items),
		})
	end
	Net.get("StorageOverview"):FireClient(player, { containers = list })
end

function BulkService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	CraftingService = registry.CraftingService
	MerchantService = registry.MerchantService
	StorageService = registry.StorageService
	PropertyService = registry.PropertyService
end

function BulkService:Start()
	Net.get("RequestBulkQuote").OnServerEvent:Connect(onQuote)
	Net.get("RequestBulkCommit").OnServerEvent:Connect(onCommit)
	Net.get("RequestStorageOverview").OnServerEvent:Connect(function(player: Player)
		if canOverview(player) then
			overview(player)
		end
	end)
end

return BulkService
