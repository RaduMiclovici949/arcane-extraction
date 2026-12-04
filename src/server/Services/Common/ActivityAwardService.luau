--!strict
-- The character carries a pointer to its contributed attempt. Terminal results
-- live outside player profiles so a disconnected contributor can settle on return.
--
-- 0.45 F04 (founder): a physical item from an event or a field encounter is
-- expedition loot. It goes into the bag of the SAME run the player
-- contributed in (lost on death, banked on extraction), never straight into
-- the stash. A full bag leaves the claim pending (nothing granted, retried
-- every minute); once that run has ended the item is forfeited, while the
-- permanent parts (quest evidence) still settle once. No event is an approved
-- peaceful activity today.
--
-- 0.46 QA46-01 (founder): a full bag no longer leaves the claim pending. The
-- claim settles and the item is laid on the ground reserved for the player
-- and that run (ReservedDropService, Map only): pick it up and extract to
-- keep it. The pending retry remains only as the fallback when no drop can be
-- made (no body to drop at, drop cap, not in a Map server).
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local Items = require(Shared.Config.Items)
local ItemRules = require(Shared.Util.ItemRules)
local Identification = require(Shared.Util.Identification) -- 0.47 E OB-E-22 teaser names
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Catalog = require(Util.AuthoredCatalog)
local Evidence = require(Util.AuthoredQuestEvidence)
local Awards = {}
Awards.OptionalDependencies = { "ReservedDropService" }
local dataService: any
local receipts: any
local inventory: any
local questService: any
local reserved: any -- ReservedDropService (Map only)
local store: any
local Notify = Net.get("Notify")
local bagFullNoticed: { [string]: boolean } = {}
local terminal: { [string]: any } = {}
local live: { [string]: boolean } = {}
local trackedCallbacks: { (Player, string, string) -> () } = {}
-- Pending activity claims older than this are dropped (matches the 7-day
-- receipt retention of the Encounter / WorldEvent families).
local PENDING_SECONDS = 7 * 24 * 3600

local function enabled()
	return FeatureFlags.isEnabled("AuthoredWorld")
end

function Awards:Track(player: Player, guid: string, attempt: number, encounterId: string)
	local data = dataService:GetData(player)
	if not data then
		return
	end
	data.Progress.PendingActivities = data.Progress.PendingActivities or {}
	local pending = data.Progress.PendingActivities
	local p = pending[guid]
	if not p or p.attempt ~= attempt then
		-- run = the run this contribution belongs to (F04: loot lands only there)
		p = { attempt = attempt, quests = {}, at = os.time(), run = data.Run and data.Run.StartedAt }
		pending[guid] = p
	elseif data.Run then
		-- the latest run that contributed receives the loot (died and came back)
		p.run = data.Run.StartedAt
	end
	for id, quest in data.Quests.Authored or {} do
		local def = Catalog.Quests[id]
		if not def then
			continue -- a quest removed from the catalog (D12)
		end
		for _, req in def.objective.requirements do
			if
				req.encounterId == encounterId
				or req.source == "event.contribution_settle" and quest.event and quest.event.guid == guid
			then
				p.quests[id] = quest.id
			end
		end
	end
	live[guid] = true
	for _, callback in trackedCallbacks do
		task.spawn(callback, player, guid, encounterId)
	end
end

-- 0.47 G seams (OB-G-42): OnTracked(fn(player, guid, sourceId)) runs after
-- every accepted contribution Track records (a verified event phase action,
-- a boss phase mechanic or hit). Passive attendance never calls Track.
function Awards:OnTracked(callback: (Player, string, string) -> ())
	table.insert(trackedCallbacks, callback)
end

