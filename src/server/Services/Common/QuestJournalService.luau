--!strict
-- Quest journal remotes (0.46; rules: Util/QuestJournal). Read-only.
--   RequestQuestJournal()      -> QuestJournal({ entries })
--   RequestQuestReplay(questId) -> QuestScene({ id, title, lines }) for a
--                                  finished main-story quest; grants nothing
-- Behind AuthoredWorld (the catalog quests).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local QuestJournal = require(Util.QuestJournal)
local Catalog = require(Util.AuthoredCatalog)

local QuestJournalService = {}

local DataService: any
local canRequest = RateLimit.new(0.5)

local function done(player: Player): { [string]: any }?
	local data = DataService:GetData(player)
	return data and data.Quests and data.Quests.Done
end

function QuestJournalService:Init(registry)
	DataService = registry.DataService
end

function QuestJournalService:Start()
	Net.get("RequestQuestJournal").OnServerEvent:Connect(function(player: Player)
		if not canRequest(player) or not FeatureFlags.isEnabled("AuthoredWorld") then
			return
		end
		local finished = done(player)
		if finished then
			Net.get("QuestJournal"):FireClient(player, { entries = QuestJournal.entries(finished) })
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
