--!strict
-- 0.47 E closure OB-E-24 (founder FA-0.47-02 / -05 / -07): the bible
-- `puzzle_cache` sources (Special_Acquisition_80, probability 1). Seven
-- mysterious relics lie concealed in a counted socket of their authored site
-- (Config/SpecialLoot047 path PuzzleCache: an overlay, never a new socket or
-- a generic grant). A searcher who solved the site's trigger secret
-- (ExploreRules.solved: the Exploration047 trail) finds it when they search
-- that container through LootService, after every normal access rule
-- (crime consent, break-in, Red / permit) has passed:
--   first find  once per account: receipt acq:<source> (Kind Acquisition,
--               Shared/Util/AcquisitionKeys) + durable claim CLAIM.<source>
--   lost again  after a death / arrest / unclaimed drop (Util/SecretCustody
--               owed mark) the same socket gives it back once per loss,
--               receipt reclaim:<socket>:<runId> (Kind SecretReclaim)
-- The item is physical expedition loot (extract to keep): into the bag,
-- else an owner-reserved drop (QA46-01); with neither, nothing is committed
-- and the player is told to make room. It spawns unidentified
-- (Config/Unidentified047, InventoryService:CreateLoot) until appraised.
-- Owns no save data (the claim map is Quests.ItemClaims, as for secrets).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Exploration = require(Shared.Config.Exploration047)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Identification = require(Shared.Util.Identification)
local ItemRules = require(Shared.Util.ItemRules)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local SpecialLoot = require(Util.SpecialLoot047)
local SecretCustody = require(Util.SecretCustody)

local PuzzleCacheService = {}
PuzzleCacheService.OptionalDependencies = { "ReservedDropService" }

export type Found = { id: string, c: string?, uid: string?, rarity: string, value: number, u: boolean? }

local DataService: any
local ReceiptService: any
local InventoryService: any
local ReservedDropService: any -- optional

local Notify = Net.get("Notify")

local function tell(player: Player, key: string, values: { [string]: any }?, tone: string?)
	Notify:FireClient(player, if values then Text.format(key, values) else Text.get(key), tone or "info")
end

local function holder(player: Player): (string) -> boolean
	return function(itemId: string): boolean
		return InventoryService:HoldsTemplate(player, itemId)
			or (ReservedDropService ~= nil and ReservedDropService:Holds(player, itemId))
	end
end

-- Called by LootService after a search passed every access rule. Returns
-- the finds that went into the bag (for the loot reveal), or nil.
function PuzzleCacheService:Search(player: Player, containerSocketId: string): { Found }?
	if not FeatureFlags.isEnabled("SpecialLoot047") then
		return nil
	end
	local entry = SpecialLoot.puzzleCache(containerSocketId)
	local data = entry and DataService:GetData(player)
	if not entry or not data or type(data.Run) ~= "table" or type(data.Run.Id) ~= "string" then
		return nil
	end
	local due = SecretCustody.puzzleDue(data, entry, holder(player))
	if not due then
		return nil -- the compartment stays concealed: an ordinary container
	end
	local toBag = InventoryService:GetFreeBagSlots(player) >= ItemRules.slotsOf({ id = entry.id })
	if not toBag and not (ReservedDropService ~= nil and ReservedDropService:CanDrop(player)) then
		tell(player, "PuzzleCache.BagFull", nil, "bad")
		return nil
	end
	local key, kind
	if due == "first" then
		key, kind = SecretCustody.puzzleReceipt(entry)
	else
		key, kind = SecretCustody.reclaimKey(entry.socket, data.Run.Id), SecretCustody.ReceiptKind
	end
	local granted = false
	local item: any = nil
	local outcome = ReceiptService:Claim(player, key, kind, function(save: any)
		if due == "first" then
			local claims = save.Quests and save.Quests.ItemClaims
			if type(claims) == "table" and claims[SecretCustody.puzzleClaimKey(entry)] == true then
				return -- the durable claim already holds it (receipt pruned)
			end
			SecretCustody.recordPuzzleClaim(save, entry)
		else
			SecretCustody.settleOwed(save, { entry.id })
		end
		if toBag then
			item = InventoryService:CreateIntoBag(player, entry.id)
			assert(item, "puzzle cache relic does not fit the bag")
		end
		granted = true
	end)
	if outcome == "rejected" then
		tell(player, "Explore.CouldNotSave", nil, "bad")
		return nil
	elseif outcome == "duplicate" or not granted then
		return nil
	end
	local secret = Exploration.SecretById[entry.requires]
	tell(
		player,
		if due == "first" then "PuzzleCache.Opened" else "PuzzleCache.Recovered",
		{ name = if secret then secret.name else entry.requires },
		"good"
	)
	tell(player, "Explore.RewardDelivered", { item = Identification.grantName(entry.id) }, "good")
	if not toBag then
		ReservedDropService:Drop(player, entry.id, nil, nil, "PuzzleCache")
		return nil
	end
	return {
		{
			id = entry.id,
			uid = item and item.uid,
			rarity = ItemRules.rarityOf({ id = entry.id }),
			value = if item then ItemRules.sellPrice(item) or 0 else 0,
			u = if item and Identification.isUnidentified(item) then true else nil,
		},
	}
end

function PuzzleCacheService:Init(registry)
	DataService = registry.DataService
	ReceiptService = registry.ReceiptService
	InventoryService = registry.InventoryService
	ReservedDropService = registry.ReservedDropService
end

function PuzzleCacheService:Start() end

return PuzzleCacheService
