--!strict
-- 0.47 F professions (Neighborhood, flag Professions047; docs/audits/0.47/F/
-- PROFESSIONS.md): the hub's public garden (site GDE.Site.<R>.HOME.5, station
-- PublicGarden), the home Greenhouse (station Greenhouse: the player's own
-- Greenhouse room, Util/PropertyRooms) and the Maintenance court (site
-- GDE.Site.<R>.HOME.9, station MaintenanceCourt: restoration practice on
-- stash items of that hub's region). Pure rules: Shared/Util/GardenRules,
-- Shared/Util/RestorationRules. The plantings live in Professions.Garden
-- (owner ProfessionService).
--   RequestGarden(action, slot, profileId?)
--     "Plant"   types -> range -> rate limit -> reach of that garden's
--               station -> GardenRules.plantRefusal -> ONE stash Transact takes
--               the seed (owned legal reagent), then ProfessionService:Plant
--     "Harvest" one slot per request, per-player lock -> ProfessionService
--               :TakeHarvest empties the ripe slot, the yield (min(harvest,
--               cap)) goes to the stash (Deliver: stash or recovery inbox);
--               growth is on the server clock, offline too, never doubled
--     "Court"   opens the Maintenance court window (ServiceDeskStock)
--   RequestRestore(profileId, uid) (Neighborhood): one condition grade on the
--     stash item (same UID) for the inputs + fee, one Transact in the
--     restoration receipt (RestorationRules).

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

local Notify = Net.get("Notify")
local Stock = Net.get("ServiceDeskStock")
local canAct = RateLimit.new(0.4)
local harvesting: { [Player]: boolean } = {}

GardenService.Stations = table.freeze({
	public = "PublicGarden",
	home = "Greenhouse",
	court = "MaintenanceCourt",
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

local function hubRegion(): string
	return string.sub(PlaceInfo.neighborhoodId() or "H.HOME", 1, 1)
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

local function whereOf(slot: string): string?
	if GardenRules.slotAt(slot, "public") then
		return "public"
	elseif GardenRules.slotAt(slot, "home") then
		return "home"
	end
	return nil
end

local function plant(player: Player, slot: string, profileId: string)
	local where = whereOf(slot)
	local profile = Gardening.ById[profileId]
	local data = DataService:GetData(player)
	if not where or not profile or not data then
		return
	end
	if not near(player, GardenService.Stations[where]) then
		tell(player, "Garden.TooFar", nil, "info")
		return
	end
	local reason = GardenRules.plantRefusal(ProfessionService:Garden(player), slot, profileId, {
		where = where,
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
	local where = whereOf(slot)
	if not where or harvesting[player] then
		return
	end
	if not near(player, GardenService.Stations[where]) then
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

local function sendCourt(player: Player)
	local region = hubRegion()
	local gold = DataService:GetGold(player)
	local rows = {}
	for _, item in InventoryService:GetStash(player) do
		local profile = Restoration.ByItem[item.id]
		if profile and profile.region == region then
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
		where = "court",
		site = Text.format("Ui.Professions.CourtTitle", { region = region }),
		sinks = {},
		restore = rows,
		profile = nil,
	})
end

local function onGarden(player: Player, action: unknown, slot: unknown, profileId: unknown)
	-- types -> range
	if type(action) ~= "string" or (action ~= "Court" and (type(slot) ~= "string" or #slot > 16)) then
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
	elseif action == "Court" then
		if near(player, GardenService.Stations.court) then
			sendCourt(player)
		else
			tell(player, "Garden.TooFar", nil, "info")
		end
	end
end

local function onRestore(player: Player, profileId: unknown, uid: unknown)
	if type(profileId) ~= "string" or type(uid) ~= "string" or #uid > 64 then
		return
	end
	local profile = Restoration.ById[profileId]
	if not profile or not canAct(player) or not enabled() then
		return
	end
	if profile.region ~= hubRegion() or not near(player, GardenService.Stations.court) then
		tell(player, "Garden.TooFar", nil, "info")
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
	sendCourt(player)
end

function GardenService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	ReceiptService = registry.ReceiptService
	ProfessionService = registry.ProfessionService
end

function GardenService:Start()
	Net.get("RequestGarden").OnServerEvent:Connect(onGarden)
	Net.get("RequestRestore").OnServerEvent:Connect(onRestore)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		harvesting[player] = nil
	end)
end

return GardenService
