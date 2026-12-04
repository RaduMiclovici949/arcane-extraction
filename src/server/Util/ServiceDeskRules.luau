--!strict
-- 0.47 F professions: pure rules of the site service desks (material sinks,
-- Config/MaterialSinks047; ServiceDeskService). Lune-tested.
--   * a sink takes `quantity` owned, unbound, identified items of its template
--     from the bag in one step (each UID is gone: never delivered twice)
--   * one verified commission per sink per server cycle (UTC day): receipt
--     sink:<id>:<day> (ReceiptService, Kind MaterialSink)
--   * lawful public intake: Ghosts and Red players may deliver; the Watch
--     does not (their kit is issued, not gathered)

local Shared = game:GetService("ReplicatedStorage").Shared
local Sinks = require(Shared.Config.MaterialSinks047)

local ServiceDeskRules = {}

ServiceDeskRules.ReceiptKind = "MaterialSink"
ServiceDeskRules.DaySeconds = 86400

export type ItemLike = { uid: string, id: string, bound: boolean?, u: boolean? }

function ServiceDeskRules.receiptKey(sinkId: string, now: number): string
	return `sink:{sinkId}:{math.floor(now / ServiceDeskRules.DaySeconds)}`
end

-- types -> range of a RequestMaterialSink argument.
function ServiceDeskRules.parse(sinkId: unknown): Sinks.Sink?
	if type(sinkId) ~= "string" or #sinkId > 120 then
		return nil
	end
	return Sinks.ById[sinkId]
end

-- The bag uids a delivery of `sink` takes (nil = not enough).
function ServiceDeskRules.pick(sink: Sinks.Sink, carried: { ItemLike }): { string }?
	local out: { string } = {}
	for _, item in carried do
		if item.id == sink.item and not item.bound and not item.u then
			table.insert(out, item.uid)
			if #out >= sink.quantity then
				return out
			end
		end
	end
	return nil
end

-- How many deliverable items of `sink` the bag holds.
function ServiceDeskRules.have(sink: Sinks.Sink, carried: { ItemLike }): number
	local n = 0
	for _, item in carried do
		if item.id == sink.item and not item.bound and not item.u then
			n += 1
		end
	end
	return n
end

export type State = {
	enabled: boolean,
	alive: boolean,
	inRun: boolean,
	police: boolean,
	inReach: boolean,
	doneToday: boolean,
}

-- Why a sink can't be delivered now (Strings key) or nil (items checked by pick).
function ServiceDeskRules.refusal(s: State): string?
	if not s.enabled or not s.alive or not s.inRun then
		return "ServiceDesk.CantNow"
	end
	if s.police then
		return "ServiceDesk.WatchDoesNot"
	end
	if not s.inReach then
		return "ServiceDesk.TooFar"
	end
	if s.doneToday then
		return "ServiceDesk.DoneToday"
	end
	return nil
end

return ServiceDeskRules
