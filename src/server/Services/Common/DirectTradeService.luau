--!strict
-- Two-sided direct trades and gifts in a safe hub (0.46 WP16: GC.F.7, M6.G6,
-- GC.F.8, GC.F.11). Market flag (off until the founder's real-DataStore
-- crash gate passes, like every cross-profile transfer). No fee.
--
--   RequestTradeOpen(targetUserId)          ask someone here to trade
--   RequestTradeRespond(sessionId, accept)  the target answers
--   RequestTradeSet(sessionId, uids, gold)  your side of the offer
--   RequestTradeConfirm(sessionId, rev)     confirm exactly this revision
--   RequestTradeClose(sessionId)            either side cancels
--   -> TradeSession(view) to both: both offers (item facts the server
--      read from the stash), revision, confirmations, scam warnings
--   RequestGift(targetUserId, uid)          a small gift (TradeRules limits)
--   RequestGiftRespond(giftId, accept)      -> GiftOffer({ giftId, from, item, value })
--
-- Any change to either offer makes a new revision and clears BOTH
-- confirmations. When both confirmed the same revision, Util/SwapLedger
-- moves everything (escrow both, durable saves, one atomic commit, then each
-- side settles once). Cancelling before that moves nothing. Privacy
-- (Social.Privacy.Trades) and blocks are checked for requests and gifts.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local ItemRules = require(Shared.Util.ItemRules)
local Shops = require(Shared.Config.Shops)
local Net = require(Shared.Net)
local Factions = require(Shared.Config.Factions)
local Util = script.Parent.Parent.Parent.Util
local SwapLedger = require(Util.SwapLedger)
local TradeLedger = require(Util.TradeLedger)
local TradeRules = require(Util.TradeRules)
local Analytics = require(Util.Analytics)
local Friends = require(Util.Friends)
local RateLimit = require(Util.RateLimit)

local DirectTradeService = {}

local DataService: any
local InventoryService: any
local SocialService: any
local SocialSafetyService: any -- 0.48 WP10 request limits (inert while Social048 is off)
local RaidService: any
local ProgressExtrasService: any
local Notify = Net.get("Notify")
local SessionRemote = Net.get("TradeSession")
local GiftRemote = Net.get("GiftOffer")
local canRequest = RateLimit.new(0.25)
local store: SwapLedger.Store

DirectTradeService.RequestSeconds = 30
DirectTradeService.GiftSeconds = 60
DirectTradeService.SaveTimeout = 10

type Side = { player: Player, uids: { string }, gold: number, confirmed: number?, changedAt: number }
type Session = { id: string, a: Side, b: Side, rev: number, accepted: boolean, busy: boolean }

local sessions: { [string]: Session } = {}
local sessionOf: { [Player]: string } = {}
local requests: { [Player]: { [Player]: number } } = {} -- target -> requester -> expires
local gifts: { [string]: { from: Player, to: Player, uid: string, expires: number } } = {}

local function enabled(): boolean
	return FeatureFlags.isEnabled("Market") and PlaceInfo.kind() == "Tavern"
end

local function value(item: any): number
	local offer = Shops.TavernById[item.id]
	return TradeRules.value(item, offer and offer.price)
end

local function sideOf(session: Session, player: Player): (Side?, Side?)
	if session.a.player == player then
		return session.a, session.b
	elseif session.b.player == player then
		return session.b, session.a
	end
	return nil, nil
end

-- Item facts for one side, read from the owner's stash (never from the client).
local function facts(side: Side): ({ any }, number)
	local data = DataService:GetData(side.player)
	local out, total = {}, 0
	for _, uid in side.uids do
		for _, item in data and data.Stash or {} do
			if item.uid == uid then
				local v = value(item)
				total += v
				table.insert(out, {
					uid = item.uid,
					id = item.id,
					tier = item.tier,
					c = item.c,
					rarity = ItemRules.rarityOf(item),
					value = v,
					enh = item.enh,
				})
				break
			end
		end
	end
	return out, total
end

local function push(session: Session)
	for _, pair in { { session.a, session.b }, { session.b, session.a } } do
		local me, them = pair[1], pair[2]
		local myItems, myValue = facts(me)
		local theirItems, theirValue = facts(them)
		local friend = Friends.are(me.player, them.player.UserId)
		SessionRemote:FireClient(me.player, {
			id = session.id,
			rev = session.rev,
			accepted = session.accepted,
			me = { items = myItems, gold = me.gold, confirmed = me.confirmed == session.rev },
			them = {
				name = them.player.DisplayName,
				items = theirItems,
				gold = them.gold,
				confirmed = them.confirmed == session.rev,
			},
			warnings = if session.accepted
				then TradeRules.warnings(myValue + me.gold, theirValue + them.gold, os.clock() - them.changedAt, friend)
				else {},
		})
	end
