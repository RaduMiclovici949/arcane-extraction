--!strict
-- 0.47 C03 the appraiser (RareProvenance flag). Owns no save data. Safe
-- hubs only (the Tavern "Appraiser" station; also answered in the
-- Neighborhood, where a home station can be placed later).
--
--   RequestAppraise(uid) -> AppraisalReport(report) to that player
--
-- The client names a stash item, never a price. The server looks up the
-- item in the stash (InventoryService, owner of items), computes the fee
-- (Shared/Util/Appraisal), takes it in one all-or-nothing transaction and
-- sends the report. A gold sink: the item itself is never changed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Appraisal = require(Shared.Util.Appraisal)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local AppraisalService = {}

local DataService: any
local InventoryService: any
local RaidService: any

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

-- Appraises one stash item for its fee. Returns the report, or nil and the
-- Strings key of the refusal. Server API (the remote handler and tests).
function AppraisalService:Appraise(player: Player, uid: string): (Appraisal.Report?, string?)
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
	local ok, failure = InventoryService:Transact(player, {
		reason = `Appraise:{item.id}`,
		spendGold = report.fee,
	})
	if not ok then
		return nil, if failure == "not enough gold" then "Appraisal.NotEnoughGold" else "Appraisal.Failed"
	end
	return report, nil
end

local function onRequestAppraise(player: Player, uid: unknown)
	-- types -> range -> rate limit -> state/rules (Appraise)
	if typeof(uid) ~= "string" or #(uid :: string) == 0 or #(uid :: string) > 64 then
		return
	end
	if not canAppraise(player) then
		return
	end
	local report, problem = AppraisalService:Appraise(player, uid :: string)
	if not report then
		Notify:FireClient(player, Text.get(problem or "Appraisal.Failed"), "bad")
		return
	end
	Report:FireClient(player, report)
	Notify:FireClient(player, Text.format("Appraisal.Done", { name = report.name, fee = report.fee }), "info")
end

function AppraisalService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
end

function AppraisalService:Start()
	if AppraisalService.Places[PlaceInfo.kind()] then
		Net.get("RequestAppraise").OnServerEvent:Connect(onRequestAppraise)
	end
end

return AppraisalService
