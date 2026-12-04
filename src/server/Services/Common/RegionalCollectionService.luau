--!strict
-- 0.47 G03 regional collections, completion achievements and legendary
-- journeys (Collections047 flag; off = nothing is paid or sent, saved
-- records stay untouched). Data: Config/Collections047; rules (discovery
-- vs custody, live denominator, journey facts): Shared/Util/CollectionRules.
-- No save field of its own: it reads the records other owners keep (Grimoire
-- via ProgressionService, Unlocks via UnlockService, Quests.Done, Research.Done,
-- Receipts) and pays through them.
--
--   * Milestones (bible 25 / 50 / 100 %): ReceiptService:Claim
--     "coll:<collection>:<pct>" grants the title cosmetic (and at 100 % the
--     display plaque unlock "Plaque_<collection>") plus the permanent marker
--     "Collection_<collection>_<pct>": paid once ever, never revoked.
--   * Completion achievements: "collach:<id>" -> the title + plaque, marker
--     "Feat047_<id>". The 23 baseline achievements (AchievementService) are
--     untouched.
--   * Legendary journeys: every step reads its verified fact (quest done,
--     boss challenge title, collection percent, deep route final stage receipt,
--     research done). A deep route fact is latched ("LegendStep_<id>_<n>")
--     when seen, because route receipts are run-scoped and pruned after a week.
--     "legend:<id>" -> the journey title + marker "Legend_<id>" (journal),
--     only after the journey's finale scene (0.47 H OB-G-26: the marker
--     "LegendFinale_<id>", performed at its authored site by
--     Services/Map/JourneyFinaleService).
--   Rewards are titles and recognition only: no item, no power.
--   Privacy: progress goes to its owner only; titles show only when worn
--   (UnlockService), inspect follows the existing Social privacy rules.
--
-- Remotes: RequestCollections() -> CollectionSnapshot (owner only, rate limited).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Collections = require(Shared.Config.Collections047)
local Cosmetics = require(Shared.Config.Cosmetics)
local CollectionRules = require(Shared.Util.CollectionRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local RegionalCollectionService = {}

local DataService: any
local ReceiptService: any
local UnlockService: any
local ProgressionService: any
local RaidService: any
local InventoryService: any

local Notify = Net.get("Notify")
local Snapshot = Net.get("CollectionSnapshot")
local canRequest = RateLimit.new(2)

local FLUSH_SECONDS = 2
-- quests / research / deep routes change without a Grimoire event: re-check
-- this often anyway [DEFAULT] (0.47 autonomous design)
local RECHECK_SECONDS = 30
local dirty: { [Player]: boolean } = {}
local lastCheck: { [Player]: number } = {}

local function enabled(): boolean
	return FeatureFlags.isEnabled("Collections047")
end

local function titleName(cosmeticId: string): string
	local def = Cosmetics[cosmeticId]
	return if def then def.displayName else cosmeticId
end

-- Template ids the player holds right now (shown, never counted).
local function custodyOf(player: Player): { [string]: boolean }
	local held: { [string]: boolean } = {}
	for _, item in InventoryService:GetStash(player) or {} do
		held[item.id] = true
	end
	for _, slot in (InventoryService:GetEquipped(player) or {}) :: { [any]: any } do
		if type(slot) == "table" and type(slot.id) == "string" then
			held[slot.id] = true
		elseif type(slot) == "table" then
			for _, item in slot do
				if type(item) == "table" and type(item.id) == "string" then
					held[item.id] = true
				end
			end
		end
	end
	return held
end

-- One payment: receipt + grants + marker in one claim; notify after commit.
local function pay(player: Player, receipt: string, grants: { string }, marker: string, message: string): boolean
	local outcome = ReceiptService:Claim(player, receipt, Collections.ReceiptKind, function()
		for _, unlockId in grants do
			UnlockService:Grant(player, unlockId)
		end
		UnlockService:Grant(player, marker)
	end)
	if outcome == "committed" then
		Notify:FireClient(player, message, "good")
		return true
	end
	return false
end

-- Pays everything due for this player (exposed for tests). Returns how many
-- payments committed now.
function RegionalCollectionService:Evaluate(player: Player): number
	local data = DataService:GetData(player)
	if not enabled() or not data or type(data.Unlocks) ~= "table" then
		return 0
	end
	local paid = 0
	-- latch the verified deep route facts first (journey steps)
	for _, journey in Collections.Journeys do
		for _, index in CollectionRules.deepToLatch(data, journey) do
			UnlockService:Grant(player, CollectionRules.deepLatch(journey.id, index))
		end
	end
	for _, collection in Collections.Collections do
		for _, milestone in CollectionRules.dueMilestones(data, collection) do
			local grants = { `Cosmetic_{milestone.title}` }
			if milestone.plaque then
				table.insert(grants, CollectionRules.plaqueId(collection.id))
			end
			local message = Text.format("Collections.Milestone", {
				name = collection.name,
				pct = milestone.pct,
				title = titleName(milestone.title),
			})
			if
				pay(
					player,
					CollectionRules.milestoneReceipt(collection.id, milestone.pct),
					grants,
					CollectionRules.milestoneMarker(collection.id, milestone.pct),
					message
				)
			then
				paid += 1
			end
		end
	end
	for _, achievement in CollectionRules.dueAchievements(data) do
		local grants = { `Cosmetic_{achievement.title}`, CollectionRules.plaqueId(achievement.collection) }
		local message = Text.format("Collections.Achievement", { name = achievement.displayName })
		if
			pay(
				player,
				CollectionRules.achievementReceipt(achievement.id),
				grants,
				CollectionRules.achievementMarker(achievement.id),
				message
			)
		then
			paid += 1
		end
	end
	for _, journey in CollectionRules.dueJourneys(data) do
		local message = Text.format("Collections.Journey", { name = journey.name, title = titleName(journey.title) })
		if
			pay(
				player,
				CollectionRules.journeyReceipt(journey.id),
				{ `Cosmetic_{journey.title}` },
				CollectionRules.journeyMarker(journey.id),
				message
			)
		then
			paid += 1
		end
	end
	return paid
end

function RegionalCollectionService:Send(player: Player)
	local data = DataService:GetData(player)
	if not enabled() or not data then
		return
	end
	Snapshot:FireClient(player, CollectionRules.snapshot(data, custodyOf(player)))
end

local function flush(player: Player, now: number)
	if not dirty[player] and now - (lastCheck[player] or 0) < RECHECK_SECONDS then
		return
	end
	local changed = dirty[player] == true
	dirty[player] = nil
	lastCheck[player] = now
	local paid = RegionalCollectionService:Evaluate(player)
	if changed or paid > 0 then
		RegionalCollectionService:Send(player)
	end
end

local function onRequest(player: Player)
	-- no arguments (types / range: nothing to read); rate limit; state
	if not canRequest(player) or not enabled() or not DataService:GetData(player) then
		return
	end
	dirty[player] = true
end

function RegionalCollectionService:Init(registry)
	DataService = registry.DataService
	ReceiptService = registry.ReceiptService
	UnlockService = registry.UnlockService
	ProgressionService = registry.ProgressionService
	RaidService = registry.RaidService
	InventoryService = registry.InventoryService
end

function RegionalCollectionService:Start()
	if not enabled() then
		return
	end
	Net.get("RequestCollections").OnServerEvent:Connect(onRequest)
	ProgressionService:OnGrimoireChanged(function(player: Player)
		dirty[player] = true
	end)
	DataService:OnLoaded(function(player: Player)
		dirty[player] = true
	end)
	RaidService:OnRunEnded(function(player: Player)
		dirty[player] = true -- deep route receipts, quests settled by the run
	end)
	RaidService:OnStatChanged(function(player: Player)
		dirty[player] = true
	end)
	Players.PlayerRemoving:Connect(function(player)
		dirty[player], lastCheck[player] = nil, nil
	end)
	task.spawn(function()
		while true do
			task.wait(FLUSH_SECONDS)
			local now = os.clock()
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(function()
					flush(player, now)
				end)
				if not ok then
					warn(`[RegionalCollectionService] {player.Name}: {err}`)
				end
			end
		end
	end)
end

return RegionalCollectionService