end

local function close(session: Session, reason: string)
	sessions[session.id] = nil
	for _, side in { session.a, session.b } do
		if sessionOf[side.player] == session.id then
			sessionOf[side.player] = nil
		end
		SessionRemote:FireClient(side.player, { id = session.id, closed = true, reason = reason })
	end
end

local function settle(player: Player, id: string)
	local data = DataService:GetData(player)
	if data and SwapLedger.sync(store, data, player.UserId, id, os.time()) then
		data.Trades.Open[`swap:{id}`] = nil
	end
	InventoryService:Refresh(player)
end

-- Both confirmed the same revision: move everything (or nothing).
-- Returns true when the swap committed.
local function execute(
	id: string,
	giver: Player,
	taker: Player,
	giverSide: Side,
	takerSide: Side,
	gift: boolean
): (boolean, string?)
	local giverData, takerData = DataService:GetData(giver), DataService:GetData(taker)
	if not giverData or not takerData or giverData.Run or takerData.Run then
		return false, "both players must be here, outside an expedition"
	end
	local problem = SwapLedger.offerProblem(giverData, giverSide.uids, giverSide.gold)
		or SwapLedger.offerProblem(takerData, takerSide.uids, takerSide.gold)
	if problem then
		return false, problem
	end
	local offerA = SwapLedger.snapshot(giverData, giverSide.uids, giverSide.gold)
	local offerB = SwapLedger.snapshot(takerData, takerSide.uids, takerSide.gold)
	local now = os.time()
	giverData.Trades.Open[`swap:{id}`] = true
	takerData.Trades.Open[`swap:{id}`] = true
	if not SwapLedger.open(store, id, giver.UserId, taker.UserId, offerA, offerB, now, gift) then
		giverData.Trades.Open[`swap:{id}`] = nil
		takerData.Trades.Open[`swap:{id}`] = nil
		return false, "try again"
	end
	local escrowed = SwapLedger.escrow(store, giverData, giver.UserId, id)
		and SwapLedger.escrow(store, takerData, taker.UserId, id)
	-- both profiles durably hold the escrow (and the open id) before the commit
	local key = `swap:{id}:escrow`
	local saved = escrowed
		and DataService:SaveAndWait(giver, DirectTradeService.SaveTimeout, function(stored: any)
			return stored.Trades.Applied[key] == true
		end)
		and DataService:SaveAndWait(taker, DirectTradeService.SaveTimeout, function(stored: any)
			return stored.Trades.Applied[key] == true
		end)
	if not saved then
		SwapLedger.cancel(store, id)
		settle(giver, id)
		settle(taker, id)
		return false, "the offer changed or couldn't be saved; nothing moved"
	end
	if not SwapLedger.commit(store, id) then
		settle(giver, id)
		settle(taker, id)
		return false, "nothing moved"
	end
	settle(giver, id)
	settle(taker, id)
	DataService:SaveNow(giver)
	DataService:SaveNow(taker)
	local giveValue, takeValue = giverSide.gold, takerSide.gold
	for _, item in offerA.items do
		giveValue += value(item)
	end
	for _, item in offerB.items do
		takeValue += value(item)
	end
	Analytics.event(giver, if gift then "Gift" else "DirectTrade", giveValue, { other = takeValue })
	if TradeRules.collusionFlag(giveValue, takeValue) then
		-- GC.F.11: telemetry only, never an automatic punishment
		Analytics.event(giver, "TradeImbalanceFlag", giveValue, { other = takeValue })
	end
	if SocialService then
		SocialService:RecordMet(giver, taker, if gift then "Gift" else "Trade")
	end
	if not gift then
		for _, side in { giver, taker } do
			RaidService:CountStat(side, "Trades") -- M9.9
			if ProgressExtrasService then
				ProgressExtrasService:AddReputation(side, "Exchange", Factions.Gain.Trade)
			end
		end
	end
	return true, nil
end

local function onOpen(player: Player, targetId: unknown)
	if typeof(targetId) ~= "number" or targetId ~= targetId or not canRequest(player) or not enabled() then
		return
	end
	local target = Players:GetPlayerByUserId(targetId :: number)
	if not target or target == player or sessionOf[player] or sessionOf[target] then
		return
	end
	if SocialService and not SocialService:Allows(player, target, "Trades") then
		Notify:FireClient(
			player,
			Text.format("DirectTrade.IsntTakingTradeRequests", { DisplayName = target.DisplayName }),
			"bad"
		)
		return
	end
	-- answering someone who already asked you opens the trade at once
	local mine = requests[player]
	if mine and mine[target] and mine[target] > os.clock() then
		mine[target] = nil
		local id = HttpService:GenerateGUID(false)
		local session: Session = {
			id = id,
			a = { player = target, uids = {}, gold = 0, changedAt = 0 },
			b = { player = player, uids = {}, gold = 0, changedAt = 0 },
			rev = 1,
			accepted = true,
			busy = false,
		}
		sessions[id] = session
		sessionOf[player], sessionOf[target] = id, id
		push(session)
		return
	end
	-- 0.48 WP10 PX07-35: repeated or declined requests wait (Social048)
	if SocialSafetyService and not SocialSafetyService:Ask(player, target, "Trade") then
		return
	end
	requests[target] = requests[target] or {}
	requests[target][player] = os.clock() + DirectTradeService.RequestSeconds
	Net.get("TradeRequest"):FireClient(target, player.UserId, player.DisplayName)
	Notify:FireClient(
		player,
		Text.format("DirectTrade.TradeRequestSentTo", { DisplayName = target.DisplayName }),
		"info"
	)
