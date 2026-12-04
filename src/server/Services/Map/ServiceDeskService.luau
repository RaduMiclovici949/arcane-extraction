--!strict
-- 0.47 F professions: the site service desks (flag Professions047;
-- docs/audits/0.47/F/PROFESSIONS.md). One intake desk stands in the service
-- gallery of every public site GDE.Site.<district>.2 that has a material sink
-- (Config/MaterialSinks047) or a restoration service (Config/Restoration047),
-- built when the site is built (its "<site>.work" anchor; no site, no desk, no
-- substitute: FA-0.47-02). The site's NPC takes the same work in person while
-- on duty. Lawful public intake: Ghosts and Red players may use it; the Watch
-- does not.
--   * RequestMaterialSink(sinkId): types -> range (ServiceDeskRules.parse) ->
--     rate limit -> state (flag, alive, run, not the Watch, reach, not done this
--     cycle) -> items (ServiceDeskRules.pick) -> ReceiptService:Claim
--     sink:<id>:<day> (Kind MaterialSink): the bag items are taken in that step
--     (each UID is gone) + regional reputation (ProgressExtrasService). Then
--     the bible xp (ProfessionService, Restoration track). FA-0.47-06: boss
--     rows sink boss materials at their boss's district.
--   * RequestRestore(profileId, uid): the carried eligible item advances ONE
--     condition grade, same UID (RestorationRules), for the input items + the
--     fee (banked gold) in one receipt <profile.receipt>:<uid>:<grade>.
--   * SearchCache (LootService, OB-F-28): the restoration cache overlays on
--     their counted socket (Config/Restoration047.Caches).
-- Nothing else is saved here (receipts: ReceiptService; counts: ProfessionService).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Professions = require(Shared.Config.Professions047)
local Sinks = require(Shared.Config.MaterialSinks047)
local Restoration = require(Shared.Config.Restoration047)
local Exploration = require(Shared.Config.Exploration047)
local Items = require(Shared.Config.Items)
local MapTags = require(Shared.Util.MapTags)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local ItemRules = require(Shared.Util.ItemRules)
local Identification = require(Shared.Util.Identification)
local RestorationRules = require(Shared.Util.RestorationRules)
local AcquisitionKeys = require(Shared.Util.AcquisitionKeys)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Clock = require(Util.Clock)
local Build = require(Util.Build)
local Prompts = require(Util.Prompts)
local RateLimit = require(Util.RateLimit)
local MovementGuard = require(Util.MovementGuard)
local FactionCredit = require(Util.FactionCredit)
local ServiceDeskRules = require(Util.ServiceDeskRules)
local Roster = require(script.Parent.Parent.Parent.Config.NpcRoster047)

local ServiceDeskService = {}
ServiceDeskService.OptionalDependencies = { "ReservedDropService" }

local RaidService: any
local DataService: any
local InventoryService: any
local ReceiptService: any
local ProfessionService: any
local ProgressExtrasService: any
local ReservedDropService: any

local Notify = Net.get("Notify")
local Stock = Net.get("ServiceDeskStock")
local canAct = RateLimit.new(0.4)

local COLOR = Color3.fromRGB(120, 100, 150)

type Found = { id: string, c: string?, uid: string?, rarity: string, value: number, u: boolean? }

local folder: Folder? = nil
local desks: { [string]: BasePart } = {} -- site id -> desk
local keepers: { [string]: Model } = {} -- site id -> its NPC actor
local keeperPrompted: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local npcSites: { [string]: string } = {} -- npc id -> site id

for _, sink in Sinks.List do
	npcSites[sink.npc] = sink.site
end

local function enabled(): boolean
	return FeatureFlags.isEnabled(Professions.Flag)
end

local function tell(player: Player, key: string, args: { [string]: any }?, tone: string)
	Notify:FireClient(player, if args then Text.format(key, args) else Text.get(key), tone)
end

local function itemName(id: string): string
	local template = (Items :: any)[id]
	return if template then template.displayName else id
end

local function siteName(siteId: string): string
	local site = Exploration.SiteById[siteId]
	return if site then site.name else siteId
end

local function keeperOf(siteId: string): string?
	local list = Sinks.BySite[siteId]
	return if list and list[1] then list[1].npc else nil
end

