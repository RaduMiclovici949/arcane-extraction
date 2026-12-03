--!strict
-- Cooperative quest credit (0.46 FD42.23, WS.41, CAT.q.4). Pure, unit-tested.
-- The 43 cooperative catalog quests (credit "eligible present squad
-- participants with accepted step") share a committed piece of evidence with
-- squadmates who, at the authoritative event time, are present (alive, within
-- range of the player who produced it) and have accepted the same quest
-- (an active instance accepted before the event). Every other quest credits
-- only the individual. Each mate is finalized separately and atomically by
-- the quest owner (QuestService) against their own instance, so a mate whose
-- state changed (abandoned, expired, already matched) simply gets nothing.

local CoopCredit = {}

export type Mate = {
	userId: number,
	alive: boolean,
	distance: number?, -- studs from the evidence producer (nil = unknown / elsewhere)
	instance: { id: string, characterId: number, acceptedAt: number }?,
}

function CoopCredit.isCooperative(def: any): boolean
	return type(def) == "table" and type(def.credit) == "string" and string.find(def.credit, "squad", 1, true) ~= nil
end

-- The squadmates who get shared credit for evidence produced at `at`.
function CoopCredit.eligible(sourceUserId: number, at: number, mates: { Mate }, range: number): { Mate }
	local out: { Mate } = {}
	for _, mate in mates do
		local instance = mate.instance
		if
			mate.userId ~= sourceUserId
			and mate.alive
			and mate.distance ~= nil
			and mate.distance <= range
			and instance ~= nil
			and instance.characterId == mate.userId
			and instance.acceptedAt <= at
		then
			table.insert(out, mate)
		end
	end
	return out
end

-- A distinct receipt id per mate (receipt keys allow [%w_.:-], at most 120).
function CoopCredit.receiptFor(receiptId: string, userId: number): string?
	local key = `{receiptId}.m{userId}`
	if #key > 120 or not string.match(key, "^[%w_%.:%-]+$") then
		return nil
	end
	return key
end

-- The mate's copy of the evidence: same facts, their character and instance.
function CoopCredit.share(proof: any, mate: Mate): any?
	local receiptId = CoopCredit.receiptFor(proof.receiptId, mate.userId)
	if not receiptId or not mate.instance then
		return nil
	end
	local copy = table.clone(proof)
	copy.characterId = mate.userId
	copy.questInstanceId = mate.instance.id
	copy.receiptId = receiptId
	copy.fields = table.clone(proof.fields or {})
	copy.fields.sharedFrom = proof.characterId
	return copy
end

return table.freeze(CoopCredit)
