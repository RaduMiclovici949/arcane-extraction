--!strict
-- 0.48 WP06 collection objectives in the Adventure Guide (PX04-27; flag
-- Loot048; docs/audits/0.48/LOOT.md). Owns nothing, grants nothing.
-- Registers one guide row per non-blocked collection (Shared/Util/
-- CollectionLog.guideRows) through AdventureGuideService:RegisterSource, the
-- WP02 contract, so a collection can be pinned as "Activity:<key>" from the
-- collection log (the pin itself goes through RequestGuide, the guide's own
-- remote). A row is eligible only while the player pinned it and the
-- collection is not complete, so the guide never pushes collections nobody
-- asked for (PX04-30). Progress comes from Shared/Util/CollectionRules.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Collections = require(Shared.Config.Collections047)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local CollectionRules = require(Shared.Util.CollectionRules)
local CollectionLog = require(Shared.Util.CollectionLog)

local CollectionGuideService = {}

local AdventureGuideService: any

-- The facts the rows read (pure over the save; read-only).
function CollectionGuideService.facts(data: any): { [string]: any }
	local facts: { [string]: any } = {}
	if not FeatureFlags.isEnabled("Loot048") or type(data) ~= "table" then
		return facts
	end
	local experience = type(data.Experience) == "table" and data.Experience or nil
	local guide = experience and type(experience.Guide) == "table" and experience.Guide or nil
	local pins = guide and type(guide.Pins) == "table" and guide.Pins or {}
	local pinned: { [string]: boolean } = {}
	for _, key in pins do
		if type(key) == "string" then
			pinned[key] = true
		end
	end
	for _, collection in Collections.Collections do
		if not collection.blocked then
			local key = CollectionLog.guideKey(collection.id)
			local progress = CollectionRules.progress(data, collection)
			facts[CollectionLog.pinFact(collection.id)] = pinned[`Activity:{key}`] == true
				and progress.live > 0
				and progress.pct < 100
		end
	end
	return facts
end

function CollectionGuideService:Init(registry)
	AdventureGuideService = registry.AdventureGuideService
end

function CollectionGuideService:Start()
	if not AdventureGuideService then
		return
	end
	AdventureGuideService:RegisterSource("Loot048.Collections", {
		facts = function(_player: Player, data: any)
			return CollectionGuideService.facts(data)
		end,
		rows = CollectionLog.guideRows(),
	})
end

return CollectionGuideService
