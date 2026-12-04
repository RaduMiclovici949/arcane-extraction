--!strict
-- 0.47 E closure (OB-E-20): the authored site counters (Config/SiteCounters047,
-- FieldKit047 flag). Each sells its bible vendor binding's item at the bible
-- price, at its authored site only:
--   * the counter stand is built in the site's room when that site is built
--     (its "<site>.work" anchor, Util/ExploreWorld); no site, no counter, no
--     substitute (FA-0.47-02). The Tavern no longer sells these items.
--   * its keeper (the bible NPC, NpcRoster047) also sells in person while in
--     this map and not resting (as D's quest givers do).
--   * prompt on the stand / keeper -> SiteCounterStock(snapshot) to that player
--   * RequestSiteCounterBuy(counterId: string, index: number): types -> range
--     (SiteCounterRules.parse) -> rate limit -> state (flag, built, alive, in
--     a run, not the Watch, reach) -> rules (offer, bag space, gold)
--     (SiteCounterRules.refusal) -> atomic settle: DataService:TrySpendGold,
--     then InventoryService:CreateIntoBag; the gold is refunded if the item
--     cannot be made. Banked gold buys; the item is run loot in the bag.
-- Legal (bible legal_vendor): no crime, Ghosts may buy, Red players too;
-- Watch officers do not (their kit is issued). Nothing is saved here.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Counters = require(Shared.Config.SiteCounters047)
local Exploration = require(Shared.Config.Exploration047)
local Items = require(Shared.Config.Items)
local MapTags = require(Shared.Util.MapTags)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local ItemRules = require(Shared.Util.ItemRules)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Build = require(Util.Build)
local Prompts = require(Util.Prompts)
local RateLimit = require(Util.RateLimit)
local MovementGuard = require(Util.MovementGuard)
local SiteCounterRules = require(Util.SiteCounterRules)
local Roster = require(script.Parent.Parent.Parent.Config.NpcRoster047)

local SiteCounterService = {}

local RaidService: any
local DataService: any
local InventoryService: any

local Notify = Net.get("Notify")
local Stock = Net.get("SiteCounterStock")
local canBuy = RateLimit.new(0.4)

local COLOR = Color3.fromRGB(150, 110, 70)

local folder: Folder? = nil
local stands: { [string]: BasePart } = {} -- counter id -> its stand
local keepers: { [string]: Model } = {} -- counter id -> its keeper's actor
local keeperPrompted: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function enabled(): boolean
	return FeatureFlags.isEnabled(Counters.Flag)
end

local function keeperName(counter: Counters.Counter): string
	local npc = Roster.ById[counter.npc]
	return if npc then npc.name else counter.npc
end

local function siteName(counter: Counters.Counter): string
	local site = Exploration.SiteById[counter.site]
	return if site then site.name else counter.site
end

local function onDuty(counter: Counters.Counter): BasePart?
	local actor = keepers[counter.id]
	if not actor or not actor:IsDescendantOf(workspace) or actor:GetAttribute("Activity") == "rest" then
		return nil
	end
	return actor.PrimaryPart
end

local function inReach(player: Player, counter: Counters.Counter): boolean
	local stand = stands[counter.id]
	if
		stand
		and stand:IsDescendantOf(workspace)
		and MovementGuard.withinRange(player, stand.Position, Counters.Reach)
	then
		return true
	end
	local keeper = onDuty(counter)
	return keeper ~= nil and MovementGuard.withinRange(player, keeper.Position, Counters.Reach)
end

local function stateOf(player: Player, counter: Counters.Counter, item: string?): SiteCounterRules.State
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local stand: BasePart? = stands[counter.id]
	return {
		enabled = enabled(),
		built = if stand then stand:IsDescendantOf(workspace) else false,
		alive = humanoid ~= nil and humanoid.Health > 0,
		inRun = RaidService:IsInRun(player),
		police = RaidService:IsPolice(player),
		inReach = inReach(player, counter),
		freeSlots = InventoryService:GetFreeBagSlots(player),
		slots = if item then ItemRules.slotsOf({ id = item }) else 0,
		gold = DataService:GetGold(player),
	}
end

local function send(player: Player, counter: Counters.Counter)
	local rows = {}
	for i, offer in counter.stock do
		local template = (Items :: any)[offer.item]
		table.insert(rows, {
			index = i,
			name = if template then template.displayName else offer.item,
			price = offer.price,
		})
	end
	Stock:FireClient(player, {
		counterId = counter.id,
		site = siteName(counter),
		keeper = keeperName(counter),
		offers = rows,
	})
end

-- Opens a counter's stock for `player` (from the stand's or keeper's prompt).
function SiteCounterService:Open(player: Player, counterId: string)
	local counter = Counters.ById[counterId]
	if not counter then
		return
	end
	local reason = SiteCounterRules.refusal(counter, 1, stateOf(player, counter, nil))
	-- an open window only needs the state checks (no bag / gold yet)
	if reason and reason ~= "SiteCounter.BagFull" and reason ~= "SiteCounter.NotEnoughGold" then
		Notify:FireClient(player, Text.get(reason), "info")
		return
	end
	send(player, counter)
end

local function onBuy(player: Player, counterId: unknown, index: unknown)
	-- types -> range
	local counter, i = SiteCounterRules.parse(counterId, index)
	if not counter or not i then
		return
	end
	-- rate limit
	if not canBuy(player) then
		return
	end
	-- state -> rules
	local offer = counter.stock[i]
	local reason = SiteCounterRules.refusal(counter, i, stateOf(player, counter, offer and offer.item))
	if reason then
		Notify:FireClient(player, Text.get(reason), "info")
		return
	end
	-- atomic settle: gold and item together or not at all
	if not DataService:TrySpendGold(player, offer.price) then
		Notify:FireClient(player, Text.get("SiteCounter.NotEnoughGold"), "bad")
		return
	end
	local item = InventoryService:CreateIntoBag(player, offer.item)
	if not item then
		DataService:AddGold(player, offer.price)
		Notify:FireClient(player, Text.get("SiteCounter.BagFull"), "bad")
		return
	end
	local template = (Items :: any)[offer.item]
	Notify:FireClient(
		player,
		Text.format("SiteCounter.Bought", { item = template.displayName, price = offer.price }),
		"good"
	)
	send(player, counter)
end

local function prompt(part: BasePart, counter: Counters.Counter, objectText: string)
	local p = Prompts.create(part, {
		actionText = Text.get("SiteCounter.PromptBrowse"),
		objectText = objectText,
		maxDistance = Counters.Reach,
		holdDuration = 0.3,
		keyCode = Enum.KeyCode.E,
	})
	Prompts.onTriggered(p, function(player)
		SiteCounterService:Open(player, counter.id)
	end)
end

-- Builds a counter in its authored site room (once, when the site is built).
local function build(counter: Counters.Counter)
	if stands[counter.id] then
		return
	end
	local room = SiteCounterRules.room(counter, Exploration.SiteById[counter.site])
	if not room then
		warn(`[SiteCounterService] {counter.id}: room {counter.room} of {counter.site} not found`)
		return
	end
	local parent = folder
	if not parent then
		local f = Instance.new("Folder")
		f.Name = "SiteCounters"
		f.Parent = workspace
		folder = f
		parent = f
	end
	local stand = Build.part(
		parent :: Folder,
		counter.id,
		Vector3.new(5, 3, 2),
		CFrame.new(room.at + Vector3.new(0, 1.5, 0)),
		COLOR,
		Enum.Material.Wood
	)
	stand:SetAttribute("SiteCounter", counter.id)
	stand:SetAttribute("Site", counter.site)
	stand:SetAttribute("Keeper", counter.npc)
	local title = Text.format("SiteCounter.Sign", { site = siteName(counter), keeper = keeperName(counter) })
	Build.sign(stand, title, COLOR, { maxDistance = 50 })
	prompt(stand, counter, title)
	stands[counter.id] = stand
end

local function onAnchor(instance: Instance)
	local id = instance:GetAttribute("Anchor")
	if type(id) ~= "string" or not instance:IsDescendantOf(workspace) then
		return
	end
	local counter = SiteCounterRules.counterForAnchor(id)
	if counter then
		build(counter)
	end
end

local function onNpc(instance: Instance)
	local id = instance:GetAttribute("NpcId")
	if type(id) ~= "string" or not instance:IsA("Model") then
		return
	end
	for _, counter in Counters.List do
		if counter.npc == id then
			keepers[counter.id] = instance
			local root = instance.PrimaryPart
			if root and not keeperPrompted[instance] then
				keeperPrompted[instance] = true
				prompt(root, counter, keeperName(counter))
			end
		end
	end
end

-- The counters standing in this map (tests, Studio checks): counter id -> stand.
function SiteCounterService:Stands(): { [string]: BasePart }
	return table.clone(stands)
end

function SiteCounterService:Init(registry)
	RaidService = registry.RaidService
	DataService = registry.DataService
	InventoryService = registry.InventoryService
end

function SiteCounterService:Start()
	if not enabled() then
		return
	end
	Net.get("RequestSiteCounterBuy").OnServerEvent:Connect(onBuy)
	CollectionService:GetInstanceAddedSignal(MapTags.Anchor):Connect(onAnchor)
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		onAnchor(part)
	end
	CollectionService:GetInstanceAddedSignal(MapTags.Npc):Connect(onNpc)
	for _, model in CollectionService:GetTagged(MapTags.Npc) do
		onNpc(model)
	end
end

return SiteCounterService
