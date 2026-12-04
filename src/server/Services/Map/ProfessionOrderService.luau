--!strict
-- 0.47 G commissions (OB-F-51; docs/audits/0.47/G/COMMISSIONS.md): the
-- profession rank 3 "advanced public service" and rank 4 "specialist
-- commission" of each built track (Config/ProfessionOrders047, pure rules
-- Shared/Util/ProfessionOrders). Flag Professions047.
--
-- Where: any built site service desk (ServiceDeskService:SiteInReach, the
-- GDE.Site.<district>.2 service gallery desk or its keeper on duty): a legal,
-- non-combat public intake. It is not a crafting, research, garden or
-- restoration station (FA-0.47-11): it only takes proof of work done
-- elsewhere and pays for it.
--
--   RequestProfessionOrder(orderId): types -> range (ProfessionOrders.parse)
--   -> rate limit -> state (flag, alive, run, not the Watch, desk in reach,
--   not done this cycle) -> rules (rank of the track, the fact) -> ONE
--   ReceiptService:Claim proforder:<orderId>:<cycle> (Kind ProfessionService /
--   ProfessionCommission): the proof items leave the bag (each UID once), the
--   gold and the desk region's standing are paid in that step. After the
--   commit, a commission credits its profession xp (ProfessionService:Credit,
--   action key = the receipt key, daily cap per target).
-- FA-0.47-16 (OB-G-69): the same remote also serves the repeatable salvage
-- commission (Config/ProfessionOrders047.Salvage): at ITS site desk only, one
-- Resonator Chip per A.D08 restoration committed this week (the repair
-- proof), at most perWeek a week; ONE receipt per weekly slot
-- (acqwork:<source>:<week>.<slot>) creates the chip and delivers it
-- (InventoryService:Deliver: stash or recovery inbox). No rank gate.
-- Nothing is saved here (receipts: ReceiptService; xp: ProfessionService).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Orders = require(Shared.Config.ProfessionOrders047)
local Professions = require(Shared.Config.Professions047)
local Items = require(Shared.Config.Items)
local Exploration = require(Shared.Config.Exploration047)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local ProfessionOrders = require(Shared.Util.ProfessionOrders)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Clock = require(Util.Clock)
local RateLimit = require(Util.RateLimit)
local FactionCredit = require(Util.FactionCredit)
local ServiceDeskRules = require(Util.ServiceDeskRules)

local ProfessionOrderService = {}

local RaidService: any
local DataService: any
local InventoryService: any
local ReceiptService: any
local ProfessionService: any
local ProgressExtrasService: any
local ServiceDeskService: any

local Notify = Net.get("Notify")
local canAct = RateLimit.new(0.5)

local function enabled(): boolean
	return FeatureFlags.isEnabled(Orders.Flag)
end

local function tell(player: Player, key: string, args: { [string]: any }?, tone: string)
	Notify:FireClient(player, if args then Text.format(key, args) else Text.get(key), tone)
end

