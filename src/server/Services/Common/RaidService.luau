--!strict
-- Owns the Run record in the save (everything except Run.Carried, which
-- InventoryService owns) and the run Stats. ARCHITECTURE §6.
--
-- A run starts in the Tavern (QueueService) or, in Studio, automatically when
-- you press Play in a Map. It ends in exactly one of three ways:
--   Extracted : bag -> stash, carried coins -> Gold
--   Died      : bag + equipped gear lost (Red only)
--   Returned  : left while still a Ghost, or sent back on arrival
--               (ReturnSafely); nothing was at risk, bag -> stash
--
-- Crash / disconnect safety: whenever a profile loads somewhere with a Run
-- that doesn't belong there, it is resolved: IsRed = death, otherwise a safe
-- return. Leaving a map while Red is a death (handled in OnReleasing, before
-- the final save, so it can't be dodged by quitting).
--
-- Replicates "InRun" (bool) and "CarriedGold" (number) Player attributes.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Refusal = require(Shared.Util.Refusal) -- 0.48 WP07 next action (Recovery048)
local ItemRules = require(Shared.Util.ItemRules)
local Identification = require(Shared.Util.Identification)
local Maps = require(Shared.Config.Maps)
local DataConfig = require(Shared.Config.Data)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local ExtractionProof = require(script.Parent.Parent.Parent.Util.AuthoredExtractionProof)
local Analytics = require(script.Parent.Parent.Parent.Util.Analytics)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Settlement = require(script.Parent.Parent.Parent.Util.Settlement)
local Net = require(Shared.Net)

export type Outcome = "Extracted" | "Died" | "Returned" | "Arrested"
-- u: 0.47 E OB-E-22, an unidentified find (name = its teaser; settle steps
-- that would reveal it, e.g. the Grimoire catalogue, skip it)
export type SummaryItem = { id: string, name: string, tier: number, c: string?, uid: string?, u: boolean? }
export type RunSummary = {
	outcome: Outcome,
	runId: string?, -- stable id of the run (settlement records)
	mapId: string,
	gateId: string?, -- set only for a completed bound extraction channel
	reason: string?,
	gold: number, -- banked (Extracted) or lost (Died)
	items: { SummaryItem }, -- kept (Extracted/Returned) or lost (Died)
	startedAt: number?, -- 0.3 WP3: Run.StartedAt (os.time)
	role: string?, -- 0.3 WP3: "Police" for police runs
	ascensionRank: number?, -- 0.3 WP7 (F01): rank + reset lineage the run was admitted at
	ascensionLineage: number?,
	legalSalvage: number?,
	contractKills: number?,
	settledAt: number?,
	wasRed: boolean?, -- 0.46: the run turned Red at some point (Hollow Hand reputation)
	-- 0.47 H (save v33, OB-G-52): evidence captured at settlement by
	-- RaidService:OnCapture listeners, saved in the settlement record, so a
	-- step retried on another server reads the same facts (readers validate
	-- and fail closed). OB-G-46: a death's cause class (DeathService:
	-- "Hostile" | "Self" | "Fall" | "Unknown"; nil = away / left while Red)
	-- and how many lost items were not bound (free kit losses cost nothing).
	evidence: { [string]: any }?,
	lossClass: string?,
	lostReal: number?,
}

local RaidService = {}

local DataService
local InventoryService
local TravelService

local startedCallbacks: { (Player) -> () } = {}
local endedCallbacks: { (Player, RunSummary) -> () } = {}
local awayDeathCheck: ((Player, string) -> boolean)? = nil
local settleSteps: { Settlement.Step } = {}
local captures: { { name: string, fn: (Player, any, RunSummary) -> any? } } = {}

local Notify = Net.get("Notify")

local function toSummaryItems(items: { any }): { SummaryItem }
	local result: { SummaryItem } = {}
	for _, item in items do
		local template = Items[item.id]
		local unidentified = Identification.isUnidentified(item)
		table.insert(result, {
			id = item.id,
			name = if unidentified then Identification.name(item) elseif template then template.displayName else item.id,
			tier = item.tier,
			c = item.c,
			uid = item.uid,
			u = if unidentified then true else nil,
		})
	end
	return result
