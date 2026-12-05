--!strict
-- The Grimoire collection at runtime (0.46 M9.7, M9.8, CC.8, FD42.44,
-- WS.49, FD42.28.c). ProgressionService owns the save's Grimoire map; this
-- service turns legitimate encounters into entry states through its API,
-- pays chapter milestones once and sends the player's GrimoireSnapshot.
-- Chapters, rewards: Config/Grimoire. Rules: Shared/Util/GrimoireRules.
--
--   entry            Discovered (false) when      Catalogued (true) when
--   item             picked up / owned            extracted with it (ProgressionService
--                                                 settlement) or extracted wearing it
--   enemy            you damage one / see one     you defeat one / your hits landed
--                    prepare an attack (047)      on one that was defeated (0.47 E01)
--   region           you start a run in it        you extract from it
--   quest            accepted                     completed            (derived)
--   feat             its stat has started         earned               (derived)
--   secret           -                            recorded in the Atlas (derived)
--   spell            cast on an expedition        mastery rank >= SpellCatalogueRank (derived)
--   world event      it runs during your run      you contributed to it
--
-- 0.48 ED-0.48-01 (unflagged correctness fix): chapter % and milestones count
-- only LIVE entries (Shared/Util/GrimoireLive); the snapshot carries the flag
-- values (`liveFlags`) so the client lists and counts the same set.
-- Milestones (25/50/75/100 % catalogued): ReceiptService:Claim with key
-- "grimoire:<chapter>:<pct>:v<version>"; apply grants the reward and the
-- permanent "Grimoire_<chapter>_<pct>" unlock, which is what stops any later
-- version (bigger denominator) from paying it again. Nothing is revoked.
-- Whole Grimoire (0.47 G seams, OB-G-51): every chapter's 100 % milestone
-- paid -> Progression.ShardsGrimoireComplete Aether Shards once ever
-- (ProgressionService:GrantShards "grimoire:complete" + marker
-- "Grimoire_Complete" in the same claim).
-- RequestGrimoire(): re-send the snapshot (rate limited).
-- 0.47 E01 Bestiary journal (Config/Bestiary047): an enemy model counts for
-- "Enemy:<EnemyType>" and "Enemy:<AuthoredEnemyId>" (catalog enemies H.E1 ...).
-- Bosses lane seam: BestiaryObserved / BestiaryVerified(player, subjectId)
-- act once the subject's entry is live (counted in the chapter).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Grimoire = require(Shared.Config.Grimoire)
local Text = require(Shared.Util.Text)
local Cosmetics = require(Shared.Config.Cosmetics)
local Progression = require(Shared.Config.Progression)
local GrimoireRules = require(Shared.Util.GrimoireRules)
local GrimoireLive = require(Shared.Util.GrimoireLive)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local StableIds = require(Shared.Util.StableIds)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local GrimoireService = {}
GrimoireService.OptionalDependencies =
	{ "LootService", "SpellService", "AchievementService", "QuestService", "AIService" }

local DataService: any
local ProgressionService: any
local InventoryService: any
local RaidService: any
local ReceiptService: any
local UnlockService: any
local CombatService: any
local LootService: any -- Map
local SpellService: any
local AchievementService: any
local QuestService: any
local AIService: any -- Map (0.47 E01 Bestiary hooks)

local Notify = Net.get("Notify")
local Snapshot = Net.get("GrimoireSnapshot")
local canRequest = RateLimit.new(2)

local FLUSH_SECONDS = 2
local DERIVE_SECONDS = 20
local dirty: { [Player]: boolean } = {}
local scanItems: { [Player]: boolean } = {}
local lastDerive: { [Player]: number } = {}

local function known(key: string): boolean
	return Grimoire.ChapterOf[key] ~= nil
end

local function discover(player: Player, key: string)
	if known(key) then
		ProgressionService:DiscoverEntry(player, key)
	end
end

-- 0.47 E01: the Bestiary entries an enemy model stands for.
local function enemyKeys(model: Instance?): { string }
	local keys: { string } = {}
	if not model then
		return keys
	end
	for _, attribute in { "EnemyType", "AuthoredEnemyId" } do
		local id = model:GetAttribute(attribute)
		local key = if type(id) == "string" then `Enemy:{id}` else nil
		if key and known(key) and not table.find(keys, key) then
			table.insert(keys, key)
		end
	end
	return keys
end

local function regionKey(mapId: string?): string?
	local region = mapId and StableIds.region(mapId)
	return if region then `Place:{region}` else nil
end

-- Template ids of everything in an Equipped table (spell slots are a list).
local function equippedIds(equipped: any): { string }
	local ids: { string } = {}
	for _, slot in (equipped or {}) :: { [any]: any } do
		if type(slot) == "table" and type(slot.id) == "string" then
			table.insert(ids, slot.id)
		elseif type(slot) == "table" then
			for _, item in slot do
				if type(item) == "table" and type(item.id) == "string" then
					table.insert(ids, item.id)
				end
			end
		end
	end
	return ids
end