local function apply(player: Player, data: any, guid: string, result: any)
	local p = data.Progress.PendingActivities and data.Progress.PendingActivities[guid]
	if not p then
		return
	end
	if not result.users[tostring(player.UserId)] or p.attempt ~= result.attempt then
		data.Progress.PendingActivities[guid] = nil
		return
	end
	local key = "activity:" .. guid
	-- F04: physical loot only into the bag of the run that earned it
	local sameRun = data.Run ~= nil and p.run ~= nil and data.Run.StartedAt == p.run
	local item = if result.item and sameRun then result.item else nil
	-- 0.46: this player's own bonus item, fixed at close (FD46-02 boss jackpot,
	-- FD46-04 Starfall Star Shard)
	local jackpot = if sameRun and result.bonus then result.bonus[tostring(player.UserId)] else nil
	-- 0.47 E02: this player's boss signature roll, fixed at close, granted in
	-- this same claim (never a second receipt)
	local signature = if sameRun and result.signature then result.signature[tostring(player.UserId)] else nil
	-- 0.47 E closure (OB-E-17): a boss challenger's Witness Seal, same claim
	local seal = if sameRun and result.challenge then result.challenge[tostring(player.UserId)] else nil
	local grants: { string } = {}
	for _, id in { item, jackpot, signature, seal } do
		if id then
			table.insert(grants, id)
		end
	end
	-- QA46-01: what does not fit the bag becomes an owner-reserved ground drop,
	-- if one can be made; otherwise the claim fails as "bag full" and stays pending
	local toBag: { string }, toGround: { string } = {}, {}
	local free = if #grants > 0 then inventory:GetFreeBagSlots(player) else 0
	for _, id in grants do
		local need = ItemRules.slotsOf({ id = id })
		if free >= need then
			free -= need
			table.insert(toBag, id)
		elseif reserved ~= nil and reserved:CanDrop(player) then
			table.insert(toGround, id)
		else
			table.insert(toBag, id)
		end
	end
	local outcome, problem = receipts:Claim(player, key, result.kind, function(save: any)
		for _, id in toBag do
			-- first, so a full bag fails the whole claim before anything changes
			assert(inventory:CreateIntoBag(player, id), "bag full")
		end
		if result.gold > 0 then
			assert(dataService:AddGold(player, result.gold))
		end
		for id, instanceId in p.quests do
			local active = save.Quests.Authored and save.Quests.Authored[id]
			if active and active.id == instanceId then
				for _, req in Catalog.Quests[id].objective.requirements do
					if req.source == "encounter.participation" and req.encounterId == result.activity then
						Evidence.record(active, {
							characterId = player.UserId,
							questInstanceId = active.id,
							targetId = req.bindings.targetId,
							source = req.source,
							receiptId = guid,
							at = result.at,
							fields = { encounterId = result.activity, instanceId = guid, eligibleContribution = true },
						})
					elseif req.source == "event.contribution_settle" and active.event and active.event.guid == guid then
						Evidence.record(active, {
							characterId = player.UserId,
							questInstanceId = active.id,
							targetId = req.bindings.targetId,
							source = req.source,
							receiptId = guid,
							at = result.at,
							verifiedPredicate = true,
							verifiedConstraints = { eventEligibility = true, supportedEventIds = true },
							fields = {
								eventId = active.event.code,
								eventInstanceId = guid,
								contributionId = guid,
								settled = true,
							},
						})
					end
				end
			end
		end
		save.Progress.PendingActivities[guid] = nil
		-- last step: nothing after it can fail and roll the claim back
		for _, id in toGround do
			assert(reserved:Drop(player, id, nil, nil, key), "reserved drop failed")
		end
	end)
	if outcome == "committed" then
		local name = if result.item and Items[result.item] then Identification.grantName(result.item) else "reward"
		if item and table.find(toBag, item) then
			Notify:FireClient(player, Text.format("ActivityAward.IsInYourBag", { name = name }), "good")
		elseif result.item and not item then
			Notify:FireClient(player, Text.format("ActivityAward.WasLostItsExpedition", { name = name }), "info")
		end
		-- (a reward laid on the ground was announced by ReservedDropService)
		if signature then
			local def = Items[signature]
			Notify:FireClient(
				player,
				Text.format("ActivityAward.Signature047", { name = def and def.displayName or signature }),
				"good"
			)
		end
		if seal then
			local def = Items[seal]
			Notify:FireClient(
				player,
				Text.format("ActivityAward.ChallengeSeal047", { name = def and def.displayName or seal }),
				"good"
			)
		end
		if jackpot then
			local def = Items[jackpot]
			local bonusName = def and def.displayName or jackpot
			local high = def and (def.rarity == "Mythical" or def.rarity == "Divine")
			Notify:FireClient(
				player,
				if high
					then Text.format("ActivityAward.Jackpot", { bonusName = bonusName, rarity = def.rarity })
					else Text.format("ActivityAward.BonusRewardExtractTo", { bonusName = bonusName }),
				"good"
			)
		end
		bagFullNoticed[`{player.UserId}:{guid}`] = nil
		if questService then
			questService:RefreshAuthored(player)
		end
	elseif #grants > 0 and problem and string.find(problem, "bag full", 1, true) then
		-- stays pending; recover() retries every minute while this run lasts
		if not bagFullNoticed[`{player.UserId}:{guid}`] then
			bagFullNoticed[`{player.UserId}:{guid}`] = true
			local name = if Items[grants[1]] then Identification.grantName(grants[1]) else "reward"
			Notify:FireClient(player, Text.format("ActivityAward.BagFullMakeRoom", { name = name }), "info")
		end
	end
	if outcome == "duplicate" then
		data.Progress.PendingActivities[guid] = nil
	end
