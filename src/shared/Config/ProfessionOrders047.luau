--!strict
-- 0.47 G commissions (OB-F-51; docs/audits/0.47/G/COMMISSIONS.md): the
-- profession rank rewards 3 and 4 of the seven built tracks (bible F04
-- Profession_Tracks_8 rank_rewards: rank 3 "advanced public service", rank 4
-- "specialist commission"; fishing stays retired, FA-0.47-09).
-- Pure rules: Shared/Util/ProfessionOrders. Owner of the action: the Map
-- service ProfessionOrderService, at any built site service desk
-- (ServiceDeskService, GDE.Site.<district>.2 service gallery, or its keeper
-- on duty). Shown in the menu's Professions tab. Flag Professions047.
--
--   kind "service"     rank >= 3, an advanced public order of the track's own
--                      goods, once per UTC day (receipt Kind ProfessionService)
--   kind "commission"  rank >= 4, a specialist commission with a stricter
--                      proof, once per UTC week (receipt Kind ProfessionCommission)
--
-- Facts (what the desk verifies; ProfessionOrders.matches / receiptCount):
--   gathered   bag items a gather node / work source gives (Gathering047.LiveItems)
--   brewed     bag consumables that are a Cauldron recipe's output and that no
--              shop or caravan sells (bought goods are not a brew)
--   runestone  bag runestones (kind Runestone)
--   restored   a bag item whose own UID has a committed restoration receipt
--              (Restoration047 profile receipt <key>:<uid>:<D|W>)
--   harvest    bag items a Gardening047 profile yields
--   discovery  committed discovery:<secret> receipts in the current cycle
--   research   committed research:<id> receipts in the current cycle
-- Item facts are TAKEN from the bag in the order's receipt claim (each UID
-- once); receipt facts are only read. Unbound, identified items only.
--
-- Rewards are gold, regional standing (service) and profession xp
-- (commission, through ProfessionService:Credit: action key = the receipt,
-- the daily cap per target applies). Never an item, stat or spell: no combat
-- power (bible no_combat_power).
-- [DEFAULT] (0.47 autonomous design): every order below (names, counts,
-- tiers, qualities, gold 90 / 450, standing 1, xp 60, the day / week cycles).

export type Order = {
	id: string,
	track: string, -- Config/Professions047 track key
	kind: string, -- "service" | "commission"
	rank: number,
	fact: string,
	count: number,
	minTier: number?, -- item tier (research: minHouseTier) at least
	quality: { string }?, -- condition codes accepted (gathered)
	grade: string?, -- restored: the condition the item must have now
	gold: number,
	reputation: number, -- regional standing of the desk's region
	xp: number, -- profession xp of the track (commission)
	source: string, -- Config/Professions047.Sources key the xp is credited as
}

local orders: { Order } = {
	{
		id = "Prof047.Herbalism.Service",
		track = "Herbalism",
		kind = "service",
		rank = 3,
		fact = "gathered",
		count = 3,
		gold = 90,
		reputation = 1,
		xp = 0,
		source = "Gather",
	},
	{
		id = "Prof047.Herbalism.Commission",
		track = "Herbalism",
		kind = "commission",
		rank = 4,
		fact = "gathered",
		count = 1,
		minTier = 3,
		quality = { "P" },
		gold = 450,
		reputation = 0,
		xp = 60,
		source = "Gather",
	},
	{
		id = "Prof047.Alchemy.Service",
		track = "Alchemy",
		kind = "service",
		rank = 3,
		fact = "brewed",
		count = 2,
		gold = 90,
		reputation = 1,
		xp = 0,
		source = "Potion",
	},
	{
		id = "Prof047.Alchemy.Commission",
		track = "Alchemy",
		kind = "commission",
		rank = 4,
		fact = "brewed",
		count = 1,
		minTier = 3,
		gold = 450,
		reputation = 0,
		xp = 60,
		source = "Potion",
	},
	{
		id = "Prof047.Runecrafting.Service",
		track = "Runecrafting",
		kind = "service",
		rank = 3,
		fact = "runestone",
		count = 1,
		gold = 90,
		reputation = 1,
		xp = 0,
		source = "Rune",
	},
	{
		id = "Prof047.Runecrafting.Commission",
		track = "Runecrafting",
		kind = "commission",
		rank = 4,
		fact = "runestone",
		count = 1,
		minTier = 3,
		gold = 450,
		reputation = 0,
		xp = 60,
		source = "Rune",
	},
	{
		id = "Prof047.Restoration.Service",
		track = "Restoration",
		kind = "service",
		rank = 3,
		fact = "restored",
		count = 1,
		gold = 90,
		reputation = 1,
		xp = 0,
		source = "Restore",
	},
	{
		id = "Prof047.Restoration.Commission",
		track = "Restoration",
		kind = "commission",
		rank = 4,
		fact = "restored",
		count = 1,
		minTier = 3,
		grade = "F",
		gold = 450,
		reputation = 0,
		xp = 60,
		source = "Restore",
	},
	{
		id = "Prof047.Archaeology.Service",
		track = "Archaeology",
		kind = "service",
		rank = 3,
		fact = "discovery",
		count = 1,
		gold = 90,
		reputation = 1,
		xp = 0,
		source = "Secret",
	},
	{
		id = "Prof047.Archaeology.Commission",
		track = "Archaeology",
		kind = "commission",
		rank = 4,
		fact = "discovery",
		count = 2,
		gold = 450,
		reputation = 0,
		xp = 60,
		source = "Secret",
	},
	{
		id = "Prof047.Gardening.Service",
		track = "Gardening",
		kind = "service",
		rank = 3,
		fact = "harvest",
		count = 3,
		gold = 90,
		reputation = 1,
		xp = 0,
		source = "Garden",
	},
	{
		id = "Prof047.Gardening.Commission",
		track = "Gardening",
		kind = "commission",
		rank = 4,
		fact = "harvest",
		count = 2,
		minTier = 3,
		gold = 450,
		reputation = 0,
		xp = 60,
		source = "Garden",
	},
	{
		id = "Prof047.ArcaneScholarship.Service",
		track = "ArcaneScholarship",
		kind = "service",
		rank = 3,
		fact = "research",
		count = 1,
		gold = 90,
		reputation = 1,
		xp = 0,
		source = "Research",
	},
	{
		id = "Prof047.ArcaneScholarship.Commission",
		track = "ArcaneScholarship",
		kind = "commission",
		rank = 4,
		fact = "research",
		count = 1,
		minTier = 3,
		gold = 450,
		reputation = 0,
		xp = 60,
		source = "Research",
	},
}

