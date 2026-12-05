--!strict
-- 0.48 WP06 favorites (flag Loot048; docs/audits/0.48/LOOT.md).
-- Owner of the save's `Experience.Favorites` (v34, C-OWN): uid -> true for
-- items held anywhere, "Feat:<id>" for earned collection achievements.
-- Rules: Shared/Util/FavoriteRules. A favorite is a mark only: it never
-- protects an item from death, arrest or settlement (no service reads it
-- there, PX04-51). It adds a confirmation before voluntary destructive
-- actions (client, Shared/Util/ItemCard.warnings) and keeps the item out of
-- bulk sales / salvage (BulkService via :Get).
--
-- Remote RequestFavorite(key: string?, on: boolean?) -> FavoriteSnapshot({ keys })
--   key nil = just re-send the snapshot. Validation: types -> range ->
--   RateLimit -> flag -> loaded -> rules (held / earned, the mark limit).
-- Stale marks (a uid no longer held, an achievement not earned) are pruned
-- when the profile loads. Unmarking also clears the 0.46 stash `fav` mark
-- (InventoryService:SetMark, the item owner), so the two never disagree.
-- Flag off: the remote is refused and the saved record is never touched.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local FavoriteRules = require(Shared.Util.FavoriteRules)
local CollectionRules = require(Shared.Util.CollectionRules)
local Util = script.Parent.Parent.Parent.Util
local ItemLedger = require(Util.ItemLedger)
local RateLimit = require(Util.RateLimit)

local FavoriteService = {}

local DataService: any
local InventoryService: any
local Notify = Net.get("Notify")
local Snapshot = Net.get("FavoriteSnapshot")
local canRequest = RateLimit.new(0.25)

local function enabled(): boolean
	return FeatureFlags.isEnabled("Loot048")
end

local function record(data: any): { [string]: boolean }?
	local experience = type(data) == "table" and data.Experience
	if type(experience) ~= "table" then
		return nil
	end
	if type(experience.Favorites) ~= "table" then
		experience.Favorites = {}
	end
	return experience.Favorites
end

-- Every uid this save holds anywhere (the ledger's authoritative locations).
function FavoriteService.heldUids(data: any): { [string]: boolean }
	local held: { [string]: boolean } = {}
	for _, at in ItemLedger.locations(data) do
		local item = at.item
		if type(item) == "table" and type(item.uid) == "string" then
			held[item.uid] = true
		end
	end
	return held
end

function FavoriteService.earned(data: any): { [string]: boolean }
	local earned: { [string]: boolean } = {}
	for _, achievement in CollectionRules.earnedAchievements(data) do
		earned[achievement.id] = true
	end
	return earned
end

local function send(player: Player, favorites: { [string]: boolean })
	Snapshot:FireClient(player, { keys = FavoriteRules.list(favorites) })
end

-- The player's marks (read-only copy; empty while the flag is off).
function FavoriteService:Get(player: Player): { [string]: boolean }
	if not enabled() then
		return {}
	end
	local favorites = record(DataService:GetData(player))
	return if favorites then table.clone(favorites) else {}
end

local function onRequest(player: Player, key: unknown, on: unknown)
	-- types -> range -> rate limit -> flag -> state -> rules
	if key ~= nil and not FavoriteRules.wellFormed(key) then
		return
	end
	if key ~= nil and typeof(on) ~= "boolean" then
		return
	end
	if not canRequest(player) or not enabled() then
		return
	end
	local data = DataService:GetData(player)
	local favorites = record(data)
	if not favorites then
		return
	end
	if key == nil then
		send(player, favorites)
		return
	end
	local ok, reason =
		FavoriteRules.set(favorites, key, on :: boolean, FavoriteService.heldUids(data), FavoriteService.earned(data))
	if not ok then
		Notify:FireClient(player, Text.get(`Favorite.Refused{reason or "NotHeld"}`), "bad")
		return
	end
	if on == false and InventoryService then
		InventoryService:SetMark(player, key :: string, "fav", false) -- the 0.46 stash mark, if any
	end
	send(player, favorites)
end

function FavoriteService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
end

function FavoriteService:Start()
	Net.get("RequestFavorite").OnServerEvent:Connect(onRequest)
	DataService:OnLoaded(function(player: Player, data: any)
		if not enabled() then
			return
		end
		local favorites = record(data)
		if favorites then
			FavoriteRules.prune(favorites, FavoriteService.heldUids(data), FavoriteService.earned(data))
			send(player, favorites)
		end
	end)
end

return FavoriteService
