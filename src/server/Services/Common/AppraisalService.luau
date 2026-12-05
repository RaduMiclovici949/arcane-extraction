--!strict
-- 0.47 C03 the appraiser (RareProvenance flag). Owns no save data. Safe
-- hubs only (the Tavern "Appraiser" station; also answered in the
-- Neighborhood, where a home station can be placed later).
--
--   RequestAppraise(uid, useLens?) -> AppraisalReport(report) to that player
--   0.47 E special loot (SpecialLoot047 flag): useLens = pay with an appraisal
--   lens from the stash instead of the fee (the server picks the lens,
--   Shared/Util/Appraisal.lensFor); the lens is used up in the same step.
--
-- The client names a stash item, never a price. The server looks up the
-- item in the stash (InventoryService, owner of items), computes the fee
-- (Shared/Util/Appraisal), takes it in one all-or-nothing transaction and
-- sends the report. A gold sink: the item itself is never changed.
-- 0.47 E OB-E-22 (FA-0.47-07): except a mysterious find that spawned
-- unidentified (`u`): the same Transact clears `u` (ItemLedger setFields),
-- the report reveals it, and its Grimoire entry is catalogued (it was held
-- back while unidentified).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Appraisal = require(Shared.Util.Appraisal)
local Items = require(Shared.Config.Items)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local AppraisalService = {}

local DataService: any
local InventoryService: any
local RaidService: any
local ProgressionService: any -- optional (Grimoire catalogue on reveal)

AppraisalService.OptionalDependencies = { "ProgressionService" }

local Notify = Net.get("Notify")
local Report = Net.get("AppraisalReport")
local canAppraise = RateLimit.new(0.5)

AppraisalService.Places = table.freeze({ Tavern = true, Neighborhood = true })

local function findInStash(player: Player, uid: string): any?
	for _, item in InventoryService:GetStash(player) do
		if item.uid == uid then
			return item
		end
	end
	return nil
end

-- 0.48 WP03 hook: a committed appraisal (DiscoveryService marks the topic
-- "used"; discover by doing). Fires after the transaction, never before.
local appraisedCallbacks: { (Player, string) -> () } = {}
function AppraisalService:OnAppraised(callback: (Player, string) -> ())
	table.insert(appraisedCallbacks, callback)
end

-- Appraises one stash item for its fee. Returns the report, or nil and the
-- Strings key of the refusal. Server API (the remote handler and tests).
function AppraisalService:Appraise(player: Player, uid: string, useLens: boolean?): (Appraisal.Report?, string?)
	if not FeatureFlags.isEnabled("RareProvenance") or not AppraisalService.Places[PlaceInfo.kind()] then
		return nil, "Appraisal.NotHere"
	end
	if not DataService:GetData(player) or RaidService:IsInRun(player) then
		return nil, "Appraisal.NotHere"
	end
	local item = findInStash(player, uid)
	if not item then
		return nil, "Appraisal.NotInStash"
	end
	local refusal = Appraisal.refusal(item)
	if refusal then
		return nil, refusal
	end
	local report = Appraisal.report(item)
	-- OB-E-22: an unidentified find is revealed in the same step
	local reveal = if item.u == true then { uid = item.uid, clear = { "u" } } else nil
	if useLens then
		if not FeatureFlags.isEnabled("SpecialLoot047") then
			return nil, "Appraisal.NoLens"
		end
		local lens = Appraisal.lensFor(InventoryService:GetStash(player), item)
		if not lens then
			return nil, "Appraisal.NoLens"
		end
		local ok = InventoryService:Transact(
			player,
			{ reason = `AppraiseLens:{item.id}`, takeUid = lens.uid, setFields = reveal }
		)
		if not ok then
			return nil, "Appraisal.Failed"
		end
		if reveal and ProgressionService then
			ProgressionService:CatalogueEntries(player, { item.id })
		end
		report.fee = 0
		report.lens = Items[lens.id].displayName
		return report, nil
	end
	local ok, failure = InventoryService:Transact(player, {
		reason = `Appraise:{item.id}`,
		spendGold = report.fee,
		setFields = reveal,
	})
	if not ok then
		return nil, if failure == "not enough gold" then "Appraisal.NotEnoughGold" else "Appraisal.Failed"
	end
	if reveal and ProgressionService then
		ProgressionService:CatalogueEntries(player, { item.id })
	end
	for _, callback in appraisedCallbacks do
		task.spawn(callback, player, item.id)
	end
	return report, nil
end

local function onRequestAppraise(player: Player, uid: unknown, useLens: unknown)
	-- types -> range -> rate limit -> state/rules (Appraise)
	if typeof(uid) ~= "string" or #(uid :: string) == 0 or #(uid :: string) > 64 then
		return
	end
	if useLens ~= nil and typeof(useLens) ~= "boolean" then
		return
	end
	if not canAppraise(player) then
		return
	end
	local report, problem = AppraisalService:Appraise(player, uid :: string, useLens == true)
	if not report then
		Notify:FireClient(player, Text.get(problem or "Appraisal.Failed"), "bad")
		return
	end
	Report:FireClient(player, report)
	if report.identified then
		Notify:FireClient(player, Text.format("Appraisal.Identified", { name = report.name }), "good")
	end
	if report.lens then
		Notify:FireClient(player, Text.format("Appraisal.DoneLens", { name = report.name, lens = report.lens }), "info")
	else
		Notify:FireClient(player, Text.format("Appraisal.Done", { name = report.name, fee = report.fee }), "info")
	end
end

function AppraisalService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
	ProgressionService = registry.ProgressionService
end

function AppraisalService:Start()
	if AppraisalService.Places[PlaceInfo.kind()] then
		Net.get("RequestAppraise").OnServerEvent:Connect(onRequestAppraise)
	end
end

return AppraisalService