-- Owned items are encountered items (stash, equipped, bag).
local function scanOwned(player: Player)
	for _, item in InventoryService:GetStash(player) do
		discover(player, item.id)
	end
	for _, item in InventoryService:GetCarried(player) do
		discover(player, item.id)
	end
	for _, id in equippedIds(InventoryService:GetEquipped(player)) do
		discover(player, id)
	end
end

local function rewardText(chapter: Grimoire.Chapter, milestone: Grimoire.Milestone, gold: number): string
	local parts: { string } = {}
	if gold > 0 then
		table.insert(parts, `{gold} gold`)
	end
	if milestone.emblem then
		table.insert(parts, `the {chapter.displayName} emblem`)
	end
	if milestone.cosmetic then
		table.insert(parts, Cosmetics[chapter.cosmetic].displayName)
	end
	if milestone.title then
		table.insert(parts, `title "{Cosmetics[chapter.title].displayName}"`)
	end
	if milestone.trophy then
		table.insert(parts, "a trophy for your wall")
	end
	return table.concat(parts, ", ")
end

-- Pays every reached milestone once (M9.8).
local function payMilestones(player: Player, data: any)
	for _, chapter in Grimoire.Chapters do
		local due = GrimoireRules.due(chapter, data.Grimoire, function(markerId: string): boolean
			return data.Unlocks[markerId] == true
		end)
		for _, milestone in due do
			local gold = if milestone.gold then GrimoireRules.goldFor(data.Level or 1) else 0
			local outcome = ReceiptService:Claim(
				player,
				GrimoireRules.receiptKey(chapter, milestone.pct),
				"Grimoire",
				function()
					if gold > 0 and not DataService:AddGold(player, gold) then
						error("gold refused")
					end
					for _, unlockId in GrimoireRules.unlocksOf(chapter, milestone) do
						UnlockService:Grant(player, unlockId)
					end
					UnlockService:Grant(player, GrimoireRules.markerId(chapter.id, milestone.pct))
				end
			)
			if outcome == "committed" then
				Notify:FireClient(
					player,
					Text.format("Grimoire.GrimoireCatalogued", {
						displayName = chapter.displayName,
						pct = milestone.pct,
						rewardText = rewardText(chapter, milestone, gold),
					}),
					"good"
				)
			end
		end
	end
end

-- 0.47 G seams (OB-G-51): the whole Grimoire at 100 % (every chapter's 100 %
-- milestone paid) grants Progression.ShardsGrimoireComplete earned Aether
-- Shards once ever: one receipt (shards:grimoire:complete) + the permanent
-- marker Grimoire_Complete, all or nothing. Never on partial completion.
local function payComplete(player: Player, data: any): boolean
	if
		type(data.Unlocks) ~= "table"
		or data.Unlocks[GrimoireRules.CompleteMarker]
		or not GrimoireRules.complete(data.Unlocks)
	then
		return false
	end
	return ProgressionService:GrantShards(
		player,
		GrimoireRules.CompleteShardKey,
		Progression.ShardsGrimoireComplete,
		Text.get("Grimoire.CompleteShardWhy"),
		GrimoireRules.CompleteMarker
	)
end

-- 0.48 ED-0.48-01: the flag values the live denominator reads, so the client
-- lists and counts exactly the entries the server pays milestones on.
local function liveFlags(): { [string]: boolean }
	local values: { [string]: boolean } = {}
	for _, flag in GrimoireLive.flags() do
		values[flag] = FeatureFlags.isEnabled(flag)
	end
	return values
end

local function send(player: Player, data: any)
	Snapshot:FireClient(player, {
		liveFlags = liveFlags(),
		entries = data.Grimoire,
		dates = GrimoireRules.dates(data),
		paid = GrimoireRules.paid(data.Unlocks),
		mastery = (type(data.Extras) == "table" and data.Extras.Mastery) or {},
		lineage = (type(data.Identity) == "table" and data.Identity.Lineage) or "",
		level = data.Level or 1,
	})
end

local function flush(player: Player, now: number)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	if scanItems[player] then
		scanItems[player] = nil
		scanOwned(player) -- marks dirty through OnGrimoireChanged
	end
	if dirty[player] or now - (lastDerive[player] or 0) >= DERIVE_SECONDS then
		lastDerive[player] = now
		ProgressionService:MergeGrimoire(player, GrimoireRules.derive(data))
	end
	if dirty[player] then
		dirty[player] = nil
		payMilestones(player, data)
		payComplete(player, data)
		send(player, data)
	end
end

-- Exposed for tests: pays the whole-Grimoire shards if due (OB-G-51).
function GrimoireService:PayComplete(player: Player): boolean
	local data = DataService:GetData(player)
	return data ~= nil and payComplete(player, data)
end

function GrimoireService:Init(registry)
	DataService = registry.DataService
	ProgressionService = registry.ProgressionService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
	ReceiptService = registry.ReceiptService
	UnlockService = registry.UnlockService
	CombatService = registry.CombatService
	LootService = registry.LootService
	SpellService = registry.SpellService
	AchievementService = registry.AchievementService
	QuestService = registry.QuestService
	AIService = registry.AIService
end