end

local function replicate(player: Player, run: any?)
	player:SetAttribute("InRun", run ~= nil)
	player:SetAttribute("CarriedGold", if run then run.CarriedGold else 0)
end

local function fireEnded(player: Player, summary: RunSummary)
	for _, callback in endedCallbacks do
		task.spawn(callback, player, summary)
	end
end

-- Required settlement (0.25 WP4 + corrective H01). Durable: a record of the
-- run end is written to the save (data.Settlements) in the SAME frame as the
-- core settlement (items, gold, stats, trophies), so it is saved together
-- with them. Each required step (XP, Grimoire, quests) is marked done in the
-- record when it succeeds; the record is removed only when every step has
-- succeeded. A failing step stays pending and is retried on the next load
-- (any server), exactly once per step, so a reward is neither lost nor
-- granted twice. Observers / travel run only after this.
local function summaryOf(record: any): RunSummary
	return {
		outcome = record.Outcome,
		runId = record.Id,
		mapId = record.MapId,
		gateId = record.GateId,
		reason = record.Reason,
		gold = record.Gold,
		items = record.Items,
		startedAt = record.StartedAt,
		role = record.Role,
		ascensionRank = record.AscensionRank,
		ascensionLineage = record.AscensionLineage,
		brought = record.Brought,
		contractKills = record.ContractKills,
		wasRed = record.WasRed,
		settledAt = record.At,
		legalSalvage = record.LegalSalvage,
		evidence = record.Evidence,
		lossClass = record.LossClass,
		lostReal = record.LostReal,
	} :: any
end

-- Runs the steps not yet done for one record. Returns true when complete.
-- A step is ATOMIC (0.25 corrective H01 round 2): the whole save is
-- snapshotted before it runs; if it errors (or yields) everything it changed
-- is rolled back, so a retry starts from exactly the state before it and its
-- reward is applied exactly once. `Done` is set in the same frame as the
-- step's successful changes, so both are saved together.
-- How many settled run ids the save keeps as travel evidence (AE-SEC-001).
RaidService.SettledRunsKept = 20

local MAX_ATTEMPTS = 5 -- per step per server session; then the record is "Stuck" (kept, logged)

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value do
		copy[key] = deepCopy(child)
	end
	return copy
end

local function restore(data: any, snapshot: any)
	for key in table.clone(data) do
		data[key] = nil
	end
	for key, value in snapshot do
		data[key] = value
	end
end

local function recordById(data: any, id: string): any?
	for _, record in data.Settlements or {} do
		if record.Id == id then
			return record
		end
	end
	return nil
end

local function runPending(player: Player, data: any, record: any): boolean
	if record.Stuck then
		return false
	end
	local id = record.Id
	local summary = summaryOf(record)
	for _, step in settleSteps do
		local current = recordById(data, id)
		if not current then
			return true
		end
		if not current.Done[step.name] then
			local snapshot = deepCopy(data)
			local problems = Settlement.run({ step }, player, data, summary)
			if #problems == 0 then
				local after = recordById(data, id)
				if after then
					after.Done[step.name] = true
				end
			else
				restore(data, snapshot) -- nothing of the failed step remains
				local again = recordById(data, id) :: any
				again.Attempts = (again.Attempts or 0) + 1
				if again.Attempts >= MAX_ATTEMPTS then
					again.Stuck = true
				end
				InventoryService:Refresh(player)
				if step.refresh then
					pcall(step.refresh, player)
				end
				warn(
					`[RaidService] settlement step {step.name} failed for {player.UserId} (run {id}, {record.Outcome}); rolled back and kept for retry, attempt {again.Attempts}/{MAX_ATTEMPTS}{if again.Stuck
						then ", STUCK (kept for support)"
						else ""}: {problems[1].problem}`
				)
				return false
			end
		end
	end
	local done = recordById(data, id)
	if done then
		table.remove(data.Settlements, table.find(data.Settlements, done) :: number)
		-- Positive evidence (0.45 AE-SEC-001), same frame as the removal so
		-- one save write carries both: travel waits for a saved copy with it.
		data.SettledRuns = data.SettledRuns or {}
		if not table.find(data.SettledRuns, id) then
			table.insert(data.SettledRuns, id)
		end
		while #data.SettledRuns > RaidService.SettledRunsKept do
			table.remove(data.SettledRuns, 1)
		end
	end
	return true