local Facts = table.freeze({
	gathered = "item",
	brewed = "item",
	runestone = "item",
	restored = "item",
	harvest = "item",
	discovery = "receipt",
	research = "receipt",
})
local Kinds = table.freeze({
	service = table.freeze({ rank = 3, cycle = 86400, receiptKind = "ProfessionService" }),
	commission = table.freeze({ rank = 4, cycle = 7 * 86400, receiptKind = "ProfessionCommission" }),
})

local byId: { [string]: Order } = {}
local byTrack: { [string]: { [string]: Order } } = {}
for _, order in orders do
	assert(byId[order.id] == nil, `Duplicate profession order {order.id}`)
	assert(Facts[order.fact] ~= nil, `{order.id}: unknown fact {order.fact}`)
	local kind = (Kinds :: any)[order.kind]
	assert(kind ~= nil and order.rank == kind.rank, `{order.id}: kind / rank`)
	if order.quality then
		table.freeze(order.quality)
	end
	byId[order.id] = table.freeze(order)
	byTrack[order.track] = byTrack[order.track] or {}
	assert(byTrack[order.track][order.kind] == nil, `{order.id}: one {order.kind} per track`)
	byTrack[order.track][order.kind] = order
end
for _, map in byTrack do
	table.freeze(map)
end

-- FA-0.47-16 (founder, OB-G-69): the repeatable half of the Resonator Chip's
-- bible source ("salvage decommissioned lock component after verified repair").
-- At its own site desk (GDE.Site.A.D08.2), each restoration service of the
-- district's profile committed this UTC week (receipt <profile.receipt>:...)
-- pays ONE chip, at most perWeek a week (one receipt per weekly slot,
-- acqwork:<source>:<week>.<slot>). No rank gate (the bible names none); the
-- once-per-character quest chip (OB-F-50) is separate. Quantities of the
-- consumers stay as authored (ThunderRelay 2, research 024 / 072 6, sink 1).
-- [DEFAULT] (0.47 autonomous design): perWeek 3. The consumers need 14 chips
-- (2 + 6 + 6); the quest gives 1, the other 13 take 5 UTC weeks at 3 verified
-- A.D08 restorations a week (docs/audits/0.47/G/COMMISSIONS.md).
export type Salvage = {
	id: string,
	source: string, -- Config/AcquisitionSources id (the bible source it binds)
	item: string,
	site: string, -- the only desk that serves it
	profile: string, -- Config/Restoration047 profile whose receipts are the repair proof
	perWeek: number,
}
local salvage: { Salvage } = {
	{
		id = "Prof047.Salvage.HorizonLock",
		source = "GDE.SpecialSource.GdeItemHorizonlockresonatorchip",
		item = "GDE.Item.HorizonLockResonatorChip",
		site = "GDE.Site.A.D08.2",
		profile = "GDE.Restore.A.D08",
		perWeek = 3,
	},
}
local salvageById: { [string]: Salvage } = {}
for _, entry in salvage do
	assert(byId[entry.id] == nil and salvageById[entry.id] == nil, `Duplicate order {entry.id}`)
	salvageById[entry.id] = table.freeze(entry)
end

return table.freeze({
	Flag = "Professions047",
	Salvage = table.freeze(salvage),
	SalvageById = table.freeze(salvageById),
	SalvageWeek = 7 * 86400,
	List = table.freeze(orders),
	ById = table.freeze(byId),
	ByTrack = table.freeze(byTrack), -- track key -> { service = Order, commission = Order }
	Facts = Facts, -- fact -> "item" (taken from the bag) | "receipt" (read)
	Kinds = Kinds,
	ReceiptPrefix = "proforder",
})