local function inReach(player: Player, siteId: string): boolean
	local desk = desks[siteId]
	if desk and desk:IsDescendantOf(workspace) and MovementGuard.withinRange(player, desk.Position, Sinks.Reach) then
		return true
	end
	local actor = keepers[siteId]
	local root = actor
		and actor:IsDescendantOf(workspace)
		and actor:GetAttribute("Activity") ~= "rest"
		and actor.PrimaryPart
	return root ~= nil and root ~= false and MovementGuard.withinRange(player, (root :: BasePart).Position, Sinks.Reach)
end

local function baseState(player: Player): (boolean, boolean, boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0, RaidService:IsInRun(player), RaidService:IsPolice(player)
end

local function countIn(carried: { any }, templateId: string, except: string?): { string }
	local out: { string } = {}
	for _, item in carried do
		if item.id == templateId and item.uid ~= except and not item.bound and not item.u then
			table.insert(out, item.uid)
		end
	end
	return out
end

-- The desk window of `siteId` for `player`.
local function send(player: Player, siteId: string)
	local carried = InventoryService:GetCarried(player)
	local now = Clock.now()
	local sinks = {}
	local list: { Sinks.Sink } = Sinks.BySite[siteId] or {}
	for _, sink in list do
		table.insert(sinks, {
			id = sink.id,
			item = itemName(sink.item),
			action = sink.action,
			have = ServiceDeskRules.have(sink, carried),
			need = sink.quantity,
			xp = sink.xp,
			reputation = sink.reputation,
			done = ReceiptService:Has(player, ServiceDeskRules.receiptKey(sink.id, now)),
		})
	end
	local restore = {}
	local profile = Restoration.BySite[siteId]
	if profile then
		local gold = DataService:GetGold(player)
		for _, item in carried do
			if Restoration.ByItem[item.id] == profile then
				local inputs = countIn(carried, profile.input, item.uid)
				local why = RestorationRules.refusal(profile, item, { inputs = #inputs, gold = gold })
				table.insert(restore, {
					uid = item.uid,
					item = Identification.grantName(item.id),
					condition = item.c or "F",
					next = RestorationRules.nextGrade(item),
					fee = RestorationRules.fee(profile, item),
					input = itemName(profile.input),
					inputNeed = profile.inputQty,
					inputHave = #inputs,
					why = if why then Text.get(why) else nil,
				})
			end
		end
	end
	local keeper = keeperOf(siteId)
	local npc = keeper and Roster.ById[keeper]
	Stock:FireClient(player, {
		where = "site",
		site = siteName(siteId),
		keeper = if npc then npc.name else nil,
		sinks = sinks,
		restore = restore,
		profile = if profile then profile.id else nil,
	})
end

function ServiceDeskService:Open(player: Player, siteId: string)
	local alive, inRun, police = baseState(player)
	local reason = ServiceDeskRules.refusal({
		enabled = enabled(),
		alive = alive,
		inRun = inRun,
		police = police,
		inReach = inReach(player, siteId),
		doneToday = false,
	})
	if reason then
		tell(player, reason, nil, "info")
		return
	end
	send(player, siteId)
end

local function onSink(player: Player, sinkId: unknown)
	local sink = ServiceDeskRules.parse(sinkId)
	if not sink or not canAct(player) then
		return
	end
	local now = Clock.now()
	local key = ServiceDeskRules.receiptKey(sink.id, now)
	local alive, inRun, police = baseState(player)
	local reason = ServiceDeskRules.refusal({
		enabled = enabled(),
		alive = alive,
		inRun = inRun,
		police = police,
		inReach = inReach(player, sink.site),
		doneToday = ReceiptService:Has(player, key),
	})
	if reason then
		tell(player, reason, nil, "info")
		return
	end
	local uids = ServiceDeskRules.pick(sink, InventoryService:GetCarried(player))
	if not uids then
		tell(player, "ServiceDesk.NeedsItems", { item = itemName(sink.item), n = sink.quantity }, "bad")
		return
	end
	local outcome = ReceiptService:Claim(player, key, ServiceDeskRules.ReceiptKind, function()
		local taken = InventoryService:TakeFromBagUids(player, uids)
		assert(#taken == #uids, "sink items changed")
		if ProgressExtrasService and sink.reputation > 0 then
			ProgressExtrasService:AddReputation(player, FactionCredit.regionKey(sink.region), sink.reputation)
		end
	end)
	if outcome ~= "committed" then
		tell(player, if outcome == "duplicate" then "ServiceDesk.DoneToday" else "ServiceDesk.CouldNotSave", nil, "bad")
		send(player, sink.site)
		return
	end
	tell(player, "ServiceDesk.Delivered", { item = itemName(sink.item), n = sink.quantity }, "good")
	if ProfessionService then
		ProfessionService:Credit(player, "Sink", sink.id, key, sink.xp)
	end
	send(player, sink.site)
end

local function onRestore(player: Player, profileId: unknown, uid: unknown)
	if type(profileId) ~= "string" or type(uid) ~= "string" or #uid > 64 then
		return
	end
	local profile = Restoration.ById[profileId]
	if not profile or not canAct(player) then
		return
	end
	local alive, inRun, police = baseState(player)
	local reason = ServiceDeskRules.refusal({
		enabled = enabled(),
		alive = alive,
		inRun = inRun,
		police = police,
		inReach = inReach(player, profile.site),
		doneToday = false,
	})
	if reason then
		tell(player, reason, nil, "info")
		return
	end
	local carried = InventoryService:GetCarried(player)
	local item = InventoryService:FindInBag(player, uid)
	local inputs = countIn(carried, profile.input, uid)
	reason = RestorationRules.refusal(profile, item, { inputs = #inputs, gold = DataService:GetGold(player) })
	if reason or not item then
		tell(player, reason or "Restoration.NotOwned", nil, "bad")
		return
	end
	local nextCode = RestorationRules.nextGrade(item) :: string
	local fee = RestorationRules.fee(profile, item)
	local key = RestorationRules.receiptKey(profile, item)
	local take = table.move(inputs, 1, profile.inputQty, 1, {})
	local outcome = ReceiptService:Claim(player, key, Restoration.ReceiptKind, function()
		local failure = InventoryService:TransactCarried(player, uid, { c = nextCode }, take)
		assert(failure == nil, failure)
		assert(DataService:TrySpendGold(player, fee), "fee")
		ProfessionService:NoteRestored(player, profile.id)
	end)
	if outcome ~= "committed" then
		DataService:Refresh(player)
		tell(player, if outcome == "duplicate" then "Restoration.Already" else "Restoration.CouldNotSave", nil, "bad")
		send(player, profile.site)
		return
	end
	tell(player, "Restoration.Done", { item = Identification.grantName(item.id), fee = fee }, "good")
	ProfessionService:Credit(player, "Restore", profile.id, key)
	send(player, profile.site)
end

-- OB-F-28: called by LootService after a search of a socket passed every
-- access rule. Returns the restoration cache piece that went into the bag.
function ServiceDeskService:SearchCache(player: Player, socketId: string): { Found }?
	local cache = Restoration.CacheBySocket[socketId]
	if not cache or not enabled() or not ProfessionService then
		return nil
	end
	local holds = InventoryService:HoldsTemplate(player, cache.item)
		or (ReservedDropService ~= nil and ReservedDropService:Holds(player, cache.item))
	local cacheKey = RestorationRules.cacheKey(cache)
	local count = ProfessionService:RestoredCount(player, cache.service)
	local due = RestorationRules.cacheDue(cache, count, ProfessionService:RestoredCount(player, cacheKey), holds)
	if not due then
		return nil
	end
	if InventoryService:GetFreeBagSlots(player) < ItemRules.slotsOf({ id = cache.item }) then
		tell(player, "Restoration.CacheBagFull", nil, "bad")
		return nil
	end
	local key, kind = AcquisitionKeys.forWork(cache.source, `{cache.service}.n{due}`)
	if not key then
		return nil
	end
	local item: any = nil
	local outcome = ReceiptService:Claim(player, key, kind, function()
		item = InventoryService:CreateIntoBag(player, cache.item)
		assert(item, "cache piece does not fit the bag")
		ProfessionService:NoteCache(player, cacheKey, due)
	end)
	if outcome ~= "committed" or not item then
		return nil
	end
	tell(player, "Restoration.CacheFound", { item = itemName(cache.item) }, "good")
	return {
		{
			id = cache.item,
			uid = item.uid,
			rarity = ItemRules.rarityOf({ id = cache.item }),
			value = ItemRules.sellPrice(item) or 0,
		},
	}
end

local function prompt(part: BasePart, siteId: string, objectText: string)
	local p = Prompts.create(part, {
		actionText = Text.get("ServiceDesk.Prompt"),
		objectText = objectText,
		maxDistance = Sinks.Reach,
		holdDuration = 0.3,
		keyCode = Enum.KeyCode.E,
	})
	Prompts.onTriggered(p, function(player)
		ServiceDeskService:Open(player, siteId)
	end)
end

local function room(siteId: string): any?
	local site = Exploration.SiteById[siteId]
	for _, r in site and site.rooms or {} do
		if r.id == Sinks.Room then
			return r
		end
	end
	return nil
end

local function build(siteId: string)
	if desks[siteId] then
		return
	end
	local r = room(siteId)
	if not r then
		warn(`[ServiceDeskService] {siteId}: room {Sinks.Room} not found`)
		return
	end
	local parent = folder
	if not parent then
		local f = Instance.new("Folder")
		f.Name = "ServiceDesks"
		f.Parent = workspace
		folder = f
		parent = f
	end
	-- the site counter (if any) stands at the gallery centre: the desk stands
	-- a third of the gallery along its long axis
	local offset = if r.size.Z >= r.size.X then Vector3.new(0, 0, r.size.Z / 3) else Vector3.new(r.size.X / 3, 0, 0)
	local desk = Build.part(
		parent :: Folder,
		`ServiceDesk {siteId}`,
		Vector3.new(4, 3, 2),
		CFrame.new(r.at + offset + Vector3.new(0, 1.5, 0)),
		COLOR,
		Enum.Material.WoodPlanks
	)
	desk:SetAttribute("ServiceDesk", siteId)
	local title = Text.format("ServiceDesk.Sign", { site = siteName(siteId) })
	Build.sign(desk, title, COLOR, { maxDistance = 50 })
	prompt(desk, siteId, title)
	desks[siteId] = desk
end

local function onAnchor(instance: Instance)
	local id = instance:GetAttribute("Anchor")
	if type(id) ~= "string" or not instance:IsDescendantOf(workspace) then
		return
	end
	local site = string.match(id, "^(.+)%.work$")
	if site and (Sinks.BySite[site] or Restoration.BySite[site]) then
		build(site)
	end
end

local function onNpc(instance: Instance)
	local id = instance:GetAttribute("NpcId")
	local site = if type(id) == "string" then npcSites[id] else nil
	if not site or not instance:IsA("Model") then
		return
	end
	keepers[site] = instance
	local root = instance.PrimaryPart
	if root and not keeperPrompted[instance] then
		keeperPrompted[instance] = true
		local npc = Roster.ById[id :: string]
		prompt(root, site, if npc then npc.name else siteName(site))
	end
end

-- 0.47 G commissions (OB-F-51): the site whose desk (or keeper on duty) is in
-- reach of `player`, or nil. ProfessionOrderService serves the profession
-- rank 3 / 4 orders at the same desks.
function ServiceDeskService:SiteInReach(player: Player): string?
	local sites: { [string]: boolean } = {}
	for siteId in desks do
		sites[siteId] = true
	end
	for siteId in keepers do
		sites[siteId] = true
	end
	for siteId in sites do
		if inReach(player, siteId) then
			return siteId
		end
	end
	return nil
end

-- The desks standing in this map (tests, Studio checks): site id -> desk.
function ServiceDeskService:Desks(): { [string]: BasePart }
	return table.clone(desks)
end

function ServiceDeskService:Init(registry)
	RaidService = registry.RaidService
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	ReceiptService = registry.ReceiptService
	ProfessionService = registry.ProfessionService
	ProgressExtrasService = registry.ProgressExtrasService
	ReservedDropService = registry.ReservedDropService
end

function ServiceDeskService:Start()
	if not enabled() then
		return
	end
	Net.get("RequestMaterialSink").OnServerEvent:Connect(onSink)
	Net.get("RequestRestore").OnServerEvent:Connect(onRestore)
	CollectionService:GetInstanceAddedSignal(MapTags.Anchor):Connect(onAnchor)
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		onAnchor(part)
	end
	CollectionService:GetInstanceAddedSignal(MapTags.Npc):Connect(onNpc)
	for _, model in CollectionService:GetTagged(MapTags.Npc) do
		onNpc(model)
	end
end

return ServiceDeskService