end

local function settle(player: Player, data: any, summary: RunSummary, notifyObservers: boolean)
	data.Settlements = data.Settlements or {}
	-- Every settled run has an id, and observers (travel) see that same id.
	summary.runId = summary.runId or `{summary.mapId}:{os.time()}`
	local record = {
		Id = summary.runId,
		Outcome = summary.outcome,
		MapId = summary.mapId,
		GateId = summary.gateId,
		Reason = summary.reason,
		Gold = summary.gold,
		Items = summary.items,
		StartedAt = summary.startedAt, -- 0.3 WP3 (optional; older records lack it)
		Role = summary.role,
		AscensionRank = summary.ascensionRank,
		AscensionLineage = summary.ascensionLineage,
		LegalSalvage = summary.legalSalvage,
		ContractKills = summary.contractKills,
		Brought = (summary :: any).brought,
		WasRed = summary.wasRed,
		LossClass = summary.lossClass, -- v33 (OB-G-46)
		LostReal = summary.lostReal,
		Done = {},
		At = os.time(),
	}
	-- v33 (0.47 H OB-G-52): this server's run evidence, saved with the record
	-- in the same frame. A capture that errors or returns a non-table is
	-- skipped (its readers then fail closed).
	local evidence: { [string]: any } = {}
	for _, capture in captures do
		local ok, value = pcall(capture.fn, player, data, summary)
		if ok and type(value) == "table" then
			evidence[capture.name] = value
		elseif not ok then
			warn(`[RaidService] evidence capture {capture.name} failed: {value}`)
		end
	end
	if next(evidence) ~= nil then
		record.Evidence = evidence
	end
	if FeatureFlags.isEnabled("AuthoredWorld") then
		ExtractionProof.capture(data, record)
	end
	table.insert(data.Settlements, record)
	-- 0.46 D.R13: run outcome telemetry (never affects the settlement)
	Analytics.event(player, `Run{summary.outcome}`, summary.gold or 0, {
		map = summary.mapId,
		role = summary.role,
		items = #(summary.items or {}),
	})
	runPending(player, data, record)
	if notifyObservers then
		fireEnded(player, summary)
	end
end

-- Retries every pending settlement of a loaded player (called on load; also
-- safe to call any time: done steps never run again). Returns how many
-- records are still pending afterwards.
function RaidService:RetrySettlements(player: Player, newSession: boolean?): number
	local data: any = DataService:GetData(player)
	if not data or not data.Settlements then
		return 0
	end
	for _, record: any in table.clone(data.Settlements) do
		if newSession then
			-- a new server gets fresh attempts (the bound is per session)
			record.Attempts = 0
			record.Stuck = nil
		end
		runPending(player, data, record)
	end
	return #data.Settlements
end

-- Does this player still have run rewards that aren't settled? (Travel waits.)
function RaidService:HasPendingSettlement(player: Player): boolean
	local data: any = DataService:GetData(player)
	return data ~= nil and data.Settlements ~= nil and #data.Settlements > 0
end

---------------------------------------------------------------------------
-- Ending a run (shared by live endings and stale-run resolution)
---------------------------------------------------------------------------

-- Trophy wall (UPDATE_0.2 §5): keep the 5 most valuable items ever extracted.
local TROPHY_COUNT = 5
local function recordTrophies(data: any, items: { any })
	data.Trophies = data.Trophies or {}
	for _, item in items do
		local value = ItemRules.sellPrice(item) or 0
		if value > 0 then
			table.insert(data.Trophies, { id = item.id, c = item.c, value = value })
		end
	end
	table.sort(data.Trophies, function(a, b)
		return a.value > b.value
	end)
	while #data.Trophies > TROPHY_COUNT do
		table.remove(data.Trophies)
	end
