--!strict
-- Owns containers and loot rolls (DESIGN §4, UPDATE_0.2 WP3, Config/LootTables).
--
-- A container holds a list of template ids, rolled (Util/LootRoll) on spawn
-- and again when its building resets. Item INSTANCES are created only at
-- pickup, straight into the bag (InventoryService:CreateIntoBag), so nothing
-- here can be duped. A found valuable gets its condition at pickup
-- (Rabbit's Foot raises Pristine). The first player with a Lucky Clover to
-- search fresh contents re-rolls them with their luck.
--
-- Searching: Red only, building must be broken open, bag must have space.
-- Whatever doesn't fit stays in the container.
-- Replicates container attributes "Remaining" (items left, only once someone
-- has searched since the last roll) and "TopRarity" (best rarity inside,
-- shown to Collector's Monocle wearers), and sends LootFound (what was picked
-- up) for the loot reveal (WP9).
-- 0.49 F3: until it is searched, a container's prompt names the container
-- only (no count, no "empty"): the reveal is the search. 0.49 F4: a placed
-- container rolls its capacity class and its building's risk
-- (LootTables.Capacity049, Util/LootRoll).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local LootTables = require(Shared.Config.LootTables)
local Text = require(Shared.Util.Text)
local Items = require(Shared.Config.Items)
local Maps = require(Shared.Config.Maps)
local Rarity = require(Shared.Config.Rarity)
local ItemRules = require(Shared.Util.ItemRules)
local Identification = require(Shared.Util.Identification)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Prophecy = require(Shared.Util.Prophecy)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Prompts = require(Util.Prompts)
local Announce = require(Util.Announce)
local LootRoll = require(Util.LootRoll)
local Catalog = require(Util.AuthoredCatalog)
local Regions = require(Shared.Config.Regions)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local DisplayNames = require(Shared.Util.DisplayNames)
local ExploreRules = require(Shared.Util.ExploreRules)
local SpecialLoot = require(Util.SpecialLoot047)

type ContainerState = {
	part: BasePart,
	tableId: string,
	contents: { string }, -- template ids still inside
	fresh: boolean, -- nobody has searched since the last roll
	prompt: ProximityPrompt,
	mimic: boolean?, -- searching it wakes a Mimic (AIService)
	refreshing: boolean?, -- 0.46 FB.8: a refresh timer is running
	relicRolled: boolean?, -- 0.47 E special loot: this refill's relic roll is done
}

-- u: 0.47 E OB-E-22, an unidentified find (server callbacks see the real id;
-- the client and the public announcement get Identification.card)
export type Found = { id: string, c: string?, uid: string?, rarity: string, value: number, u: boolean? }

local LootService = {}

local StateService: any
local CrimeConsentService: any
local StatusService: any
local BreakInService: any
local InventoryService: any
local GearService: any
local TreasureMapService: any -- optional
local PuzzleCacheService: any -- 0.47 E closure OB-E-24 (Map)
local ServiceDeskService: any -- 0.47 F professions OB-F-28 (Map)
local containers: { [BasePart]: ContainerState } = {}
local rng = Random.new()
local foundCallbacks: { (Player, { Found }, BasePart) -> () } = {}
local AIService: any
local DataService: any
local SettingsService: any -- 0.47 C03: the finder's AnnounceFinds privacy pref
local MIMIC_CHANCE = 0.02 -- UPDATE_0.2 §7.1: 2% of containers are Mimics [DEFAULT]

local Notify = Net.get("Notify")
local LootFound = Net.get("LootFound")

local function updateDisplay(state: ContainerState)
	local count = #state.contents
	-- 0.49 F3: nothing about the contents before a search (count or "empty")
	state.part:SetAttribute("Remaining", if state.fresh then nil else count)
	local best = 0
	for _, id in state.contents do
		best = math.max(best, table.find(Rarity.Order, ItemRules.rarityOf({ id = id })) or 1)
	end
	state.part:SetAttribute("TopRarity", if count > 0 then Rarity.Order[best] else nil)
	local name = LootTables.Containers[state.tableId].displayName
	state.prompt.ObjectText = if state.fresh
		then name
		elseif count > 0 then Text.format("Loot.Container.Left", { name = name })
		else Text.format("Loot.Container.Empty", { name = name })
end

-- Observatory prophecy (Util/Prophecy): today's blessed building type on
-- this map gets +1 roll in its containers. Applies to everyone.
local function prophecyBonus(part: BasePart): number
	local building = BreakInService:GetBuildingOf(part)
	local buildingType = building and building:GetAttribute("BuildingType")
	local mapId = PlaceInfo.mapId() or Maps.Order[1]
	local blessed = Prophecy.blessedBuilding(mapId, Prophecy.dayNumber(os.time()))
	return if buildingType == blessed then 1 else 0
end

-- 0.46 (F-01): containers roll their region's equipment tier. Authored
-- sockets carry RegionTier; legacy containers use this map's region.
local function regionTier(part: BasePart): number
	local tier = part:GetAttribute("RegionTier")
	if typeof(tier) == "number" then
		return tier
	end
	local region = Regions.ByMapId[PlaceInfo.mapId() or Maps.Order[1]]
	return if region then region.tier else 1
end

local function roll(state: ContainerState, luck: number): { string }
	local pool = state.part:GetAttribute("AuthoredLootPool")
	-- 0.47 B02: a district-site socket names its district pool (LootTables.DistrictPools)
	local districtPool = state.part:GetAttribute("DistrictLootPool")
	-- 0.49 F4: a placed container; its building's risk (guarded / secured) pays more
	local building = BreakInService:GetBuildingOf(state.part)
	local buildingType = building and building:GetAttribute("BuildingType")
	return LootRoll.roll(
		state.tableId,
		rng,
		luck,
		prophecyBonus(state.part),
		if typeof(pool) == "string" then pool else nil,
		regionTier(state.part),
		if typeof(districtPool) == "string" then districtPool else nil,
		{ site = LootRoll.siteRisk(if typeof(buildingType) == "string" then buildingType else nil) }
	)
end

local function refill(state: ContainerState)
	state.contents = roll(state, 0)
	state.fresh = true
	state.relicRolled = nil
	local public = state.part:GetAttribute("AuthoredLootAccess") == "public"
	state.mimic = not public and rng:NextNumber() < MIMIC_CHANCE
	updateDisplay(state)
	local cooldown = state.part:GetAttribute("RefillSeconds")
	if typeof(cooldown) == "number" and not BreakInService:GetBuildingOf(state.part) then
		task.delay(cooldown, function()
			if containers[state.part] == state and state.part:IsDescendantOf(workspace) then
				refill(state)
			end
		end)
	end
end

-- Starts the container's own refresh timer once it is empty (once per depletion).
local function scheduleRefresh(state: ContainerState)
	if state.refreshing or #state.contents > 0 or typeof(state.part:GetAttribute("RefillSeconds")) == "number" then
		return
	end
	local building = BreakInService:GetBuildingOf(state.part)
	local kind = building and building:GetAttribute("BuildingType")
	local seconds = LootRoll.refreshSeconds(if typeof(kind) == "string" then kind else nil, building ~= nil)
	state.refreshing = true
	state.part:SetAttribute("RefreshAt", workspace:GetServerTimeNow() + seconds)
	task.delay(seconds, function()
		state.refreshing = false
		state.part:SetAttribute("RefreshAt", nil)
		if containers[state.part] == state and state.part:IsDescendantOf(workspace) then
			refill(state)
		end
	end)
end

-- Server-wide flex (UPDATE_0.2 WP9): "Radu found a Legendary Fairy in a Jar!"
-- 0.46 M7.9: one collapsed line per search (Util/Announce); the
-- universe-wide message waits for a committed extraction (AnnounceService).
local function announceLegendaries(player: Player, found: { Found })
	local finds = {}
	for _, item in found do
		local template = Items[item.id]
		local name = if item.u
			then Identification.placeholderName({ id = item.id, r = item.rarity })
			elseif template then template.displayName
			else item.id
		table.insert(finds, { name = name, rarity = item.rarity })
	end
	-- Legendary and above (0.3: Mythical, Divine). No location is shared.
	-- 0.47 C03: the finder's privacy pref picks the name (or no announcement)
	local mode = if SettingsService then SettingsService:Get(player).AnnounceFinds else nil
	local who = Announce.who(mode, player.DisplayName)
	local text = if who then Announce.line(who, Announce.select(finds, Rarity.Order, "Legendary"), "found") else nil
	if text then
		for _, other in Players:GetPlayers() do
			Notify:FireClient(other, text, "legendary")
		end
	end
end

-- 0.49 CH05 F12: a district permit's price (gold, per expedition and
-- district; provisional 15 x region tier) and the district's name. nil for
-- an unknown district.
function LootService.permitPrice(district: any): number?
	local region = if typeof(district) == "string" then Regions.ById[string.sub(district, 1, 1)] else nil
	return if region then 15 * region.tier else nil
