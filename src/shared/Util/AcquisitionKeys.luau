--!strict
-- 0.47 B02 receipt keys for special-acquisition sources (Config/
-- AcquisitionSources). Pure. The key names one reward fact forever, so a
-- source's grant goes through ReceiptService:Claim(player, key, kind, apply)
-- with exactly these strings (server/Util/ReceiptLedger key rules:
-- 1-120 chars of letters, digits and _ . : -).
--   deterministic source (chance 1): once per character
--       "acq:<sourceId>", Kind "Acquisition"
--   rolled source (chance < 1): once per committed eligible instance
--       "acqroll:<sourceId>:<instanceId>", Kind "AcquisitionRoll"
-- The instance id is server-generated (event instance, socket refill...),
-- never sent by a client.

local AcquisitionKeys = {}

AcquisitionKeys.ClaimKind = "Acquisition"
AcquisitionKeys.RollKind = "AcquisitionRoll"

export type Scope = "character" | "instance"

function AcquisitionKeys.scope(chance: number): Scope
	return if chance >= 1 then "character" else "instance"
end

-- Receipt key and Kind for one grant of `sourceId`; nil when a rolled
-- source has no instance id (it can't be claimed without one).
function AcquisitionKeys.forSource(sourceId: string, chance: number, instanceId: string?): (string?, string?)
	if AcquisitionKeys.scope(chance) == "character" then
		return `acq:{sourceId}`, AcquisitionKeys.ClaimKind
	end
	if type(instanceId) ~= "string" or instanceId == "" then
		return nil, nil
	end
	return `acqroll:{sourceId}:{instanceId}`, AcquisitionKeys.RollKind
end

-- 0.47 F professions: a work / gather source (bible claim scope "per committed
-- eligible instance", even at probability 1) and a restoration cache overlay
-- (one per committed restoration service): once per server-generated
-- instance id. "acqwork:<sourceId>:<instanceId>", Kind "AcquisitionWork"
-- (instance-scoped: short retention, ReceiptLedger.RetentionByKind).
AcquisitionKeys.WorkKind = "AcquisitionWork"

function AcquisitionKeys.forWork(sourceId: string, instanceId: string): (string?, string?)
	if type(instanceId) ~= "string" or instanceId == "" then
		return nil, nil
	end
	return `acqwork:{sourceId}:{instanceId}`, AcquisitionKeys.WorkKind
end

return AcquisitionKeys