end

local function onRespond(player: Player, fromId: unknown, accept: unknown)
	if typeof(fromId) ~= "number" or typeof(accept) ~= "boolean" or not canRequest(player) or not enabled() then
		return
	end
	local from = Players:GetPlayerByUserId(fromId :: number)
	if not from then
		return
	end
	if accept then
		onOpen(player, fromId)
	elseif requests[player] then
		requests[player][from] = nil
		if SocialSafetyService then
			SocialSafetyService:Declined(from, player, "Trade")
		end
		Notify:FireClient(
			from,
			Text.format("DirectTrade.DeclinedTheTrade", { DisplayName = player.DisplayName }),
			"info"
		)
	end
end

local function onSet(player: Player, sessionId: unknown, uids: unknown, gold: unknown)
	if typeof(sessionId) ~= "string" or typeof(uids) ~= "table" or typeof(gold) ~= "number" then
		return
	end
	if gold ~= gold or gold < 0 or gold > 1e9 or gold % 1 ~= 0 or not canRequest(player) or not enabled() then
		return
	end
	local session = sessions[sessionId :: string]
	local me = session and sideOf(session, player)
	if not session or not me or session.busy then
		return
	end
	local list: { string } = {}
	for i, uid in uids :: { any } do
		if typeof(i) ~= "number" or typeof(uid) ~= "string" or #uid > 64 or i > SwapLedger.MaxItems then
			return
		end
		table.insert(list, uid)
	end
	local problem = SwapLedger.offerProblem(DataService:GetData(player), list, gold :: number)
	if problem then
		Notify:FireClient(player, Text.format("DirectTrade.CantOfferThat", { problem = problem }), "bad")
		return
	end
	me.uids, me.gold, me.changedAt = list, gold :: number, os.clock()
	session.rev += 1
	session.a.confirmed, session.b.confirmed = nil, nil
	push(session)
end

local function onConfirm(player: Player, sessionId: unknown, rev: unknown)
	if typeof(sessionId) ~= "string" or typeof(rev) ~= "number" or not canRequest(player) or not enabled() then
		return
	end
	local session = sessions[sessionId :: string]
	local me = session and sideOf(session, player)
	if not session or not me or session.busy then
		return
	end
	if rev ~= session.rev then
		push(session) -- the offer changed: look again
		return
	end
	me.confirmed = session.rev
	if session.a.confirmed ~= session.rev or session.b.confirmed ~= session.rev then
		push(session)
		return
	end
	session.busy = true
	local ok, reason = execute(session.id, session.a.player, session.b.player, session.a, session.b, false)
	session.busy = false
	if ok then
		close(session, "Trade complete.")
	else
		session.rev += 1
		session.a.confirmed, session.b.confirmed = nil, nil
		Notify:FireClient(session.a.player, Text.format("DirectTrade.TradeFailed", { reason = reason }), "bad")
		Notify:FireClient(session.b.player, Text.format("DirectTrade.TradeFailed", { reason = reason }), "bad")
		push(session)
	end
end

local function onClose(player: Player, sessionId: unknown)
	if typeof(sessionId) ~= "string" or not canRequest(player) then
		return
	end
	local session = sessions[sessionId :: string]
	if session and sideOf(session, player) and not session.busy then
		close(session, `{player.DisplayName} cancelled the trade. Nothing moved.`)
	end
end

