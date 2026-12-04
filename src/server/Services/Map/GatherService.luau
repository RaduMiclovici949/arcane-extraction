--!strict
-- 0.47 F professions: gathering (Config/Gathering047, flag Gathering047; pure
-- rules Util/GatherRules; docs/audits/0.47/F/PROFESSIONS.md).
--   * Nodes: the 143 bible gather nodes stand in the `work` room of their
--     commission site GDE.Site.<district>.3, built when that site is built
--     (its "<site>.work" anchor, Util/ExploreWorld; no site, no node, no
--     substitute: FA-0.47-02). Shared by the server: one gather empties the
--     node for its bible respawn_seconds. Each spawn seeds its sample quality
--     (the item condition code) from the server Random.
--   * Work sources: the 26 bible `work_or_gather` acquisitions stand in the
--     work room of the public site GDE.Site.<district>.2, with their extra
--     conditions (GatherRules.workRefusal). One item per committed instance
--     (ReceiptService, acqwork:<source>:<instance>), then it rests.
--   * Prompt hold = the base time x the gear stat gatherTime (Prompts
--     holdKind "Gather", OB-F-23: the gatherer's brooch is 18 % shorter).
--   * Access (GatherRules.access): a commission site is lawful with a
--     district permit / active district commission (LootService:HasCommission);
--     otherwise a Ghost confirms theft (CrimeConsentService:Commit) and turns
--     Red first; the Watch never gathers. Work sources are public: lawful.
--   * The item goes into the bag (run loot); a full bag gathers nothing and
--     the node stays. Profession xp (ProfessionService: Herbalism, or
--     Restoration for a maintenance task) follows the committed gather.
-- Greybox per node: a coloured block (green node / blue work source) signed
-- with its item; drop-in art: ServerStorage.GatherAssets.<item id> (FA-0.47-08).
-- Nothing is saved here (receipts belong to ReceiptService).

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Gathering = require(Shared.Config.Gathering047)
local Exploration = require(Shared.Config.Exploration047)
local Items = require(Shared.Config.Items)
local Rarity = require(Shared.Config.Rarity)
local MapTags = require(Shared.Util.MapTags)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local ItemRules = require(Shared.Util.ItemRules)
local AcquisitionKeys = require(Shared.Util.AcquisitionKeys)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Events047 = require(Shared.Config.Events047)
local Util = script.Parent.Parent.Parent.Util
local Clock = require(Util.Clock)
local Build = require(Util.Build)
local Prompts = require(Util.Prompts)
local GatherRules = require(Util.GatherRules)

local GatherService = {}

local RaidService: any
local StateService: any
local CrimeConsentService: any
local InventoryService: any
local ReceiptService: any
local CombatService: any
local LootService: any
local WorldService: any
local ProfessionService: any

local Notify = Net.get("Notify")
local rng = Random.new()

local NODE_COLOR = Color3.fromRGB(90, 150, 90)
local WORK_COLOR = Color3.fromRGB(110, 140, 170)
local ASSET_FOLDER = "GatherAssets" -- FA-0.47-08 drop-in art (Model named by the item id)

type Spot = {
	key: string, -- node id or work trigger id
	part: BasePart,
	prompt: ProximityPrompt,
	ready: boolean,
	quality: string, -- seeded at spawn
	instance: string, -- server instance id of this spawn
	busy: boolean,
	art: Model?, -- FA-0.47-08 drop-in art (ServerStorage.GatherAssets.<item id>)
}

local folder: Folder? = nil
local spots: { [string]: Spot } = {}
local eventsHere: { [string]: { [string]: boolean } } = {} -- district -> running instance ids

local function enabled(): boolean
	return FeatureFlags.isEnabled(Gathering.Flag)
end

local function tell(player: Player, key: string, args: { [string]: any }?, tone: string)
	Notify:FireClient(player, if args then Text.format(key, args) else Text.get(key), tone)
end

local function itemName(id: string): string
	local template = (Items :: any)[id]
	return if template then template.displayName else id
end

local function respawn(spot: Spot)
	spot.ready = true
	spot.busy = false
	spot.quality = GatherRules.quality(rng)
	spot.instance = HttpService:GenerateGUID(false)
	spot.part.Transparency = if spot.art then 1 else 0
	if spot.art then
		spot.art.Parent = spot.part
	end
	spot.prompt.Enabled = true
end

local function rest(spot: Spot, seconds: number)
	spot.ready = false
	spot.part.Transparency = if spot.art then 1 else 0.8
	if spot.art then
		spot.art.Parent = nil -- picked: the drop-in art is gone until the respawn
	end
	spot.prompt.Enabled = false
	task.delay(seconds, respawn, spot)
end

local function siteRoom(siteId: string): any?
	local site = Exploration.SiteById[siteId]
	for _, room in site and site.rooms or {} do
		if room.id == Gathering.Room then
			return room
		end
	end
	return nil
end

-- Common state checks; returns a refusal key or nil.
local function stateRefusal(player: Player, spot: Spot): string?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not enabled() or not humanoid or humanoid.Health <= 0 or not RaidService:IsInRun(player) then
		return "Gather.CantNow"
	end
	if RaidService:IsPolice(player) or StateService:IsPolice(player) then
		return "Gather.WatchDoesNot"
	end
	if not spot.ready or spot.busy then
		return "Gather.Resting"
	end
	return nil
end

-- Credits the committed gather and tells the player what they got.
local function finish(player: Player, spot: Spot, source: string, target: string, item: any)
	local show = ProfessionService ~= nil and ProfessionService:ShowsQuality(player, source)
	if show then
		local condition = Rarity.ConditionByCode[item.c or "F"]
		tell(player, "Gather.GotQuality", { item = itemName(item.id), quality = condition or tostring(item.c) }, "good")
	else
		tell(player, "Gather.Got", { item = itemName(item.id) }, "good")
	end
	if ProfessionService then
		ProfessionService:Credit(player, source, target, `gather:{spot.key}:{spot.instance}`)
	end
end

local function onNode(player: Player, node: Gathering.Node)
	local spot = spots[node.id]
	if not spot then
		return
	end
	local reason = stateRefusal(player, spot)
	if reason then
		tell(player, reason, nil, "info")
		return
	end
	local site = Exploration.SiteById[node.site]
	local access = GatherRules.access(site and site.access or "commission", {
		police = false,
		red = StateService:IsRed(player),
		ghost = StateService:IsGhost(player),
		permit = LootService ~= nil and LootService:HasCommission(player, node.district),
	})
	if access == "refused" then
		tell(player, "Gather.NeedsPermit", nil, "bad")
		return
	end
	if InventoryService:GetFreeBagSlots(player) < ItemRules.slotsOf({ id = node.item }) then
		tell(player, "Gather.BagFull", nil, "bad")
		return
	end
	if access == "crime" and not CrimeConsentService:Commit(player, "theft", "gathered at a commission site") then
		return -- the theft warning was shown; nothing taken
	end
	spot.busy = true
	local item = InventoryService:CreateIntoBag(player, node.item, spot.quality)
	if not item then
		spot.busy = false
		tell(player, "Gather.BagFull", nil, "bad")
		return
	end
	rest(spot, node.respawn)
	finish(player, spot, "Gather", node.id, item)
end

local function onWork(player: Player, work: Gathering.Work)
	local spot = spots[work.id]
	if not spot then
		return
	end
	local reason = stateRefusal(player, spot)
	if reason then
		tell(player, reason, nil, "info")
		return
	end
	local here = eventsHere[work.district]
	reason = GatherRules.workRefusal(work, {
		now = Clock.now(),
		weather = workspace:GetAttribute("Weather") :: any,
		eventHere = here ~= nil and next(here) ~= nil,
		sinceDamage = os.clock() - (if CombatService then CombatService:GetLastDamagedAt(player) else 0),
	})
	if reason then
		tell(player, reason, nil, "info")
		return
	end
	if InventoryService:GetFreeBagSlots(player) < ItemRules.slotsOf({ id = work.item }) * work.quantity then
		tell(player, "Gather.BagFull", nil, "bad")
		return
	end
	local key, kind = AcquisitionKeys.forWork(work.source, spot.instance)
	if not key then
		return
	end
	spot.busy = true
	local made: { any } = {}
	local outcome = ReceiptService:Claim(player, key, kind, function()
		for _ = 1, work.quantity do
			local item = InventoryService:CreateIntoBag(player, work.item, spot.quality)
			assert(item, "work source item does not fit the bag")
			table.insert(made, item)
		end
	end)
	if outcome ~= "committed" or #made == 0 then
		spot.busy = false
		tell(player, if outcome == "duplicate" then "Gather.Resting" else "Gather.CouldNotSave", nil, "bad")
		return
	end
	rest(spot, Gathering.WorkRespawn)
	finish(player, spot, GatherRules.workTrack(work), work.id, made[1])
end

local function place(
	key: string,
	item: string,
	at: Vector3,
	color: Color3,
	label: string,
	hold: number,
	kind: string?
): Spot
	local parent = folder
	if not parent then
		local f = Instance.new("Folder")
		f.Name = "Gathering"
		f.Parent = workspace
		folder = f
		parent = f
	end
	local part = Build.part(
		parent :: Folder,
		key,
		Vector3.new(1.6, 1.6, 1.6),
		CFrame.new(at + Vector3.new(0, 0.8, 0)),
		color,
		Enum.Material.Grass
	)
	part:SetAttribute("GatherId", key)
	part:SetAttribute("GatherItem", item)
	-- FA-0.47-08: drop-in art replaces the greybox (a Model named by the item id
	-- in ServerStorage.GatherAssets, pivot = its base centre)
	local assets = ServerStorage:FindFirstChild(ASSET_FOLDER)
	local template = assets and assets:FindFirstChild(item)
	local art: Model? = nil
	if template and template:IsA("Model") then
		art = template:Clone()
		local model = art :: Model
		model:PivotTo(CFrame.new(at))
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
			end
		end
		model.Parent = part
		part.Transparency = 1
	end
	Build.sign(part, label, color, { maxDistance = 30 })
	local prompt = Prompts.create(part, {
		actionText = Text.get("Gather.Action"),
		objectText = label,
		holdDuration = hold,
		maxDistance = Gathering.Reach,
		keyCode = Enum.KeyCode.E,
		holdKind = kind,
	})
	local spot: Spot = {
		key = key,
		part = part,
		prompt = prompt,
		ready = true,
		busy = false,
		quality = GatherRules.quality(rng),
		instance = HttpService:GenerateGUID(false),
		art = art,
	}
	spots[key] = spot
	return spot
end

local function buildSite(siteId: string)
	local room = siteRoom(siteId)
	if not room then
		return
	end
	-- nodes stand along the wall side of the work room (x/z = -1/3 of its width)
	local side = if room.size.Z >= room.size.X
		then Vector3.new(-room.size.X / 3, 0, 0)
		else Vector3.new(0, 0, -room.size.Z / 3)
	local nodes = Gathering.NodesBySite[siteId]
	if nodes then
		local offsets = GatherRules.layout(room.size, #nodes)
		for index, node in nodes do
			if not spots[node.id] then
				local spot = place(
					node.id,
					node.item,
					room.at + side + offsets[index],
					NODE_COLOR,
					Text.format("Gather.NodeSign", { item = itemName(node.item) }),
					Gathering.GatherSeconds,
					"Gather"
				)
				Prompts.onTriggered(spot.prompt, function(player)
					onNode(player, node)
				end)
			end
		end
	end
	local work = Gathering.WorkBySite[siteId]
	if work and not spots[work.id] then
		local spot = place(
			work.id,
			work.item,
			room.at + side,
			WORK_COLOR,
			Text.format("Gather.WorkSign", { item = itemName(work.item), how = work.text }),
			if work.task then Gathering.TaskSeconds else Gathering.GatherSeconds,
			if work.task then nil else "Gather"
		)
		Prompts.onTriggered(spot.prompt, function(player)
			onWork(player, work)
		end)
	end
end

local function onAnchor(instance: Instance)
	local id = instance:GetAttribute("Anchor")
	if type(id) ~= "string" or not instance:IsDescendantOf(workspace) then
		return
	end
	local site = string.match(id, "^(.+)%.work$")
	if site and (Gathering.NodesBySite[site] or Gathering.WorkBySite[site]) then
		buildSite(site)
	end
end

local function onEvent(eventId: string, instanceId: string, _phase: number, state: string)
	local def = Events047.ById[eventId]
	local district = def and def.district
	if not district then
		return
	end
	if state == "started" then
		eventsHere[district] = eventsHere[district] or {}
		eventsHere[district][instanceId] = true
	elseif state == "ended" and eventsHere[district] then
		eventsHere[district][instanceId] = nil
	end
end

-- The spots standing in this map (tests, Studio checks): id -> part.
function GatherService:Spots(): { [string]: BasePart }
	local out = {}
	for key, spot in spots do
		out[key] = spot.part
	end
	return out
end

function GatherService:Init(registry)
	RaidService = registry.RaidService
	StateService = registry.StateService
	CrimeConsentService = registry.CrimeConsentService
	InventoryService = registry.InventoryService
	ReceiptService = registry.ReceiptService
	CombatService = registry.CombatService
	LootService = registry.LootService
	WorldService = registry.WorldService
	ProfessionService = registry.ProfessionService
end

function GatherService:Start()
	if not enabled() then
		return
	end
	if WorldService and FeatureFlags.isEnabled("WorldEvents047") then
		WorldService:OnEvent047(onEvent)
	end
	CollectionService:GetInstanceAddedSignal(MapTags.Anchor):Connect(onAnchor)
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		onAnchor(part)
	end
end

return GatherService