-- Bosses lane seam (0.47 E02): a player observed / verifiably contributed to
-- a boss (or any Bestiary subject). No-op until that entry is live.
function GrimoireService:BestiaryObserved(player: Player, subjectId: string)
	discover(player, `Enemy:{subjectId}`)
end

function GrimoireService:BestiaryVerified(player: Player, subjectId: string)
	local key = `Enemy:{subjectId}`
	if known(key) then
		ProgressionService:CatalogueEntries(player, { key })
	end
end

function GrimoireService:Start()
	ProgressionService:OnGrimoireChanged(function(player: Player)
		dirty[player] = true
	end)
	DataService:OnLoaded(function(player: Player)
		dirty[player] = true
		scanItems[player] = true
	end)
	InventoryService:OnChanged(function(player: Player)
		scanItems[player] = true
	end)
	Net.get("RequestGrimoire").OnServerEvent:Connect(function(player: Player)
		if canRequest(player) then
			dirty[player] = true
		end
	end)

	-- Items picked up during a run (LootReveal)
	if LootService then
		LootService:OnFound(function(player: Player, found: { any })
			for _, entry in found do
				if not entry.u then -- 0.47 E OB-E-22: an unidentified find is revealed by appraisal
					discover(player, entry.id)
				end
			end
		end)
	end
	-- Enemies: fighting one discovers it, defeating one catalogues it
	CombatService:OnDamaged(function(humanoid: Humanoid, info: any)
		local source = info.source
		if source then
			for _, key in enemyKeys(humanoid.Parent) do
				discover(source, key)
			end
		end
	end)
	CombatService:OnKilled(function(humanoid: Humanoid, killer: Player?)
		local keys = enemyKeys(humanoid.Parent)
		if killer and #keys > 0 then
			ProgressionService:CatalogueEntries(killer, keys)
		end
	end)
	-- 0.47 E01: seeing one prepare an attack = observed; every verified
	-- contributor of a defeat (own landed damage) catalogues it
	if AIService then
		AIService:OnObserved(function(player: Player, model: Model)
			for _, key in enemyKeys(model) do
				discover(player, key)
			end
		end)
		AIService:OnDefeated(function(model: Model, contributors: { Player })
			local keys = enemyKeys(model)
			if #keys > 0 then
				for _, player in contributors do
					ProgressionService:CatalogueEntries(player, keys)
				end
			end
		end)
	end
	-- Regions: starting a run there discovers it, extracting catalogues it
	RaidService:OnRunStarted(function(player: Player)
		local key = regionKey(PlaceInfo.mapId())
		if key then
			discover(player, key)
		end
		local event = workspace:GetAttribute("ActiveEvent")
		if type(event) == "string" then
			discover(player, `Event:{event}`)
		end
	end)
	RaidService:OnSettle("Grimoire", function(player: Player, _data: any, summary: any)
		if summary.outcome ~= "Extracted" then
			return
		end
		local keys: { string } = {}
		local key = regionKey(summary.mapId)
		if key and known(key) then
			table.insert(keys, key)
		end
		-- surviving an expedition wearing gear catalogues it too
		for _, id in equippedIds(InventoryService:GetEquipped(player)) do
			if known(id) then
				table.insert(keys, id)
			end
		end
		ProgressionService:CatalogueEntries(player, keys)
	end)
	-- Spells: cast on an expedition (not at a training target)
	if SpellService then
		SpellService:OnCastAccepted(function(player: Player, spellId: string)
			if RaidService:IsInRun(player) and not (QuestService and QuestService:TrainingNearby(player)) then
				discover(player, `Spell:{spellId}`)
			end
		end)
	end
	-- Secrets recorded in the Atlas (derived on the next flush)
	if AchievementService then
		AchievementService:OnDiscovered(function(player: Player)
			dirty[player] = true
		end)
	end
	-- World events (WorldService attributes): running during your run
	-- discovers it, your first contribution catalogues it
	workspace:GetAttributeChangedSignal("ActiveEvent"):Connect(function()
		local event = workspace:GetAttribute("ActiveEvent")
		if type(event) ~= "string" then
			return
		end
		for _, player in Players:GetPlayers() do
			if RaidService:IsInRun(player) then
				discover(player, `Event:{event}`)
			end
		end
	end)
	local function watchContribution(player: Player)
		player:GetAttributeChangedSignal("EventContribution"):Connect(function()
			local mine = player:GetAttribute("EventContribution")
			local event = workspace:GetAttribute("ActiveEvent")
			local key = `Event:{event}`
			if type(mine) == "number" and mine > 0 and type(event) == "string" and known(key) then
				ProgressionService:CatalogueEntries(player, { key })
			end
		end)
	end
	for _, player in Players:GetPlayers() do
		watchContribution(player)
	end
	Players.PlayerAdded:Connect(watchContribution)
	Players.PlayerRemoving:Connect(function(player)
		dirty[player], scanItems[player], lastDerive[player] = nil, nil, nil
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
					warn(`[GrimoireService] {player.Name}: {err}`)
				end
			end
		end
	end)
end

return GrimoireService