end

local function endExtracted(player: Player, data: any): RunSummary
	local run = data.Run
	local items = InventoryService:MoveBagToStash(player)
	local gold = run.CarriedGold
	local legal = 0
	for _, item in items do
		if run.LegalSalvage and run.LegalSalvage[item.uid] then
			legal += 1
		end
	end
	data.Run = nil
	if gold > 0 then
		DataService:AddGold(player, gold)
	end
	data.Stats.Extractions += 1
	-- 0.46 M9.9 achievement counters
	data.Stats.GoldEarned = (data.Stats.GoldEarned or 0) + gold
	if not run.IsRed and run.Role ~= "Police" then
		data.Stats.CleanExtractions = (data.Stats.CleanExtractions or 0) + 1
	end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.MaxHealth > 0 and humanoid.Health <= 0.2 * humanoid.MaxHealth then
		data.Stats.CloseCalls = (data.Stats.CloseCalls or 0) + 1
	end
	recordTrophies(data, items)
	return {
		outcome = "Extracted",
		wasRed = run.IsRed == true,
		legalSalvage = legal,
		contractKills = run.ContractKills,
		runId = run.Id,
		mapId = run.MapId,
		startedAt = run.StartedAt,
		role = run.Role,
		ascensionRank = run.AscensionRank,
		ascensionLineage = run.AscensionLineage,
		gold = gold,
		items = toSummaryItems(items),
	}
end

-- 0.3: arrested (no prison). Brought items + equipment are kept (to the
-- stash / still equipped); loot taken during the run and carried coins are
-- confiscated (Util/LawRules.confiscate).
local function endArrested(player: Player, data: any, reason: string): RunSummary
	local run = data.Run
	local keep: { [string]: boolean } = {}
	for _, uid in run.Brought or {} do
		keep[uid] = true
	end
	local taken = InventoryService:ConfiscateRunItems(player, keep)
	local kept = InventoryService:MoveBagToStash(player)
	data.Run = nil
	return {
		outcome = "Arrested",
		runId = run.Id,
		mapId = run.MapId,
		startedAt = run.StartedAt,
		role = run.Role,
		ascensionRank = run.AscensionRank,
		ascensionLineage = run.AscensionLineage,
		reason = reason,
		gold = run.CarriedGold, -- confiscated
		items = toSummaryItems(taken),
		kept = toSummaryItems(kept),
		brought = run.Brought, -- uids owned before the run (pouch confiscation)
	} :: any
end

local function endDied(player: Player, data: any, reason: string, lossClass: string?): RunSummary
	local run = data.Run
	local lost = InventoryService:LoseRunItems(player)
	-- v33 (OB-G-46): a loss of only bound free-kit items costs nothing
	local real = 0
	for _, item in lost do
		if not item.bound then
			real += 1
		end
	end
	data.Run = nil
	data.Stats.Deaths += 1
	return {
		outcome = "Died",
		runId = run.Id,
		mapId = run.MapId,
		startedAt = run.StartedAt,
		role = run.Role,
		ascensionRank = run.AscensionRank,
		ascensionLineage = run.AscensionLineage,
		reason = reason,
		gold = run.CarriedGold,
		items = toSummaryItems(lost),
		lossClass = lossClass,
		lostReal = real,
	}
end

local function endReturned(player: Player, data: any, reason: string): RunSummary
	local run = data.Run
	local items = InventoryService:MoveBagToStash(player)
	data.Run = nil
	-- Carried coins only exist after selling, and selling makes you Red, so a
	-- safe return never has coins. Bank them anyway if a future rule allows it.
	if run.CarriedGold > 0 then
		DataService:AddGold(player, run.CarriedGold)
	end
	return {
		outcome = "Returned",
		runId = run.Id,
		mapId = run.MapId,
		startedAt = run.StartedAt,
		role = run.Role,
		ascensionRank = run.AscensionRank,
		ascensionLineage = run.AscensionLineage,
		reason = reason,
		gold = run.CarriedGold,
		items = toSummaryItems(items),
	}
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------

