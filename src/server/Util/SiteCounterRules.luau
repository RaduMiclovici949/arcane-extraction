--!strict
-- 0.47 E closure (OB-E-20): pure rules of the authored site counters
-- (Config/SiteCounters047). No engine calls; unit-tested in
-- tests/SquadSite047E.spec.luau. SiteCounterService runs them.
-- RequestSiteCounterBuy(counterId, index) is checked in the order
--   types -> range (parse) -> rate limit (service) -> state -> rules (refusal)
-- and settles atomically (the service: TrySpendGold, then CreateIntoBag,
-- refund on failure).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Counters = require(ReplicatedStorage.Shared.Config.SiteCounters047)

local SiteCounterRules = {}

-- What the service knows when it checks a purchase (one per request).
export type State = {
	enabled: boolean, -- FieldKit047 on
	alive: boolean,
	inRun: boolean,
	police: boolean,
	built: boolean, -- the counter stands in this map (its site is built)
	inReach: boolean, -- near the counter, or its keeper on duty
	freeSlots: number,
	slots: number, -- bag slots the item needs
	gold: number, -- banked gold
}

-- Types + range. Returns the counter and the offer index, or nil (the
-- request is dropped silently: a well-behaved client never sends it).
function SiteCounterRules.parse(counterId: unknown, index: unknown): (Counters.Counter?, number?)
	if typeof(counterId) ~= "string" or typeof(index) ~= "number" then
		return nil, nil
	end
	local id = counterId :: string
	local i = index :: number
	if #id > 80 or i ~= i or i ~= math.floor(i) or i < 1 or i > Counters.MaxStock then
		return nil, nil
	end
	local counter = Counters.ById[id]
	if not counter then
		return nil, nil
	end
	return counter, i
end

-- State -> rules. Nil = the purchase may go ahead; else a Strings key.
function SiteCounterRules.refusal(counter: Counters.Counter, index: number, s: State): string?
	-- state
	if not s.enabled or not s.built then
		return "SiteCounter.Closed"
	end
	if not s.alive or not s.inRun then
		return "SiteCounter.NotNow"
	end
	if s.police then
		return "SiteCounter.NotForTheWatch"
	end
	if not s.inReach then
		return "SiteCounter.TooFar"
	end
	-- rules
	local offer = counter.stock[index]
	if not offer then
		return "SiteCounter.NoSuchOffer"
	end
	if s.freeSlots < s.slots then
		return "SiteCounter.BagFull"
	end
	if s.gold < offer.price then
		return "SiteCounter.NotEnoughGold"
	end
	return nil
end

-- May a counter stand here? Only at its own authored site room (no
-- substitute site): the room must exist in Config/Exploration047.
function SiteCounterRules.room(counter: Counters.Counter, site: any): any?
	if not site or site.id ~= counter.site then
		return nil
	end
	for _, room in site.rooms or {} do
		if room.id == counter.room then
			return room
		end
	end
	return nil
end

-- Which counter (if any) a built anchor id opens: "<site>.work".
function SiteCounterRules.counterForAnchor(anchorId: string): Counters.Counter?
	local site = string.match(anchorId, "^(.+)%.work$")
	return if site then Counters.BySite[site] else nil
end

return SiteCounterRules
