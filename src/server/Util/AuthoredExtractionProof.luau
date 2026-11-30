--!strict
local Evidence = require(script.Parent.AuthoredQuestEvidence)
local Catalog = require(script.Parent.AuthoredCatalog)
local Regions = require(game:GetService("ReplicatedStorage").Shared.Config.Regions)
local Proof = {}

-- Inside the ordered settlement commit, before any observer, retry or new admission.
function Proof.capture(data: any, record: any)
	local asc = data.Ascension
	if not asc or asc.FirstReturn or record.Outcome ~= "Extracted" then
		return
	end
	local region = Regions.ByMapId[record.MapId]
	local reset = asc.ResetReceipts and asc.ResetReceipts[tostring(record.AscensionLineage)]
	if
		not region
		or not reset
		or reset.rank ~= record.AscensionRank
		or reset.rank < 1
		or reset.at > (record.StartedAt or 0)
	then
		return
	end
	-- An older qualifying proof without its admission region cannot be replaced with a later run.
	for _, prior in asc.Proofs or {} do
		if prior.RunId ~= record.Id then
			return
		end
	end
	asc.FirstReturn = {
		region = region.id,
		run = record.Id,
		rank = reset.rank,
		lineage = record.AscensionLineage,
		at = record.At,
		sequence = data.Stats.Extractions,
	}
end

function Proof.attach(active: any, data: any)
	local saved = data.Ascension and data.Ascension.FirstReturn
	if not saved then
		return
	end
	local req = Catalog.Quests["MAIN.038"].objective.requirements[1]
	Evidence.record(active, {
		characterId = active.characterId,
		questInstanceId = active.id,
		targetId = req.bindings.targetId,
		receiptId = saved.run,
		at = saved.at,
		source = req.source,
		verifiedPredicate = true,
		verifiedConstraints = {
			regions = true,
			outcome = true,
			after = true,
			firstMatchingReceiptOnly = true,
			minimumAscensionRank = true,
			admittedRegionFromReceipt = true,
		},
		fields = {
			expeditionId = saved.run,
			admissionReceipt = saved.run,
			regionId = saved.region,
			outcome = "Extracted",
			ascensionRankAtAdmission = saved.rank,
			ascensionResetReceiptId = "ascension:" .. saved.lineage,
			settledAt = saved.at,
			settlementSequence = saved.sequence,
		},
	})
end

function Proof.settled(runtime: any, userId: number, data: any, summary: any)
	if summary.outcome ~= "Extracted" or not summary.runId then
		return
	end
	for id, active in data.Quests.Authored or {} do
		if id == "MAIN.038" then
			Proof.attach(active, data)
		elseif
			(id == "MAIN.002" or id == "TUTORIAL.006")
			and summary.mapId == "Map1"
			and (summary.legalSalvage or 0) > 0
		then
			local req = Catalog.Quests[id].objective.requirements[1]
			runtime.record(data, id, {
				characterId = userId,
				questInstanceId = active.id,
				targetId = req.bindings.targetId,
				source = req.source,
				receiptId = summary.runId,
				at = summary.settledAt,
				verifiedPredicate = true,
				verifiedConstraints = { region = true, outcome = true, bankedLegalSalvageMinimum = true },
				fields = {
					expeditionId = summary.runId,
					outcome = summary.outcome,
					admissionReceipt = summary.runId,
					bankedLegalSalvageCount = summary.legalSalvage,
				},
			})
		end
	end
end

return table.freeze(Proof)
