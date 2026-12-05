--!strict
-- Quest journal remotes (0.46; rules: Util/QuestJournal). Read-only.
--   RequestQuestJournal()      -> QuestJournal({ entries })
--   RequestQuestReplay(questId) -> QuestScene({ id, title, lines }) for a
--                                  finished main-story quest; grants nothing
-- Behind AuthoredWorld (the catalog quests).
-- 0.47 B05 (TreasureTrails flag): the same journal also lists treasure
-- trails: completed ones (receipt trail:<id>, ReceiptService) and the ones
-- running in this map (TreasureMapService:JournalTrails, clue evidence only,
-- never coordinates). No parallel journal.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local DisplayNames = require(Shared.Util.DisplayNames)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local QuestJournal = require(Util.QuestJournal)
local Catalog = require(Util.AuthoredCatalog)

local Trails = require(script.Parent.Parent.Parent.Config.TreasureTrails)
local TreasureHunt = require(Util.TreasureHunt)
local AuthoredJournal = require(Util.AuthoredJournal)
local QuestRules047 = require(Shared.Util.QuestRules047)

local QuestJournalService = {}
QuestJournalService.OptionalDependencies = { "TreasureMapService" }

local DataService: any
local ReceiptService: any
local TreasureMapService: any
local canRequest = RateLimit.new(0.5)

local function done(player: Player): { [string]: any }?
	local data = DataService:GetData(player)
	return data and data.Quests and data.Quests.Done
end

-- B05: trail rows for the journal (nil when the flag is off).
local function trailRows(player: Player): any?
	if not FeatureFlags.isEnabled("TreasureTrails") then
		return nil
	end
	local completed = {}
	for _, trail in Trails.Trails do
		if ReceiptService:Has(player, TreasureHunt.trailReceipt(trail.id)) then
			table.insert(completed, {
				id = trail.id,
				name = trail.name,
				district = AuthoredJournal.Sites[trail.home] or DisplayNames.district(trail.home),
			})
		end
	end
	return {
		completed = completed,
		active = if TreasureMapService then TreasureMapService:JournalTrails(player) else {},
	}
end

function QuestJournalService:Init(registry)
	DataService = registry.DataService
	ReceiptService = registry.ReceiptService
	TreasureMapService = registry.TreasureMapService
end

function QuestJournalService:Start()
	Net.get("RequestQuestJournal").OnServerEvent:Connect(function(player: Player)
		if not canRequest(player) or not FeatureFlags.isEnabled("AuthoredWorld") then
			return
		end
		local finished = done(player)
		if finished then
			-- 0.47 D02: the branch a finished new quest was resolved by (its method receipt)
			local function methodOf(id: string): string?
				local def = QuestRules047.def(id)
				for _, step in (def and def.steps) or {} do
					for _, branch in step.branches or {} do
						if ReceiptService:Has(player, QuestRules047.methodKey(id, branch.id)) then
							return branch.label or branch.id
						end
					end
				end
				return nil
			end
			Net.get("QuestJournal")
				:FireClient(player, { entries = QuestJournal.entries(finished, methodOf), trails = trailRows(player) })
		end
	end)
	Net.get("RequestQuestReplay").OnServerEvent:Connect(function(player: Player, questId: unknown)
		if
			typeof(questId) ~= "string"
			or #(questId :: string) > 32
			or not canRequest(player)
			or not FeatureFlags.isEnabled("AuthoredWorld")
		then
			return
		end
		local finished = done(player)
		local lines = finished and QuestJournal.scene(finished, questId :: string)
		if lines then
			Net.get("QuestScene")
				:FireClient(player, { id = questId, title = Catalog.Quests[questId :: string].title, lines = lines })
		end
	end)
end

return QuestJournalService
