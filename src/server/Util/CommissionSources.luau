--!strict
-- 0.47 G commissions (OB-F-50; docs/audits/0.47/G/COMMISSIONS.md): the BOUND
-- Commission-family acquisition sources (Config/AcquisitionSources) and the
-- pure rule of their grant. Pure; CommissionSourceService applies it.
--
-- A commission source is granted by its trigger quest's REAL completion: the
-- quest id is in Quests.Done, which QuestService writes only inside the
-- quest's own turn-in receipt (quest047:<id>, Util/Quests047Runtime). Bible
-- claim scope: deterministic, once per character, no retry roll, so the
-- grant is its own receipt acq:<sourceId> (Shared/Util/AcquisitionKeys,
-- Kind Acquisition) and the item arrives through the existing custody path
-- (InventoryService:Deliver: stash, or the recovery inbox when it is full).
-- A pending row is never granted (its trigger is not wired yet).

local Shared = game:GetService("ReplicatedStorage").Shared
local Sources = require(Shared.Config.AcquisitionSources)
local AcquisitionKeys = require(Shared.Util.AcquisitionKeys)

local CommissionSources = {}

export type Grant = { source: string, item: string, quest: string, key: string, kind: string }

local list: { Grant } = {}
local byQuest: { [string]: { Grant } } = {}
local bySource: { [string]: Grant } = {}
for _, source in Sources.Sources do
	if source.family == "Commission" and source.status == "bound" then
		local key, kind = AcquisitionKeys.forSource(source.id, source.chance)
		assert(key and kind, `{source.id}: a commission source is deterministic (chance 1)`)
		local grant: Grant = table.freeze({
			source = source.id,
			item = source.item,
			quest = source.trigger,
			key = key :: string,
			kind = kind :: string,
		})
		table.insert(list, grant)
		bySource[source.id] = grant
		local forQuest = byQuest[source.trigger] or {}
		table.insert(forQuest, grant)
		byQuest[source.trigger] = forQuest
	end
end
for _, forQuest in byQuest do
	table.freeze(forQuest)
end

CommissionSources.List = table.freeze(list)
CommissionSources.ByQuest = table.freeze(byQuest)
CommissionSources.BySource = table.freeze(bySource)

-- The grants `data` is owed now: the trigger quest is completed and the
-- source's receipt is not recorded yet. Never anything else.
function CommissionSources.due(data: any): { Grant }
	local out: { Grant } = {}
	local quests = type(data) == "table" and data.Quests
	local done = type(quests) == "table" and quests.Done
	local receipts = type(data) == "table" and data.Receipts
	if type(done) ~= "table" or type(receipts) ~= "table" then
		return out
	end
	for _, grant in list do
		if done[grant.quest] ~= nil and receipts[grant.key] == nil then
			table.insert(out, grant)
		end
	end
	return out
end

return table.freeze(CommissionSources)