-- Creates the Run. Fails if one is already active. squadId links squad
-- members' runs so the map server knows who belongs together. role "Police"
-- runs carry nothing (packed items stay packed) and use an issued loadout.
function RaidService:StartRun(player: Player, mapId: string, squadId: string?, role: string?): boolean
	local data: any = DataService:GetData(player)
	if not data or data.Run or not Maps.ById[mapId] then
		return false
	end
	data.Run = {
		Id = HttpService:GenerateGUID(false), -- settlement record id (0.25 corrective H01)
		MapId = mapId,
		IsRed = false,
		Carried = {},
		CarriedGold = 0,
		StartedAt = os.time(),
		SquadId = squadId,
		Role = if role == "Police" then "Police" else nil,
	}
	if FeatureFlags.isEnabled("Ascension") and data.Ascension then
		data.Run.AscensionRank = data.Ascension.Rank
		data.Run.AscensionLineage = data.Ascension.Lineage
	end
	data.Stats.Raids += 1
	if role ~= "Police" then
		InventoryService:MovePackedIntoBag(player) -- packed items become the bag
	end
	-- 0.3: what was brought in (kept on arrest; everything else was found)
	data.Run.Brought = {}
	for _, item in data.Run.Carried do
		table.insert(data.Run.Brought, item.uid)
	end
	replicate(player, data.Run)
	InventoryService:Refresh(player)
	for _, callback in startedCallbacks do
		task.spawn(callback, player)
	end
	return true
end

-- Undo a run that never really started (e.g. the teleport into the map failed).
function RaidService:CancelRun(player: Player)
	local data: any = DataService:GetData(player)
	if not data or not data.Run or data.Run.IsRed then
		return
	end
	InventoryService:MoveBagToPacked(player) -- packed items stay packed
	endReturned(player, data, "Cancelled")
	data.Stats.Raids = math.max(0, data.Stats.Raids - 1)
	replicate(player, nil)
	InventoryService:Refresh(player)
end

function RaidService:GetRun(player: Player): any?
	local data: any = DataService:GetData(player)
	return data and data.Run
end

function RaidService:IsInRun(player: Player): boolean
	return self:GetRun(player) ~= nil
end

-- Studio only: Workspace attribute "StudioRole" = "Police" makes the
-- automatic Studio runs police runs (for testing the role without teleports).
function RaidService:GetStudioRole(): string?
	local role = workspace:GetAttribute("StudioRole")
	return if RunService:IsStudio() and role == "Police" then "Police" else nil
end

function RaidService:IsPolice(player: Player): boolean
	local run: any = self:GetRun(player)
	return run ~= nil and run.Role == "Police"
end

function RaidService:AddArrest(player: Player)
	local data: any = DataService:GetData(player)
	if data then
		data.Stats.Arrests += 1
	end
end

function RaidService:IsRed(player: Player): boolean
	local run: any = self:GetRun(player)
	return run ~= nil and run.IsRed
end

-- Persists Red status. Saved right away: from now on, leaving = death.
function RaidService:MarkRed(player: Player)
	local run: any = self:GetRun(player)
	if not run or run.IsRed then
		return
	end
	run.IsRed = true
	DataService:SaveNow(player)
end

-- 0.46 A16: a corrupt officer loses Watch authority for the rest of the run
-- and is a criminal from now on (leaving = death). Saved right away.
function RaidService:RevokePolice(player: Player): boolean
	local run: any = self:GetRun(player)
	if not run or run.Role ~= "Police" then
		return false
	end
	run.Role = nil
	run.IsRed = true
	DataService:SaveNow(player)
	return true
end