local function onGift(player: Player, targetId: unknown, uid: unknown)
	if typeof(targetId) ~= "number" or typeof(uid) ~= "string" or #uid > 64 then
		return
	end
	if not canRequest(player) or not enabled() then
		return
	end
	local target = Players:GetPlayerByUserId(targetId :: number)
	local data = DataService:GetData(player)
	if not target or target == player or not data or data.Run then
		return
	end
	local item
	for _, stashed in data.Stash do
		if stashed.uid == uid then
			item = stashed
		end
	end
	if not item then
		return
	end
	local problem = TradeRules.giftProblem(data.Level or 1, data.Trades.Gifts, os.time(), item, value(item))
	if problem then
		Notify:FireClient(player, Text.format("DirectTrade.CantGiftThat", { problem = problem }), "bad")
		return
	end
	if SocialService and not SocialService:Allows(player, target, "Trades") then
		Notify:FireClient(
			player,
			Text.format("DirectTrade.IsntTakingGiftsFrom", { DisplayName = target.DisplayName }),
			"bad"
		)
		return
	end
	local giftId = HttpService:GenerateGUID(false)
	gifts[giftId] =
		{ from = player, to = target, uid = uid :: string, expires = os.clock() + DirectTradeService.GiftSeconds }
	GiftRemote:FireClient(target, {
		giftId = giftId,
		from = player.DisplayName,
		item = { id = item.id, tier = item.tier, c = item.c, rarity = ItemRules.rarityOf(item) },
		value = value(item),
	})
	Notify:FireClient(player, Text.format("DirectTrade.GiftOfferedTo", { DisplayName = target.DisplayName }), "info")
end

local function onGiftRespond(player: Player, giftId: unknown, accept: unknown)
	if typeof(giftId) ~= "string" or typeof(accept) ~= "boolean" or not canRequest(player) or not enabled() then
		return
	end
	local gift = gifts[giftId :: string]
	if not gift or gift.to ~= player then
		return
	end
	gifts[giftId :: string] = nil
	if not accept or os.clock() > gift.expires or not gift.from.Parent then
		Notify:FireClient(
			gift.from,
			Text.format("DirectTrade.DidntTakeTheGift", { DisplayName = player.DisplayName }),
			"info"
		)
		return
	end
	local fromData = DataService:GetData(gift.from)
	-- the limits are checked again at the moment it moves
	local item
	for _, stashed in fromData and fromData.Stash or {} do
		if stashed.uid == gift.uid then
			item = stashed
		end
	end
	if not item or TradeRules.giftProblem(fromData.Level or 1, fromData.Trades.Gifts, os.time(), item, value(item)) then
		Notify:FireClient(player, Text.get("DirectTrade.ThatGiftIsNo"), "bad")
		return
	end
	local ok, reason = execute(
		HttpService:GenerateGUID(false),
		gift.from,
		player,
		{ player = gift.from, uids = { gift.uid }, gold = 0, changedAt = 0 },
		{ player = player, uids = {}, gold = 0, changedAt = 0 },
		true
	)
	if ok then
		TradeRules.countGift(fromData.Trades.Gifts, os.time())
		Notify:FireClient(
			gift.from,
			Text.format("DirectTrade.AcceptedYourGift", { DisplayName = player.DisplayName }),
			"good"
		)
		Notify:FireClient(player, Text.get("DirectTrade.GiftReceivedItsIn"), "good")
	else
		Notify:FireClient(player, Text.format("DirectTrade.TheGiftFailed", { reason = reason }), "bad")
	end
end

function DirectTradeService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	SocialService = registry.SocialService
	SocialSafetyService = registry.SocialSafetyService
	RaidService = registry.RaidService
	ProgressExtrasService = registry.ProgressExtrasService
	store = if RunService:IsStudio()
		then TradeLedger.memoryStore() :: any
		else {
			update = function(key, fn)
				local result
				local ok = pcall(function()
					result = DataStoreService:GetDataStore("Trades_v1"):UpdateAsync(key, fn)
				end)
				return if ok then result else nil
			end,
		}
end

-- Test hook: the ledger store this service uses.
function DirectTradeService:Store(): SwapLedger.Store
	return store
end

function DirectTradeService:Start()
	Net.get("RequestTradeOpen").OnServerEvent:Connect(onOpen)
	Net.get("RequestTradeRespond").OnServerEvent:Connect(onRespond)
	Net.get("RequestTradeSet").OnServerEvent:Connect(onSet)
	Net.get("RequestTradeConfirm").OnServerEvent:Connect(onConfirm)
	Net.get("RequestTradeClose").OnServerEvent:Connect(onClose)
	Net.get("RequestGift").OnServerEvent:Connect(onGift)
	Net.get("RequestGiftRespond").OnServerEvent:Connect(onGiftRespond)
	-- finish anything a crash or a disconnect left half-done
	DataService:OnLoaded(function(player: Player, data: any)
		for key: string in table.clone(data.Trades.Open) :: any do
			if string.sub(key, 1, 5) == "swap:" then
				local id = string.sub(key, 6)
				if SwapLedger.sync(store, data, player.UserId, id, os.time()) then
					data.Trades.Open[key] = nil
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local id = sessionOf[player]
		local session = id and sessions[id]
		if session and not session.busy then
			close(session, `{player.DisplayName} left. Nothing moved.`)
		end
		requests[player] = nil
	end)
end

return DirectTradeService
