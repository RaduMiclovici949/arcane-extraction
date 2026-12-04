--!strict
-- 0.47 G03 regional collections, completion achievements and legendary
-- journeys (Config/Collections047). Pure and shared: RegionalCollectionService
-- decides and pays with it, the client draws the same numbers, Lune pins it.
--
-- Discovery, not custody. An entry counts once a permanent record proves the
-- player legitimately met it; it is never "currently owned":
--   item / Flex / boss reward  the save's Grimoire map holds its id (Discovered
--                              = picked up or owned once, Catalogued =
--                              extracted; GrimoireService, server facts only)
--   furniture piece            the Grimoire entry, the permanent unlock
--                              "Furniture_<id>", or the finale quest that earns
--                              the right to place it (Util/FurnitureRules.questOf)
--   secret                     its Atlas entry "Place:<id>" (solved)
--   bestiary entry             its Grimoire entry "Enemy:<subject>" (observed
--                              or verified)
-- Selling, trading, losing on death or Ascending never removes any of these
-- (Grimoire / Unlocks / Quests are preserved by Util/Ascension), so progress
-- never goes back. No preview, replica or client claim writes them.
--
-- Denominator: the collection's LIVE entries, whose record can exist today
-- (a Grimoire entry, or a quest-earned furniture right). An authored entry
-- whose source is still pending counts once its source goes live; a bigger
-- denominator never revokes a paid milestone (permanent marker unlocks, like
-- the Grimoire's M9.8 rule). A blocked collection (Fish, FA-0.47-09) has no
-- live entry: 0 %, never pays.
--
-- One-time payments: ReceiptService:Claim with the receipt keys below, plus
-- a permanent marker unlock that stops any later payment.
--
-- 0.47 H (OB-G-26): a journey with an authored finale (Config/JourneyFinales047)
-- completes only when its five verified facts are done AND its finale scene
-- was performed at its site (marker "LegendFinale_<journey>", written by
-- JourneyFinaleService only when stepsDone held). A journey already paid
-- before stays paid (its marker), nothing is revoked.

local Shared = script.Parent.Parent
local Collections = require(Shared.Config.Collections047)
local Grimoire = require(Shared.Config.Grimoire)
local Items = require(Shared.Config.Items)
local Bestiary047 = require(Shared.Config.Bestiary047)
local Exploration047 = require(Shared.Config.Exploration047)
local Furniture = require(Shared.Config.Furniture)
local Quests047 = require(Shared.Config.Quests047)
local Research047 = require(Shared.Config.Research047)
local Bosses047 = require(Shared.Config.Bosses047)
local JourneyFinales = require(Shared.Config.JourneyFinales047)
local DeepExpeditions = require(Shared.Config.DeepExpeditions)
local FurnitureRules = require(script.Parent.FurnitureRules)
local GrimoireRules = require(script.Parent.GrimoireRules)
local Text = require(script.Parent.Text)

local CollectionRules = {}

export type Progress = { recorded: number, live: number, authored: number, pct: number }
export type EntryKind = "item" | "furniture" | "secret" | "bestiary"

local bestiaryById: { [string]: any } = {}
for _, entry in Bestiary047.List do
	bestiaryById[entry.id] = entry
end

-- What an entry id is in the runtime (nil = it does not resolve).
function CollectionRules.kindOf(entryId: string): EntryKind?
	if Furniture.Catalog047[entryId] and not Furniture.Catalog047[entryId].display then
		return "furniture"
	elseif Items[entryId] then
		return "item"
	elseif bestiaryById[entryId] then
		return "bestiary"
	elseif Exploration047.SecretById[entryId] then
		return "secret"
	end
	return nil
end

-- The Grimoire key that records this entry (nil = none).
function CollectionRules.recordKey(entryId: string): string?
	local kind = CollectionRules.kindOf(entryId)
	if kind == "item" or kind == "furniture" then
		return entryId
	elseif kind == "bestiary" then
		return bestiaryById[entryId].key
	elseif kind == "secret" then
		return `Place:{entryId}`
	end
	return nil
end

-- Can a record of this entry exist today?
function CollectionRules.isLive(entryId: string): boolean
	local key = CollectionRules.recordKey(entryId)
	if key and Grimoire.ChapterOf[key] ~= nil then
		return true
	end
	return CollectionRules.kindOf(entryId) == "furniture" and FurnitureRules.questOf(entryId) ~= nil
end

local function questDone(data: any, questId: string): boolean
	local quests = type(data.Quests) == "table" and data.Quests or nil
	return quests ~= nil and type(quests.Done) == "table" and quests.Done[questId] ~= nil
end

-- Has this player's permanent journal recorded the entry? (never custody)
function CollectionRules.recorded(data: any, entryId: string): boolean
	if type(data) ~= "table" then
		return false
	end
	local key = CollectionRules.recordKey(entryId)
	if key and type(data.Grimoire) == "table" and data.Grimoire[key] ~= nil then
		return true
	end
	if CollectionRules.kindOf(entryId) == "furniture" then
		local unlocks = type(data.Unlocks) == "table" and data.Unlocks or {}
		if unlocks[`Furniture_{entryId}`] then
			return true
		end
		local quest = FurnitureRules.questOf(entryId)
		return quest ~= nil and questDone(data, quest)
	end
	return false
end

function CollectionRules.progress(data: any, collection: Collections.Collection): Progress
	local recorded, live = 0, 0
	if not collection.blocked then
		for _, entryId in collection.entries do
			if CollectionRules.isLive(entryId) then
				live += 1
				if CollectionRules.recorded(data, entryId) then
					recorded += 1
				end
			end
		end
	end
	-- floored like the Grimoire (24.9 % is not 25 %); nothing live = 0 %
	local pct = if live > 0 then math.floor(recorded * 100 / live) else 0
	return { recorded = recorded, live = live, authored = #collection.entries, pct = pct }
end

function CollectionRules.percentOf(data: any, collectionId: string): number
	local collection = Collections.ById[collectionId]
	return if collection then CollectionRules.progress(data, collection).pct else 0
end

---------------------------------------------------------------------------
-- One-time payments (receipt key + permanent marker unlock)
---------------------------------------------------------------------------

function CollectionRules.milestoneReceipt(collectionId: string, pct: number): string
	return `coll:{collectionId}:{pct}`
end
function CollectionRules.milestoneMarker(collectionId: string, pct: number): string
	return `Collection_{collectionId}_{pct}`
end
function CollectionRules.plaqueId(collectionId: string): string
	return `Plaque_{collectionId}` -- the display plaque recognition (no item)
end
function CollectionRules.achievementReceipt(achievementId: string): string
	return `collach:{achievementId}`
end
function CollectionRules.achievementMarker(achievementId: string): string
	return `Feat047_{achievementId}`
end
function CollectionRules.journeyReceipt(journeyId: string): string
	return `legend:{journeyId}`
end
function CollectionRules.journeyMarker(journeyId: string): string
	return `Legend_{journeyId}`
end
-- The deep route step, latched once seen (its route receipts are run-scoped
-- and pruned after a week; the latch keeps the verified fact for good).
function CollectionRules.deepLatch(journeyId: string, step: number): string
	return `LegendStep_{journeyId}_{step}`
end

local function marked(data: any, marker: string): boolean
	return type(data.Unlocks) == "table" and data.Unlocks[marker] ~= nil
end

-- Milestones reached and not yet paid.
function CollectionRules.dueMilestones(data: any, collection: Collections.Collection): { Collections.Milestone }
	local due = {}
	if collection.blocked then
		return due
	end
	local pct = CollectionRules.progress(data, collection).pct
	for _, milestone in collection.milestones do
		if pct >= milestone.pct and not marked(data, CollectionRules.milestoneMarker(collection.id, milestone.pct)) then
			table.insert(due, milestone)
		end
	end
	return due
end

-- Completion achievements whose condition holds and that are not yet earned.
function CollectionRules.dueAchievements(data: any): { Collections.Achievement }
	local due = {}
	for _, achievement in Collections.Achievements do
		if
			not achievement.blocked
			and not marked(data, CollectionRules.achievementMarker(achievement.id))
			and CollectionRules.percentOf(data, achievement.collection) >= achievement.percent
		then
			table.insert(due, achievement)
		end
	end
	return due
end

---------------------------------------------------------------------------
-- Legendary journeys: each step reads an existing verified fact
---------------------------------------------------------------------------

-- The last stage receipt of a deep route (paid only after an extraction).
function CollectionRules.deepFinalReceipt(routeId: string): string?
	local route = DeepExpeditions.ById[routeId]
	local stages = route and route.stages
	return if stages and #stages > 0 then stages[#stages].receipt else nil
end

-- Did a run ever pay this route's final stage? (keys deep:<runId>:<receipt>)
function CollectionRules.deepCompleted(receipts: any, routeId: string): boolean
	local final = CollectionRules.deepFinalReceipt(routeId)
	if not final or type(receipts) ~= "table" then
		return false
	end
	local suffix = `:{final}`
	local prefix = DeepExpeditions.ReceiptPrefix
	for key in receipts :: { [any]: any } do
		if type(key) == "string" and string.sub(key, 1, #prefix) == prefix and string.sub(key, -#suffix) == suffix then
			return true
		end
	end
	return false
end

-- The boss challenge's own title unlock (granted only to a challenger who
-- passed it: EncounterService, Util/BossRules047.challengeTitle).
function CollectionRules.challengeTitle(bossId: string): string?
	local boss = Bosses047.ById[bossId]
	return if boss then boss.title else Bosses047.InheritedTitles[bossId]
end

-- Does the fact a step names exist in the runtime config? (nil = no such fact)
function CollectionRules.stepFact(step: Collections.Step): string?
	if step.kind == "regional_story" then
		return if Quests047.ById[step.target] then "Quests.Done" else nil
	elseif step.kind == "boss_challenge" then
		return if CollectionRules.challengeTitle(step.target) then "Unlocks.Cosmetic_<challenge title>" else nil
	elseif step.kind == "collection" then
		return if Collections.ById[step.target] and step.percent then "collection percent" else nil
	elseif step.kind == "deep_expedition" then
		return if CollectionRules.deepFinalReceipt(step.target) then "Receipts deep:<run>:<final stage>" else nil
	elseif step.kind == "research" then
		return if Research047.ById[step.target] then "Research.Done" else nil
	end
	return nil
end

-- Is the step satisfied by its real fact? `journeyId` / `index` read the
-- deep route latch.
function CollectionRules.stepDone(data: any, step: Collections.Step, journeyId: string?, index: number?): boolean
	if type(data) ~= "table" or CollectionRules.stepFact(step) == nil then
		return false
	end
	if step.kind == "regional_story" then
		return questDone(data, step.target)
	elseif step.kind == "boss_challenge" then
		local title = CollectionRules.challengeTitle(step.target)
		return title ~= nil and marked(data, `Cosmetic_{title}`)
	elseif step.kind == "collection" then
		return CollectionRules.percentOf(data, step.target) >= (step.percent or 101)
	elseif step.kind == "deep_expedition" then
		if journeyId and index and marked(data, CollectionRules.deepLatch(journeyId, index)) then
			return true
		end
		return CollectionRules.deepCompleted(data.Receipts, step.target)
	elseif step.kind == "research" then
		local research = type(data.Research) == "table" and data.Research.Done or nil
		return type(research) == "table" and table.find(research, step.target) ~= nil
	end
	return false
end

-- Deep steps whose fact is visible now but not latched yet: { index }.
function CollectionRules.deepToLatch(data: any, journey: Collections.Journey): { number }
	local list = {}
	for index, step in journey.steps do
		if
			step.kind == "deep_expedition"
			and not marked(data, CollectionRules.deepLatch(journey.id, index))
			and CollectionRules.deepCompleted(data.Receipts, step.target)
		then
			table.insert(list, index)
		end
	end
	return list
end

-- 0.47 H (OB-G-26): the finale scene's receipt and permanent marker.
function CollectionRules.finaleReceipt(journeyId: string): string
	return `legendfinale:{journeyId}`
end
function CollectionRules.finaleMarker(journeyId: string): string
	return `LegendFinale_{journeyId}`
end

-- Every one of the journey's verified facts (the five bible steps).
function CollectionRules.stepsDone(data: any, journey: Collections.Journey): boolean
	for index, step in journey.steps do
		if not CollectionRules.stepDone(data, step, journey.id, index) then
			return false
		end
	end
	return true
end

-- Was the journey's finale performed? (true when it has no authored finale)
function CollectionRules.finaleDone(data: any, journey: Collections.Journey): boolean
	if not JourneyFinales.ByJourney[journey.id] then
		return true
	end
	return type(data) == "table" and marked(data, CollectionRules.finaleMarker(journey.id))
end

-- May the finale be performed now? (every fact done, not performed yet)
function CollectionRules.finaleReady(data: any, journey: Collections.Journey): boolean
	return JourneyFinales.ByJourney[journey.id] ~= nil
		and not CollectionRules.finaleDone(data, journey)
		and CollectionRules.stepsDone(data, journey)
end

function CollectionRules.journeyDone(data: any, journey: Collections.Journey): boolean
	return CollectionRules.stepsDone(data, journey) and CollectionRules.finaleDone(data, journey)
end

-- Journeys complete and not yet rewarded.
function CollectionRules.dueJourneys(data: any): { Collections.Journey }
	local due = {}
	for _, journey in Collections.Journeys do
		if
			not marked(data, CollectionRules.journeyMarker(journey.id)) and CollectionRules.journeyDone(data, journey)
		then
			table.insert(due, journey)
		end
	end
	return due
end

---------------------------------------------------------------------------
-- Snapshot (server -> owner only; the client resolves names from config)
---------------------------------------------------------------------------

-- `custody` = template ids the player holds right now (stash / equipped):
-- shown beside the record, never counted (the Trophy Gallery displays need
-- the item itself: Util/FurnitureRules).
function CollectionRules.snapshot(data: any, custody: { [string]: boolean }?): { [string]: any }
	local collections = {}
	for _, collection in Collections.Collections do
		local progress = CollectionRules.progress(data, collection)
		local states: { number } = {} -- per entry: 0 not live, 1 live, 2 recorded, 3 recorded + held now
		for i, entryId in collection.entries do
			local live = not collection.blocked and CollectionRules.isLive(entryId)
			local state = if not live then 0 elseif CollectionRules.recorded(data, entryId) then 2 else 1
			if state == 2 and custody and custody[entryId] then
				state = 3
			end
			states[i] = state
		end
		local paid: { number } = {}
		for _, milestone in collection.milestones do
			if marked(data, CollectionRules.milestoneMarker(collection.id, milestone.pct)) then
				table.insert(paid, milestone.pct)
			end
		end
		table.insert(collections, {
			id = collection.id,
			recorded = progress.recorded,
			live = progress.live,
			authored = progress.authored,
			pct = progress.pct,
			paid = paid,
			states = states,
		})
	end
	local achievements: { string } = {}
	for _, achievement in Collections.Achievements do
		if marked(data, CollectionRules.achievementMarker(achievement.id)) then
			table.insert(achievements, achievement.id)
		end
	end
	local journeys = {}
	for _, journey in Collections.Journeys do
		local steps: { boolean } = {}
		for index, step in journey.steps do
			steps[index] = CollectionRules.stepDone(data, step, journey.id, index)
		end
		table.insert(journeys, {
			id = journey.id,
			steps = steps,
			rewarded = marked(data, CollectionRules.journeyMarker(journey.id)),
			finale = CollectionRules.finaleDone(data, journey), -- 0.47 H OB-G-26
		})
	end
	return { collections = collections, achievements = achievements, journeys = journeys }
end

-- Readable name of a step's target (client view).
function CollectionRules.stepTargetName(step: Collections.Step): string
	if step.kind == "regional_story" and Quests047.ById[step.target] then
		return Quests047.ById[step.target].title
	elseif step.kind == "boss_challenge" and Bosses047.ById[step.target] then
		return Bosses047.ById[step.target].name
	elseif step.kind == "collection" and Collections.ById[step.target] then
		return Collections.ById[step.target].name
	elseif step.kind == "deep_expedition" and DeepExpeditions.ById[step.target] then
		return DeepExpeditions.ById[step.target].name
	elseif step.kind == "research" and Research047.ById[step.target] then
		return Research047.ById[step.target].displayName
	end
	return step.target
end

-- Readable name of an entry (client view and Notify).
function CollectionRules.entryName(entryId: string): string
	local kind = CollectionRules.kindOf(entryId)
	if kind == "item" or kind == "furniture" then
		return Items[entryId].displayName
	elseif kind == "bestiary" then
		return bestiaryById[entryId].name
	elseif kind == "secret" then
		return Exploration047.SecretById[entryId].name
	end
	return entryId
end

-- 0.47 G seams (OB-G-27): the completion achievements this save has earned,
-- read from their permanent markers ("Feat047_<id>", granted only by the paid
-- "collach:<id>" claim), in catalogue order. `at` = that receipt's time while
-- the receipt is kept (nil after pruning). The 23 baseline achievements are
-- not here (Progress.Achievements), so nothing is listed twice.
function CollectionRules.earnedAchievements(data: any): { { id: string, displayName: string, at: number? } }
	local list = {}
	local unlocks = type(data) == "table" and data.Unlocks or nil
	if type(unlocks) ~= "table" then
		return list
	end
	local receipts = if type(data.Receipts) == "table" then data.Receipts else {}
	for _, achievement in Collections.Achievements do
		if not achievement.blocked and unlocks[CollectionRules.achievementMarker(achievement.id)] then
			local receipt = receipts[CollectionRules.achievementReceipt(achievement.id)]
			table.insert(list, {
				id = achievement.id,
				displayName = achievement.displayName,
				at = if type(receipt) == "table" and type(receipt.At) == "number" then receipt.At else nil,
			})
		end
	end
	return list
end

-- 0.47 G seams (OB-G-25): the display plaques a house shows on its trophy
-- wall, from the permanent unlocks only: a collection's "Plaque_<collection>"
-- (100 % milestone or its completion achievement) and a Grimoire chapter's
-- "Trophy_Grimoire<chapter>" (100 % milestone). Recognition, never an item.
export type Plaque = { id: string, label: string, kind: "Collection" | "Grimoire" }
function CollectionRules.displayPlaques(data: any): { Plaque }
	local list: { Plaque } = {}
	local unlocks = type(data) == "table" and data.Unlocks or nil
	if type(unlocks) ~= "table" then
		return list
	end
	for _, chapter in Grimoire.Chapters do
		local id = GrimoireRules.trophyId(chapter.id)
		if unlocks[id] then
			table.insert(list, {
				id = id,
				label = Text.format("Collections.PlaqueGrimoire", { chapter = chapter.displayName }),
				kind = "Grimoire",
			})
		end
	end
	for _, collection in Collections.Collections do
		local id = CollectionRules.plaqueId(collection.id)
		if not collection.blocked and unlocks[id] then
			table.insert(list, { id = id, label = collection.name, kind = "Collection" })
		end
	end
	return list
end

return CollectionRules
