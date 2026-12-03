--!strict
-- Player trading rules (0.46 WP16). Pure, unit-tested.
--   M6.G2    listing slots: 3 free + 1 at wizard levels 20/40/60/80 + paid
--            Market slots, never above 10 (no fee exemption)
--   GC.F.8   gifts: giver level 5+, at most 3 per UTC day, appraised value
--            <= 500 gold, never bound / locked / ordinary loot / paid items
--   FD42.55  privacy: "Everyone" | "Friends" | "Nobody"
--   GC.F.11  scam warnings (lopsided offers, a just-changed offer, nothing
--            in return, a stranger) and a collusion flag for telemetry only
--            (heuristics never punish automatically)

local ItemRules = require(game:GetService("ReplicatedStorage").Shared.Util.ItemRules)

local TradeRules = {}

TradeRules.FreeListings = 3
TradeRules.LevelListings = table.freeze({ 20, 40, 60, 80 })
TradeRules.MaxListings = 10
TradeRules.GiftMinLevel = 5
TradeRules.GiftsPerDay = 3
TradeRules.GiftMaxValue = 500
TradeRules.ChangedWarnSeconds = 5
TradeRules.LopsidedRatio = 3
TradeRules.CollusionRatio = 5
TradeRules.CollusionMinValue = 1000
TradeRules.Privacy = table.freeze({ Everyone = true, Friends = true, Nobody = true })
TradeRules.PrivacyKeys = table.freeze({ Invites = true, Trades = true, Duels = true, Inspect = true, Emotes = true })

function TradeRules.listingSlots(level: number, paidSlots: number): number
	local slots = TradeRules.FreeListings
	for _, at in TradeRules.LevelListings do
		if level >= at then
			slots += 1
		end
	end
	return math.min(TradeRules.MaxListings, slots + math.max(0, paidSlots))
end

-- Appraised value of an item for gifts and warnings (merchant value, or the
-- template's gold value for items merchants don't buy).
function TradeRules.value(item: any, shopPrice: number?): number
	local sell = ItemRules.sellPrice(item) or 0
	return math.max(sell, shopPrice or 0)
end

function TradeRules.day(now: number): number
	return math.floor(now / 86400)
end

-- Why `item` can't be gifted now (nil = it can). gifts = save.Trades.Gifts.
function TradeRules.giftProblem(
	level: number,
	gifts: { Day: number, Count: number },
	now: number,
	item: any,
	value: number
): string?
	if level < TradeRules.GiftMinLevel then
		return `gifts unlock at wizard level {TradeRules.GiftMinLevel}`
	end
	local count = if gifts.Day == TradeRules.day(now) then gifts.Count else 0
	if count >= TradeRules.GiftsPerDay then
		return `at most {TradeRules.GiftsPerDay} gifts a day`
	end
	if item.paid then
		return "items bought with Robux can't be gifted"
	end
	local blocked = ItemRules.tradeBlockReason(item)
	if blocked then
		return blocked
	end
	if value > TradeRules.GiftMaxValue then
		return `gifts are limited to items worth {TradeRules.GiftMaxValue} gold or less`
	end
	return nil
end

function TradeRules.countGift(gifts: { Day: number, Count: number }, now: number)
	local today = TradeRules.day(now)
	if gifts.Day ~= today then
		gifts.Day = today
		gifts.Count = 0
	end
	gifts.Count += 1
end

function TradeRules.allows(setting: string?, isFriend: boolean): boolean
	if setting == "Nobody" then
		return false
	elseif setting == "Friends" then
		return isFriend
	end
	return true
end

-- Warnings shown to the player who gives `give` and receives `get` (gold
-- values). changedAgo = seconds since the OTHER side last changed its offer.
function TradeRules.warnings(give: number, get: number, changedAgo: number?, isFriend: boolean): { string }
	local out = {}
	if give > 0 and get == 0 then
		table.insert(out, "They are offering nothing in return.")
	elseif give > 0 and get > 0 and give >= get * TradeRules.LopsidedRatio then
		table.insert(out, `You give about {give} gold of value for about {get}.`)
	end
	if changedAgo and changedAgo < TradeRules.ChangedWarnSeconds then
		table.insert(out, "They just changed their offer. Check it again before confirming.")
	end
	if not isFriend then
		table.insert(out, "Trades are final. Never accept promises of later payment or trades outside the game.")
	end
	return out
end

-- Telemetry only: a strongly one-sided transfer of real value.
function TradeRules.collusionFlag(valueA: number, valueB: number): boolean
	local high, low = math.max(valueA, valueB), math.min(valueA, valueB)
	return high >= TradeRules.CollusionMinValue and high >= math.max(1, low) * TradeRules.CollusionRatio
end

return TradeRules
