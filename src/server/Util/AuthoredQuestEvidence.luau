--!strict
-- The quest owner passes committed facts here. No remotes accept evidence.
local Catalog = require(script.Parent.AuthoredCatalog)
local Ledger = require(script.Parent.ReceiptLedger)

export type Instance = {
	id: string,
	characterId: number,
	questId: string,
	acceptedAt: number,
	targets: { [string]: boolean }?,
	matched: { [string]: string },
	receipts: { [string]: boolean },
}
export type Evidence = {
	characterId: number,
	questInstanceId: string,
	targetId: string,
	source: string,
	receiptId: string,
	at: number,
	fields: { [string]: any },
	verifiedConstraints: { [string]: boolean }?,
	authorizedBranch: boolean?,
	verifiedPredicate: boolean?,
}

local Rules = {}

function Rules.available(def: any, completed: { [string]: number }, level: number, rank: number): boolean
	if completed[def.id] or def["repeat"] ~= nil then
		return false
	end
	local activation = def.activation
	if level < (activation.minimumWizardLevel or 1) or rank < (activation.minimumAscensionRank or 0) then
		return false
	end
	for _, id in activation.completedQuestIds do
		if not completed[id] then
			return false
		end
	end
	return true
end

function Rules.new(
	characterId: number,
	questId: string,
	instanceId: string,
	now: number,
	targets: { [string]: boolean }?
): Instance?
	local def = Catalog.Quests[questId]
	if not def or not Ledger.validKey(instanceId) then
		return nil
	end
	return {
		id = instanceId,
		characterId = characterId,
		questId = questId,
		acceptedAt = now,
		targets = targets and table.clone(targets),
		matched = {},
		receipts = {},
	}
end

local function matches(requirement: any, evidence: Evidence): boolean
	if requirement.source ~= evidence.source then
		return false
	end
	local bindings = requirement.bindings
	if requirement.targetMatch == "registered_authorized_branch_target" then
		if not evidence.authorizedBranch or not table.find(bindings.allowedTargetIds, evidence.targetId) then
			return false
		end
	elseif requirement.targetMatch == "verify_named_receipt_predicate" then
		if not evidence.verifiedPredicate or evidence.targetId ~= bindings.targetId then
			return false
		end
	elseif requirement.targetMatch ~= "exact_authoring_binding" or evidence.targetId ~= bindings.targetId then
		return false
	end
	for key, value in bindings do
		if key ~= "targetId" and key ~= "allowedTargetIds" and evidence.fields[key] ~= value then
			return false
		end
	end
	for _, key in requirement.evidenceFields do
		if
			key ~= "characterId"
			and key ~= "questInstanceId"
			and key ~= "targetId"
			and key ~= "receiptId"
			and evidence.fields[key] == nil
		then
			return false
		end
	end
	return true
end

function Rules.record(instance: Instance, evidence: Evidence): boolean
	local def = Catalog.Quests[instance.questId]
	if
		not def
		or not Ledger.validKey(evidence.receiptId)
		or instance.receipts[evidence.receiptId]
		or evidence.characterId ~= instance.characterId
		or evidence.questInstanceId ~= instance.id
		or (instance.targets and not instance.targets[evidence.targetId])
		or (
			evidence.at < instance.acceptedAt
			and (def.activation.receiptMustFollowActivation or not def.activation.creditCanUseSettledReceipt)
		)
	then
		return false
	end
	local objective = def.objective
	for constraint in objective.constraints do
		if not evidence.verifiedConstraints or not evidence.verifiedConstraints[constraint] then
			return false
		end
	end
	for _, requirement in objective.requirements do
		if not instance.matched[requirement.id] then
			if matches(requirement, evidence) then
				instance.matched[requirement.id] = evidence.targetId
				instance.receipts[evidence.receiptId] = true
				return true
			end
			if objective.aggregate == "ordered_all" then
				return false
			end
		end
	end
	return false
end

function Rules.progress(instance: Instance): (number, number)
	local def = Catalog.Quests[instance.questId]
	if not def then
		return 0, 0
	end
	local matched = 0
	for _, requirement in def.objective.requirements do
		if instance.matched[requirement.id] then
			matched += 1
		end
	end
	return matched, #def.objective.requirements
end

return table.freeze(Rules)