end

function Awards:Close(
	guid: string,
	attempt: number,
	activity: string,
	kind: string,
	ids: { number },
	item: string?,
	gold: number,
	bonus: { [string]: string }?, -- 0.46 FD46-02: userId -> jackpot template (major sources)
	signature: { [string]: string }?, -- 0.47 E02: userId -> boss signature template
	challenge: { [string]: string }? -- 0.47 E closure: userId -> boss Witness Seal (challengers)
)
	local users: { [string]: boolean } = {}
	for _, id in ids do
		users[tostring(id)] = true
	end
	local result = {
		attempt = attempt,
		activity = activity,
		kind = kind,
		users = users,
		item = item,
		gold = gold,
		bonus = if bonus and next(bonus) then bonus else nil,
		signature = if signature and next(signature) then signature else nil,
		challenge = if challenge and next(challenge) then challenge else nil,
		at = os.time(),
	}
	local function commit()
		if store then
			while true do
				local ok, saved = pcall(function()
					return store:UpdateAsync(guid, function(old)
						return old or result
					end)
				end)
				if ok and saved then
					result = saved
					break
				end
				task.wait(5)
			end
		end
		terminal[guid] = result
		live[guid] = nil
		for _, player in Players:GetPlayers() do
			local data = dataService:GetData(player)
			if data then
				apply(player, data, guid, result)
			end
		end
		if store then
			task.delay(120, function()
				terminal[guid] = nil
			end)
		end
	end
	task.spawn(commit)
end

local function recover(player: Player)
	local data = dataService:GetData(player)
	if not data or not data.Progress.PendingActivities then
		return
	end
	local now = os.time()
	for guid, pending in table.clone(data.Progress.PendingActivities) :: { [string]: any } do
		local result = terminal[guid]
		-- D9: an activity whose server died before it settled never gets a
		-- result; stop polling it (and growing the save) after the receipt
		-- retention for instance families has passed.
		if
			not result
			and not live[guid]
			and (type(pending) ~= "table" or type(pending.at) ~= "number" or now - pending.at > PENDING_SECONDS)
		then
			data.Progress.PendingActivities[guid] = nil
			continue
		end
		if not result and not live[guid] and store then
			local ok, saved = pcall(function()
				return store:GetAsync(guid)
			end)
			if ok then
				result = saved
			end
		end
		if dataService:GetData(player) ~= data then
			return
		end
		if result then
			apply(player, data, guid, result)
		end
	end
end

function Awards:Init(registry)
	dataService = registry.DataService
	receipts = registry.ReceiptService
	inventory = registry.InventoryService
	questService = registry.QuestService
	reserved = registry.ReservedDropService
end
function Awards:Start()
	if not enabled() then
		return
	end
	if not RunService:IsStudio() and not dataService:IsUsingMock() then
		store = DataStoreService:GetDataStore("AuthoredActivityResults_v1")
	end
	dataService:OnLoaded(function(player: Player)
		task.defer(recover, player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		local prefix = `{player.UserId}:`
		for key in table.clone(bagFullNoticed) do
			if string.sub(key, 1, #prefix) == prefix then
				bagFullNoticed[key] = nil
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(60)
			for _, p in Players:GetPlayers() do
				recover(p)
			end
		end
	end)
end
return Awards