-- 0.46 A16: moves carried coins between two runs (a bribe). All or nothing.
function RaidService:MoveCarriedGold(from: Player, to: Player, amount: number): boolean
	local a: any = self:GetRun(from)
	local b: any = self:GetRun(to)
	if
		not a
		or not b
		or from == to
		or typeof(amount) ~= "number"
		or amount ~= amount
		or amount <= 0
		or amount % 1 ~= 0
		or a.CarriedGold < amount
	then
		return false
	end
	a.CarriedGold -= amount
	b.CarriedGold = math.min(DataConfig.MaxGold, b.CarriedGold + amount)
	replicate(from, a)
	replicate(to, b)
	return true
end

function RaidService:AddCarriedGold(player: Player, amount: number): boolean
	local run: any = self:GetRun(player)
	if not run or typeof(amount) ~= "number" or amount ~= amount or amount <= 0 or amount % 1 ~= 0 then
		return false
	end
	run.CarriedGold = math.min(DataConfig.MaxGold, run.CarriedGold + amount)
	replicate(player, run)
	return true
end

function RaidService:Extract(player: Player, gateId: string?): RunSummary?
	local data: any = DataService:GetData(player)
	if not data or not data.Run then
		return nil
	end
	local summary = endExtracted(player, data)
	summary.gateId = gateId
	replicate(player, nil)
	InventoryService:Refresh(player)
	settle(player, data, summary, true)
	return summary
end

-- Ends a run that put nothing at risk (e.g. sent back on arrival: police cap,
-- map closing). Bag -> stash, not counted as an extraction. Refuses Red runs
-- (returns nil): those must Extract or Die.
function RaidService:ReturnSafely(player: Player, reason: string): RunSummary?
	local data: any = DataService:GetData(player)
	if not data or not data.Run or data.Run.IsRed then
		return nil
	end
	local summary = endReturned(player, data, reason)
	replicate(player, nil)
	InventoryService:Refresh(player)
	settle(player, data, summary, true)
	return summary
end

-- Death while Red loses everything at risk. Death while a Ghost (e.g. falling
-- off the map) loses nothing: the run simply continues after respawn.
-- lossClass (0.47 H OB-G-46, optional): DeathService's cause class of the
-- killing blow (Util/DeathCause.lossClass); nil = no known cause.
function RaidService:Die(player: Player, reason: string, lossClass: string?): RunSummary?
	local data: any = DataService:GetData(player)
	if not data or not data.Run or not data.Run.IsRed then
		return nil
	end
	local summary = endDied(player, data, reason, lossClass)
	replicate(player, nil)
	InventoryService:Refresh(player)
	settle(player, data, summary, true)
	return summary
end

-- 0.3: a Red player arrested by the Watch (DownedService checks the rules).
function RaidService:Arrest(player: Player, reason: string): RunSummary?
	local data: any = DataService:GetData(player)
	if not data or not data.Run or not data.Run.IsRed then
		return nil
	end
	local summary = endArrested(player, data, reason)
	replicate(player, nil)
	InventoryService:Refresh(player)
	settle(player, data, summary, true)
	return summary
end

-- 0.3 (DisconnectService): asked on load whether this run's disconnect body died.
function RaidService:SetAwayDeathCheck(check: (Player, string) -> boolean)
	awayDeathCheck = check
end

-- Fires after a run starts in this server (new run, or continuing one on arrival).
-- 0.46 M9.9: Stats is RaidService's; other services count through here.
local statCallbacks: { (Player, string) -> () } = {}

function RaidService:CountStat(player: Player, key: string, amount: number?)
	local data = DataService:GetData(player)
	if not data or not data.Stats then
		return
	end
	data.Stats[key] = (data.Stats[key] or 0) + (amount or 1)
	for _, callback in statCallbacks do
		task.spawn(callback, player, key)
	end
end

function RaidService:OnStatChanged(callback: (Player, string) -> ())
	table.insert(statCallbacks, callback)
end

function RaidService:OnRunStarted(callback: (Player) -> ())
	table.insert(startedCallbacks, callback)
end