local function baseState(player: Player): (boolean, boolean, boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0, RaidService:IsInRun(player), RaidService:IsPolice(player)
end

local function title(order: Orders.Order): string
	return Text.get(`ProfessionOrder.{order.id}`)
end

-- The shared state step (flag, alive, run, not the Watch, a desk in reach).
local function stateRefusal(player: Player, siteId: string?): string?
	local alive, inRun, police = baseState(player)
	return ServiceDeskRules.refusal({
		enabled = enabled() and ProfessionService ~= nil and ProfessionService:Enabled(),
		alive = alive,
		inRun = inRun,
		police = police,
		inReach = siteId ~= nil,
		doneToday = false,
	})
end

-- FA-0.47-16: one salvage chip for the next verified repair of this week.
local function salvage(player: Player, entry: Orders.Salvage): string
	local siteId = if ServiceDeskService then ServiceDeskService:SiteInReach(player) else nil
	local reason = stateRefusal(player, siteId)
	if reason then
		tell(player, reason, nil, "info")
		return reason
	end
	local now = Clock.now()
	local data = DataService:GetData(player)
	local function has(receiptKey: string): boolean
		return ReceiptService:Has(player, receiptKey)
	end
	local slot, why = ProfessionOrders.salvageSlot(entry, siteId, has, data and data.Receipts, now)
	if not slot then
		tell(player, why :: string, { n = entry.perWeek }, "bad")
		return why :: string
	end
	local key, kind = ProfessionOrders.salvageKey(entry, now, slot)
	local where = "Failed"
	local outcome = ReceiptService:Claim(player, key, kind, function()
		local item = InventoryService:CreateItem(entry.item, false)
		assert(item, `salvage item {entry.item} has no template`)
		where = InventoryService:Deliver(player, item, entry.source)
		assert(where ~= "Failed", "salvage item not delivered")
	end)
	if outcome ~= "committed" then
		tell(
			player,
			if outcome == "duplicate" then "ProfessionOrder.Duplicate" else "ProfessionOrder.CouldNotSave",
			nil,
			"bad"
		)
		return outcome
	end
	local template = (Items :: any)[entry.item]
	tell(player, if where == "Recovery" then "ProfessionOrder.SalvageDoneInbox" else "ProfessionOrder.SalvageDone", {
		item = if template then template.displayName else entry.item,
		slot = slot,
		n = entry.perWeek,
	}, "good")
	ProfessionService:Push(player)
	return outcome
end

-- Fulfils `orderId` for `player`. Returns the outcome ("committed" or the
-- refusal / claim outcome) so tests and Studio checks can read it.
function ProfessionOrderService:Fulfil(player: Player, orderId: unknown): string
	if not canAct(player) then
		return "invalid"
	end
	local entry = if type(orderId) == "string" and #orderId <= 80 then Orders.SalvageById[orderId] else nil
	if entry then
		return salvage(player, entry)
	end
	local order = ProfessionOrders.parse(orderId)
	if not order then
		return "invalid"
	end
	local now = Clock.now()
	local key = ProfessionOrders.receiptKey(order, now)
	local siteId = if ServiceDeskService then ServiceDeskService:SiteInReach(player) else nil
	local reason = stateRefusal(player, siteId)
	if reason then
		tell(player, reason, nil, "info")
		return reason
	end
	local data = DataService:GetData(player)
	local function has(receiptKey: string): boolean
		return ReceiptService:Has(player, receiptKey)
	end
	local carried = InventoryService:GetCarried(player)
	reason = ProfessionOrders.refusal(order, {
		rank = ProfessionService:Rank(player, order.track),
		done = has(key),
		carried = carried,
		receipts = data and data.Receipts,
		has = has,
		now = now,
	})
	if reason then
		local track = Professions.ByKey[order.track]
		tell(player, reason, { rank = order.rank, track = track.name, order = title(order), n = order.count }, "bad")
		return reason
	end
	local uids = ProfessionOrders.pick(order, carried, has)
	local site = Exploration.SiteById[siteId :: string]
	local outcome = ReceiptService:Claim(player, key, ProfessionOrders.receiptKind(order), function()
		if uids then
			local taken = InventoryService:TakeFromBagUids(player, uids)
			assert(#taken == #uids, "order proof changed")
		end
		assert(DataService:AddGold(player, order.gold), "order gold refused")
		if order.reputation > 0 and ProgressExtrasService and site then
			ProgressExtrasService:AddReputation(player, FactionCredit.regionKey(site.region), order.reputation)
		end
	end)
	if outcome ~= "committed" then
		tell(
			player,
			if outcome == "duplicate" then "ProfessionOrder.Duplicate" else "ProfessionOrder.CouldNotSave",
			nil,
			"bad"
		)
		return outcome
	end
	tell(player, "ProfessionOrder.Done", { order = title(order), gold = order.gold }, "good")
	if order.xp > 0 then
		ProfessionService:Credit(player, order.source, order.id, key, order.xp)
	end
	ProfessionService:Push(player)
	return outcome
end

function ProfessionOrderService:Init(registry)
	RaidService = registry.RaidService
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	ReceiptService = registry.ReceiptService
	ProfessionService = registry.ProfessionService
	ProgressExtrasService = registry.ProgressExtrasService
	ServiceDeskService = registry.ServiceDeskService
end

function ProfessionOrderService:Start()
	if not enabled() then
		return
	end
	Net.get("RequestProfessionOrder").OnServerEvent:Connect(function(player: Player, orderId: unknown)
		ProfessionOrderService:Fulfil(player, orderId)
	end)
end

return ProfessionOrderService
