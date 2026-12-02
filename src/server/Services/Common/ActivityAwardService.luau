--!strict
-- The character carries a pointer to its contributed attempt. Terminal results
-- live outside player profiles so a disconnected contributor can settle on return.
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Util = script.Parent.Parent.Parent.Util
local Catalog = require(Util.AuthoredCatalog)
local Evidence = require(Util.AuthoredQuestEvidence)
local Awards = {}
local dataService: any
local receipts: any
local inventory: any
local questService: any
local store: any
local terminal: { [string]: any } = {}
local live: { [string]: boolean } = {}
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
		p = { attempt = attempt, quests = {}, at = os.time() }
		pending[guid] = p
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
	local outcome = receipts:Claim(player, key, result.kind, function(save: any)
		if result.item then
			assert(inventory:AddToStash(player, assert(inventory:CreateItem(result.item)), true))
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
	end)
	if outcome == "committed" and questService then
		questService:RefreshAuthored(player)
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
	gold: number
)
	local users: { [string]: boolean } = {}
	for _, id in ids do
		users[tostring(id)] = true
	end
	local result =
		{ attempt = attempt, activity = activity, kind = kind, users = users, item = item, gold = gold, at = os.time() }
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