-- Observers (UI, sessions, travel): spawned AFTER the required settlement.
function RaidService:OnRunEnded(callback: (Player, RunSummary) -> ())
	table.insert(endedCallbacks, callback)
end

-- A required settlement step (see `settle`): callback(player, data, summary),
-- synchronous, must not yield. Runs in registration order (deterministic:
-- the Loader starts services by name).
-- `refresh(player)` (optional) re-publishes the owner's replicated state after
-- a rolled-back attempt (attributes, snapshots).
function RaidService:OnSettle(name: string, callback: (Player, any, RunSummary) -> (), refresh: ((Player) -> ())?)
	table.insert(settleSteps, { name = name, fn = callback, refresh = refresh })
end

-- 0.47 H (save v33, OB-G-52): callback(player, data, summary) -> table? runs
-- once when a run's settlement record is created (on the server that ran the
-- run). Its table is saved as record.Evidence[name] and every settlement
-- step, on any server, reads it as summary.evidence[name]. It must not yield
-- or change the save; it holds only facts of that run (numbers, ids, flags).
function RaidService:OnCapture(name: string, callback: (Player, any, RunSummary) -> any?)
	table.insert(captures, { name = name, fn = callback })
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

local function describe(summary: RunSummary): string
	if summary.outcome == "Died" then
		return `You disconnected while Red, so your last run counts as a death. Lost {#summary.items} item(s).`
	end
	return `Your last run ended safely. {#summary.items} item(s) returned to your stash.`
end

-- Decides what to do with an existing Run when a profile loads here.
local function resolveOnLoad(player: Player, data: any)
	RaidService:RetrySettlements(player, true) -- unfinished settlements from earlier sessions
	-- 0.3: the disconnect body of this run was killed while away -> death
	if data.Run and data.Run.IsRed and awayDeathCheck and awayDeathCheck(player, data.Run.Id) then
		RaidService:Die(player, "your body was found while you were away")
		return
	end
	local kind = PlaceInfo.kind()
	local hereMapId = if kind == "Map" then (PlaceInfo.mapId() or Maps.Order[1]) else nil

	if data.Run then
		if hereMapId and data.Run.MapId == hereMapId then
			-- Arrived from the Tavern (or reconnected as a ghost): continue.
			replicate(player, data.Run)
			InventoryService:Refresh(player)
			for _, callback in startedCallbacks do
				task.spawn(callback, player)
			end
			return
		end
		-- A run that doesn't belong here: the player crashed, disconnected or
		-- the map server closed.
		local summary = if data.Run.IsRed
			then endDied(player, data, "Disconnected while Red")
			else endReturned(player, data, "Left the map")
		replicate(player, nil)
		InventoryService:Refresh(player)
		settle(player, data, summary, false) -- stale run: required steps only (as 0.2: no observers)
		Notify:FireClient(player, describe(summary), if summary.outcome == "Died" then "bad" else "info")
	end

	replicate(player, nil)

	if hereMapId then
		if RunService:IsStudio() then
			-- Studio shortcut: pressing Play in a Map starts a run immediately.
			RaidService:StartRun(player, hereMapId, nil, RaidService:GetStudioRole())
		else
			-- Joined a map without queueing (e.g. followed a friend): back to the Tavern.
			Notify:FireClient(player, Refusal.text("Raid.JoinMapsFromThe"), "bad")
			TravelService:ToTavern(player, nil)
		end
	end
end

-- Leaving the server. Ghosts keep their Run (resolved on next load); leaving
-- while Red is a death, applied before the final save.
local function onReleasing(player: Player, data: any)
	if data.Run and data.Run.IsRed and PlaceInfo.kind() == "Map" then
		settle(player, data, endDied(player, data, "Left the game while Red"), false)
	end
end

function RaidService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	TravelService = registry.TravelService
end

function RaidService:Start()
	-- After InventoryService set up the items, so packed items are ready to move
	InventoryService:OnInventoryLoaded(resolveOnLoad)
	DataService:OnReleasing(onReleasing)
end

return RaidService
