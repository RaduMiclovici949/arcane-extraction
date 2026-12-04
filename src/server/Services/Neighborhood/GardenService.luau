--!strict
-- 0.47 F professions (Neighborhood, flag Professions047; docs/audits/0.47/F/
-- PROFESSIONS.md). Founder FA-0.47-11: house ownership unlocks gardening and
-- stash restoration (the public garden and the Maintenance court were
-- removed):
--   * the home Greenhouse (station Greenhouse: the player's own Greenhouse
--     room, Util/PropertyRooms) is the only place to garden;
--   * the home Workshop (station Workshop, the player's own Wand Workshop)
--     restores stash items: the restoration profiles of the house's
--     neighborhood region (RestorationRules.workshopProfiles).
-- Pure rules: Shared/Util/GardenRules, Shared/Util/RestorationRules. The
-- plantings live in Professions.Garden (owner ProfessionService).
--   RequestGarden(action, slot, profileId?)
--     "Plant"   types -> range -> rate limit -> reach of the Greenhouse
--               station -> GardenRules.plantRefusal -> ONE stash Transact takes
--               the seed (owned legal reagent), then ProfessionService:Plant
--     "Harvest" one slot per request, per-player lock -> ProfessionService
--               :TakeHarvest empties the ripe slot, the yield (min(harvest,
--               cap)) goes to the stash (Deliver: stash or recovery inbox);
--               growth is on the server clock, offline too, never doubled
--     "Restore" opens the home Workshop's restoration list (ServiceDeskStock)
--   RequestRestore(profileId, uid) (Neighborhood, at the home Workshop): one
--     condition grade on the stash item (same UID) for the inputs + fee, one
--     Transact in the restoration receipt (RestorationRules). Same rules, fee
--     and receipt as before.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Professions = require(Shared.Config.Professions047)
local Gardening = require(Shared.Config.Gardening047)
local Restoration = require(Shared.Config.Restoration047)
local Items = require(Shared.Config.Items)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local GardenRules = require(Shared.Util.GardenRules)
local RestorationRules = require(Shared.Util.RestorationRules)
local PropertyRooms = require(Shared.Util.PropertyRooms)
local Relocation = require(Shared.Util.Relocation)
local Identification = require(Shared.Util.Identification)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Clock = require(Util.Clock)
local RateLimit = require(Util.RateLimit)

local GardenService = {}

local DataService: any
local InventoryService: any
local ReceiptService: any
local ProfessionService: any
local BuildingService: any

local Notify = Net.get("Notify")
local Stock = Net.get("ServiceDeskStock")
local canAct = RateLimit.new(0.4)
local harvesting: { [Player]: boolean } = {}

GardenService.Stations = table.freeze({
	garden = "Greenhouse",
	restore = "Workshop",
})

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

local function tierOf(itemId: string): number
	local template = (Items :: any)[itemId]
	return if template then template.tier else 99
end

-- The region of the player's house's neighborhood (Util/Relocation).
local function houseRegion(data: any): string
	return string.sub(Relocation.current(data).siteId, 1, 1)
end

-- Is the player within reach of a station of `stationType`?
local function near(player: Player, stationType: string): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	for _, part in CollectionService:GetTagged(MapTags.Station) do
		if
			part:IsA("BasePart")
			and part:GetAttribute("Station") == stationType
			and (part.Position - root.Position).Magnitude <= Gardening.Reach + 4
		then
			return true
		end
	end
	return false
end

-- Why the player can't restore at their home Workshop now (Strings key), or nil.
local function workshopBlocked(player: Player): string?
	if PlaceInfo.kind() ~= "Neighborhood" or BuildingService:GetLevel(player, "WandWorkshop") <= 0 then
		return "Restoration.NeedsWorkshop"
	end
	if not near(player, GardenService.Stations.restore) then
		return "Garden.TooFar"
	end
	return nil
end

local function plant(player: Player, slot: string, profileId: string)
	local profile = Gardening.ById[profileId]
	local data = DataService:GetData(player)
	if not GardenRules.isSlot(slot) or not profile or not data then
		return
	end
	if not near(player, GardenService.Stations.garden) then
		tell(player, "Garden.TooFar", nil, "info")
		return
	end
	local reason = GardenRules.plantRefusal(ProfessionService:Garden(player), slot, profileId, {
		greenhouseSlots = PropertyRooms.greenhouseSlots(data),
		facilityTier = Relocation.facilityTier(data),
		tierOf = tierOf,
		seeds = InventoryService:CountInStash(player, profile.seed),
	})
	if reason then
		tell(player, reason, { item = itemName(profile.seed) }, "bad")
		return
	end
	local ok = InventoryService:Transact(player, {
		reason = `Garden:Plant:{profileId}`,
		takeFromStash = { { templateId = profile.seed, count = profile.seedQty } },
	})
	if not ok then
		tell(player, "Garden.NoSeed", { item = itemName(profile.seed) }, "bad")
		return
	end
	if not ProfessionService:Plant(player, slot, profileId) then
		-- the slot was taken in between: give the seed back
		InventoryService:Transact(player, {
			reason = `Garden:Refund:{profileId}`,
			grantToStash = { { templateId = profile.seed, count = profile.seedQty } },
			force = true,
		})
		tell(player, "Garden.SlotBusy", nil, "bad")
		return
	end
	tell(player, "Garden.Planted", { name = profile.name }, "good")
	ProfessionService:Push(player)
end

local function harvest(player: Player, slot: string)
	if not GardenRules.isSlot(slot) or harvesting[player] then
		return
	end
	if not near(player, GardenService.Stations.garden) then
		tell(player, "Garden.TooFar", nil, "info")
		return
	end
	local before = ProfessionService:Garden(player)[slot]
	local refusal = GardenRules.harvestRefusal(ProfessionService:Garden(player), slot, Clock.now())
	if refusal or not before then
		tell(player, refusal or "Garden.Empty", nil, "info")
		return
	end
	harvesting[player] = true
	-- one receipt per planting (slot + planted time): the crop leaves the slot
	-- and the yield reaches the stash in one step, or neither (rollback)
	local profile = Gardening.ById[before.P]
	local count = GardenRules.yield(before.P)
	local key = `garden:{slot}:{before.At}`
	local outcome = ReceiptService:Claim(player, key, "Garden", function()
		assert(ProfessionService:TakeHarvest(player, slot) == before.P, "not ripe")
		for _ = 1, count do
			local item = InventoryService:CreateItem(profile.item, false, "F")
			assert(item, "harvest item")
			assert(InventoryService:Deliver(player, item, Text.get("Garden.Source")) ~= "Failed", "deliver")
		end
	end)
	harvesting[player] = nil
	if outcome ~= "committed" then
		tell(player, "Garden.CouldNotSave", nil, "bad")
		ProfessionService:Push(player)
		return
	end
	tell(player, "Garden.Harvested", { item = itemName(profile.item), n = count }, "good")
	ProfessionService:Credit(player, "Garden", profile.id, key)
	ProfessionService:Push(player)
end

local function sendWorkshop(player: Player)
	local region = houseRegion(DataService:GetData(player))
	local served: { [string]: boolean } = {}
	for _, profile in RestorationRules.workshopProfiles(region) do
		served[profile.id] = true
	end
	local gold = DataService:GetGold(player)
	local rows = {}
	for _, item in InventoryService:GetStash(player) do
		local profile = Restoration.ByItem[item.id]
		if profile and served[profile.id] then
			local why = RestorationRules.refusal(
				profile,
				item,
				{ inputs = InventoryService:CountInStash(player, profile.input), gold = gold }
			)
			table.insert(rows, {
				uid = item.uid,
				profile = profile.id,
				item = Identification.grantName(item.id),
				condition = item.c or "F",
				next = RestorationRules.nextGrade(item),
				fee = RestorationRules.fee(profile, item),
				input = itemName(profile.input),
				inputNeed = profile.inputQty,
				inputHave = InventoryService:CountInStash(player, profile.input),
				why = if why then Text.get(why) else nil,
			})
		end
	end
	Stock:FireClient(player, {
		where = "workshop",
		site = Text.format("Ui.Professions.WorkshopTitle", { region = region }),
		sinks = {},
		restore = rows,
		profile = nil,
	})
end

local function onGarden(player: Player, action: unknown, slot: unknown, profileId: unknown)
	-- types -> range
	if type(action) ~= "string" or (action ~= "Restore" and (type(slot) ~= "string" or #slot > 16)) then
		return
	end
	if action == "Plant" and (type(profileId) ~= "string" or #profileId > 64) then
		return
	end
	-- rate limit -> state
	if not canAct(player) or not enabled() or not DataService:GetData(player) then
		return
	end
	if action == "Plant" then
		plant(player, slot :: string, profileId :: string)
	elseif action == "Harvest" then
		harvest(player, slot :: string)
	elseif action == "Restore" then
		local why = workshopBlocked(player)
		if why then
			tell(player, why, nil, "info")
		else
			sendWorkshop(player)
		end
	end
end

local function onRestore(player: Player, profileId: unknown, uid: unknown)
	if type(profileId) ~= "string" or type(uid) ~= "string" or #uid > 64 then
		return
	end
	-- types -> range -> rate limit -> state (H03: the profile read waits for the limiter)
	local profile = Restoration.ById[profileId]
	if not profile or not canAct(player) or not enabled() then
		return
	end
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local blocked = workshopBlocked(player)
	if blocked then
		tell(player, blocked, nil, "info")
		return
	end
	if profile.region ~= houseRegion(data) then
		tell(player, "Restoration.OtherRegion", nil, "bad")
		return
	end
	local item: any = nil
	for _, candidate in InventoryService:GetStash(player) do
		if candidate.uid == uid then
			item = candidate
		end
	end
	local reason = RestorationRules.refusal(profile, item, {
		inputs = InventoryService:CountInStash(player, profile.input),
		gold = DataService:GetGold(player),
	})
	if reason or not item then
		tell(player, reason or "Restoration.NotOwned", nil, "bad")
		return
	end
	local nextCode = RestorationRules.nextGrade(item) :: string
	local fee = RestorationRules.fee(profile, item)
	local key = RestorationRules.receiptKey(profile, item)
	local outcome = ReceiptService:Claim(player, key, Restoration.ReceiptKind, function()
		local ok, failure = InventoryService:Transact(player, {
			reason = `Restore:{profile.id}`,
			spendGold = fee,
			takeFromStash = { { templateId = profile.input, count = profile.inputQty } },
			setFields = { uid = uid, fields = { c = nextCode } },
		})
		assert(ok, failure)
		ProfessionService:NoteRestored(player, profile.id)
	end)
	if outcome ~= "committed" then
		DataService:Refresh(player)
		tell(player, if outcome == "duplicate" then "Restoration.Already" else "Restoration.CouldNotSave", nil, "bad")
		return
	end
	tell(player, "Restoration.Done", { item = Identification.grantName(item.id), fee = fee }, "good")
	ProfessionService:Credit(player, "Restore", profile.id, key)
	sendWorkshop(player)
end

function GardenService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	ReceiptService = registry.ReceiptService
	ProfessionService = registry.ProfessionService
	BuildingService = registry.BuildingService
end

function GardenService:Start()
	Net.get("RequestGarden").OnServerEvent:Connect(onGarden)
	Net.get("RequestRestore").OnServerEvent:Connect(onRestore)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		harvesting[player] = nil
	end)
end

return GardenService