end

local function districtName(part: Instance): string
	local name = part:GetAttribute("DistrictName")
	local id = part:GetAttribute("DistrictId")
	return if typeof(name) == "string" then name else DisplayNames.district(if typeof(id) == "string" then id else nil)
end

-- A district permit this run or an active public commission (merchant /
-- repair / craft authored quest) in `district`: lawful access to that
-- district's commission sites (containers here, gather nodes: GatherService).
function LootService:HasCommission(player: Player, district: any): boolean
	local data = DataService:GetData(player)
	if typeof(district) ~= "string" or not data then
		return false
	end
	if data.Run ~= nil and data.Run.DistrictPermits ~= nil and data.Run.DistrictPermits[district] == true then
		return true
	end
	for id, active in data.Quests.Authored or {} do
		local quest = Catalog.Quests[id]
		if
			quest
			and quest.location == district
			and (not active.expiresAt or os.time() < active.expiresAt)
			and (quest.category == "merchant" or quest.objective.kind == "repair" or quest.objective.kind == "craft")
		then
			return true
		end
	end
	return false
end

local function onSearch(state: ContainerState, player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and not StatusService:CanLoot(humanoid) then
		Notify:FireClient(player, Text.get("Loot.YouCantLootIn"), "bad")
		return
	end
	local access = state.part:GetAttribute("AuthoredLootAccess")
	local commission = false
	if access == "permit or public commission" then
		commission = LootService:HasCommission(player, state.part:GetAttribute("DistrictId"))
	end
	if access == "permit or public commission" and not commission then
		-- 0.49 CH05 F12: the refusal says how to get access, at the crate
		local price = LootService.permitPrice(state.part:GetAttribute("DistrictId"))
		Notify:FireClient(
			player,
			if price
				then Text.format("World.Permit.Locked", { district = districtName(state.part), price = price })
				else Text.get("Loot.ThisContainerRequiresAn"),
			"bad"
		)
		return
	end
	-- 0.46 (GC B.8): a Ghost at a private container in an open building
	-- confirms theft once and turns Red before taking anything
	local building0 = BreakInService:GetBuildingOf(state.part)
	if
		StateService:IsGhost(player)
		and not (access == "public" or commission)
		and building0
		and BreakInService:IsOpen(building0)
		and CrimeConsentService
	then
		if
			not CrimeConsentService:Commit(player, "theft", "took from a private container", function()
				-- 0.49 D49-13: "Do it" re-runs the search with every check
				if Prompts.inRange(player, state.prompt) then
					onSearch(state, player)
					return true
				end
				return false
			end)
		then
			return
		end
	end
	if
		not StateService:CanLoot(player) and not ((access == "public" or commission) and StateService:IsGhost(player))
	then
		Notify:FireClient(
			player,
			if StateService:IsPolice(player)
				then Text.get("Loot.PoliceDontLoot")
				else Text.get("Loot.GhostsCantLootBreak"),
			"bad"
		)
		return
	end
	local building = BreakInService:GetBuildingOf(state.part)
	if (access == "restricted" or access == "guarded") and not building then
		return
	end
	if building and not BreakInService:IsOpen(building) then
		return -- door is closed; you can't reach it legitimately
	end
	if state.mimic and AIService then
		state.mimic = false
		AIService:Spawn("Mimic", state.part.Position + Vector3.new(0, 1, 0), { target = player })
		Notify:FireClient(player, Text.get("Loot.ItsAMimic"), "bad")
		return
	end
	-- Lucky Clover: the first lucky searcher rolls fresh contents with their luck
	local luck = GearService:Get(player, "rareLuck")
	if state.fresh and luck > 0 then
		state.contents = roll(state, luck)
	end
	state.fresh = false
	-- 0.47 E special loot (FA-0.47-05): a named relic's socket makes one
	-- exceptional roll per refill for its first searcher (Util/SpecialLoot047:
	-- the Config/Jackpots rate of the relic's rarity; the Mirror needs its
	-- secret solved). The relic is ordinary physical loot from here on.
	local socketId = state.part:GetAttribute("SocketId")
	if not state.relicRolled and typeof(socketId) == "string" and FeatureFlags.isEnabled("SpecialLoot047") then
		state.relicRolled = true
		local relic = SpecialLoot.cacheRelic(socketId, rng, function(secretId: string): boolean
			local data = DataService:GetData(player)
			return data ~= nil and ExploreRules.solved(data, secretId)
		end)
		if relic then
			table.insert(state.contents, 1, relic)
		end
	end
	-- 0.47 E closure OB-E-24: a concealed puzzle-cache relic for a searcher
	-- who solved its secret (PuzzleCacheService: once per account, delivered
	-- straight to them, never left in the shared contents)
	local found: { Found } = {}
	if PuzzleCacheService and typeof(socketId) == "string" then
		for _, entry in PuzzleCacheService:Search(player, socketId) or {} do
			table.insert(found, entry)
		end
	end
	-- 0.47 F professions OB-F-28: a restoration cache overlay for a searcher who
	-- committed that district's restoration service (ServiceDeskService)
	if ServiceDeskService and typeof(socketId) == "string" then
		for _, entry in ServiceDeskService:SearchCache(player, socketId) or {} do
			table.insert(found, entry)
		end
	end
	if #state.contents == 0 and #found == 0 then
		updateDisplay(state)
		scheduleRefresh(state)
		Notify:FireClient(player, Text.get("Loot.Empty"), "info")
		return
	end

	-- Take everything that fits. A 2-slot item that doesn't fit stays, but
	-- smaller items after it can still be taken.
	local leftover: { string } = {}
	local pristineBonus = GearService:Get(player, "pristineChance")
	for _, templateId in state.contents do
		local template = Items[templateId]
		local condition = if template and template.kind == "Valuable"
			then LootRoll.rollCondition(rng, pristineBonus)
			else nil
		local item = InventoryService:CreateIntoBag(player, templateId, condition)
		if item then
			if access == "public" or commission then
				local data = DataService:GetData(player)
				if data and data.Run then
					data.Run.LegalSalvage = data.Run.LegalSalvage or {}
					data.Run.LegalSalvage[item.uid] = true
				end
			end
			table.insert(found, {
				id = templateId,
				c = item.c,
				uid = item.uid,
				rarity = ItemRules.rarityOf({ id = templateId }),
				value = ItemRules.sellPrice(item) or 0,
				u = if Identification.isUnidentified(item) then true else nil,
			})
			if template and template.treasureMap and TreasureMapService then
				TreasureMapService:MapFound(player)
			end
		else
			table.insert(leftover, templateId)
		end
	end
	state.contents = leftover
	updateDisplay(state)
	scheduleRefresh(state)

	if #found > 0 then
		-- OB-E-22: the client card of an unidentified find keeps its rarity, not its identity
		local cards: { Found } = {}
		for _, entry in found do
			table.insert(cards, Identification.card(entry, entry))
		end
		LootFound:FireClient(player, cards)
		announceLegendaries(player, cards)
		for _, callback in foundCallbacks do
			task.spawn(callback, player, found, state.part)
		end
	end
	if #state.contents > 0 then
		Notify:FireClient(player, Text.get("Loot.YourBagIsFull"), "bad")
	end
end

local function register(instance: Instance)
	if not instance:IsA("BasePart") or containers[instance] then
		return
	end
	local tableId = instance:GetAttribute("ContainerType")
	local container = if typeof(tableId) == "string" then LootTables.Containers[tableId] else nil
	if not container then
		warn(`[LootService] {instance:GetFullName()} needs a ContainerType attribute from Config/LootTables`)
		return
	end
	local prompt = Prompts.create(instance, {
		actionText = "Search",
		objectText = container.displayName,
		holdDuration = container.searchSeconds,
		holdKind = "Search", -- gear makes it faster (Quick Fingers Ring)
		maxDistance = Maps.InteractRange,
	})
	local state: ContainerState =
		{ part = instance, tableId = tableId :: string, contents = {}, fresh = true, prompt = prompt }
	containers[instance] = state
	refill(state)
	Prompts.onTriggered(prompt, function(player)
		onSearch(state, player)
	end)
	instance.Destroying:Connect(function()
		containers[instance] = nil
	end)
end

-- Searches a container from a distance (Telekinesis). The caller checked
-- the range; every other rule (Red, door open, bag space) still applies.
-- Returns false if `part` isn't a container.
function LootService:SearchFrom(player: Player, part: BasePart): boolean
	local state = containers[part]
	if not state then
		return false
	end
	onSearch(state, player)
	return true
end

-- Fires after a player picks up loot (quests, XP, broadcasts).
function LootService:OnFound(callback: (Player, { Found }, BasePart) -> ())
	table.insert(foundCallbacks, callback)
end

function LootService:Init(registry)
	DataService = registry.DataService
	SettingsService = registry.SettingsService
	StatusService = registry.StatusService
	StateService = registry.StateService
	CrimeConsentService = registry.CrimeConsentService
	BreakInService = registry.BreakInService
	InventoryService = registry.InventoryService
	GearService = registry.GearService
	TreasureMapService = registry.TreasureMapService
	PuzzleCacheService = registry.PuzzleCacheService
	ServiceDeskService = registry.ServiceDeskService
	AIService = registry.AIService
end

local function registerPermit(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local district = instance:GetAttribute("DistrictId")
	if typeof(district) ~= "string" then
		return
	end
	local region = Regions.ById[string.sub(district, 1, 1)]
	if not region then
		return
	end
	local price = LootService.permitPrice(district) :: number
	-- 0.49 CH05 F12: the prompt names what the permit opens and its cost
	local prompt = Prompts.create(instance, {
		actionText = Text.get("World.Permit.Action"),
		objectText = Text.format("World.Permit.Object", { district = districtName(instance), price = price }),
		maxDistance = 8,
		holdDuration = 0.7,
	})
	Prompts.onTriggered(prompt, function(player)
		local data = DataService:GetData(player)
		if not data or not data.Run or data.Run.MapId ~= region.mapId or StateService:IsPolice(player) then
			return
		end
		local run = data.Run
		run.DistrictPermits = run.DistrictPermits or {}
		if run.DistrictPermits[district] then
			Notify:FireClient(player, Text.get("Loot.YouAlreadyHoldThis"), "info")
		elseif DataService:TrySpendGold(player, price) then
			run.DistrictPermits[district] = true
			Notify:FireClient(player, Text.format("World.Permit.Issued", { district = districtName(instance) }), "good")
		else
			Notify:FireClient(player, Text.format("Loot.YouNeedGoldFor", { price = price }), "bad")
		end
	end)
end

-- 0.47 Studio only (acceptance tests of real loot, never live servers):
-- ServerStorage.DebugLootInspect:Invoke("find", pool) lists containers whose
-- CURRENT roll holds an item of that drop pool ({ part, access, items });
-- Invoke("reroll") rolls every container again exactly like a refresh.
local function debugInspect(op: string, pool: string?): any
	local out = {}
	if op == "reroll" then
		for _, state in containers do
			refill(state)
		end
		return #out
	end
	for part, state in containers do
		local match: { string } = {}
		for _, templateId in state.contents do
			local template = Items[templateId]
			if template and template.dropPool == pool then
				table.insert(match, templateId)
			end
		end
		if #match > 0 then
			table.insert(out, { part = part, access = part:GetAttribute("AuthoredLootAccess"), items = match })
		end
	end
	return out
end

function LootService:Start()
	if game:GetService("RunService"):IsStudio() then
		local hook = Instance.new("BindableFunction")
		hook.Name = "DebugLootInspect"
		hook.OnInvoke = debugInspect
		hook.Parent = game:GetService("ServerStorage")
	end
	if FeatureFlags.isEnabled("AuthoredWorld") then
		CollectionService:GetInstanceAddedSignal("DistrictPermitDesk"):Connect(registerPermit)
		for _, desk in CollectionService:GetTagged("DistrictPermitDesk") do
			registerPermit(desk)
		end
	end
	CollectionService:GetInstanceAddedSignal(MapTags.Container):Connect(register)
	for _, instance in CollectionService:GetTagged(MapTags.Container) do
		register(instance)
	end

	-- 0.46 FB.8: a building reset (relock) no longer refills its containers;
	-- each refreshes on its own timer after it was emptied (scheduleRefresh).
end

return LootService
