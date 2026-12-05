--!strict
-- 0.48 WP02: the Adventure Guide's built-in fact adapters. Each fact is READ
-- from its owner (API first; the save only where the owner keeps a plain
-- record and offers no reader) at evaluation time: nothing is copied or
-- stored, nothing is written. Config/Activities rows name these facts.
--
--   place, level, inRun, status.Settlement   PlaceInfo, data.Level, RaidService
--   tutorialActive                          TutorialService:InTutorial
--   starterDue                              SpellbookService:GetStarter (SpellLearning047)
--   starterKitDue                           InventoryService:GetEquipped vs FreeClaims.StarterKit
--   recoveryInbox                           InventoryService's Recovery.Inbox
--   lossStreak, justSettled                 ExpeditionService:LossStreak, Expedition.Recent
--   admit.<map>, admitWhy.<map>             QueueService:Admission (owner text + kind)
--   watchAdmit, watchWhy, bountyRows        QueueService:PoliceAdmission, HubBountyService:Rows
--   questActive/Title/Available/Slots, quest047Active   QuestService:GuideSummary
--   contractsActive, contractSlots          ContractService's Contracts (Contracts flag)
--   studyActive, studyCollect, studyAvailable  SchoolStudyService:View + Util/SchoolStudy
--   houseOwned, craftReady.<facility>, researchReady, researchIdle   House / Crafting / Research
--   gardenReady, gardenFree                 ProfessionService:Garden + PropertyRooms (Professions047)
--   grimoireNear, grimoireChapter           Grimoire entries + GrimoireRules.progress
--   squadSize                               SquadService:GetMembers
--   nextChange                              the earliest known future boundary (one timer)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Activities = require(Shared.Config.Activities)
local Achievements = require(Shared.Config.Achievements)
local Contracts = require(Shared.Config.Contracts)
local Expedition = require(Shared.Config.Expedition)
local Grimoire = require(Shared.Config.Grimoire)
local Maps = require(Shared.Config.Maps)
local PlayerConfig = require(Shared.Config.Player)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local GardenRules = require(Shared.Util.GardenRules)
local GrimoireRules = require(Shared.Util.GrimoireRules)
local GuideGoals = require(Shared.Util.GuideGoals)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local PropertyRooms = require(Shared.Util.PropertyRooms)
local RecipeGates = require(Shared.Util.RecipeGates)
local SchoolStudy = require(Shared.Util.SchoolStudy)
local Clock = require(script.Parent.Clock)
local Spellbook = require(script.Parent.Spellbook)

local GuideSources = {}

export type Owners = { [string]: any }

local function count(list: any): number
	return if type(list) == "table" then #list else 0
end

-- The shortest wait (seconds) until a known boundary, `at` on the `base` clock.
local function soonest(current: number?, at: any, base: number): number?
	if type(at) ~= "number" or at ~= at or at <= base then
		return current
	end
	local wait = at - base
	return if current == nil or wait < current then wait else current
end

-- The Grimoire entries with the derived ones merged in (a copy: the saved
-- map is ProgressionService's and is never written here).
local function grimoireEntries(data: any): { [string]: boolean }
	local entries: { [string]: boolean } = {}
	for key, state in (if type(data.Grimoire) == "table" then data.Grimoire else {}) :: { [string]: any } do
		if type(state) == "boolean" then
			entries[key] = state
		end
	end
	local ok, derived = pcall(GrimoireRules.derive, data)
	if ok and type(derived) == "table" then
		GrimoireRules.merge(entries, derived)
	end
	return entries
end

local function starterKitDue(equipped: any): boolean
	if type(equipped) ~= "table" then
		return false
	end
	for _, grant in PlayerConfig.FreeClaims.StarterKit.items do
		if grant.equipKind == "Spell" then
			local spells = equipped.Spells
			if type(spells) == "table" and not spells[grant.equipIndex or 1] then
				return true
			end
		elseif not equipped[grant.equipKind] then
			return true
		end
	end
	return false
end

-- Every built-in fact for this player now. `o` = the service registry
-- (missing owners give no fact, so their rows are simply not eligible).
function GuideSources.collect(player: Player, data: any, o: Owners): { [string]: any }
	local now = os.time()
	local clockNow = Clock.now()
	local f: { [string]: any } = {}
	local nextChange: number? = nil
	f.place = PlaceInfo.kind()
	f.level = if type(data.Level) == "number" then data.Level else 1
	local raid = o.RaidService
	f.inRun = raid ~= nil and raid:IsInRun(player) == true
	f["status.Settlement"] = raid ~= nil and raid:HasPendingSettlement(player) == true
	f.tutorialActive = o.TutorialService ~= nil and o.TutorialService:InTutorial(player) == true
	f.starterDue = not f.inRun
		and o.SpellbookService ~= nil
		and FeatureFlags.isEnabled("SpellLearning047")
		and o.SpellbookService:GetStarter(player) == ""
	local inventory = o.InventoryService
	f.starterKitDue = not f.inRun and inventory ~= nil and starterKitDue(inventory:GetEquipped(player))
	f.recoveryInbox = count(type(data.Recovery) == "table" and data.Recovery.Inbox)
	-- expeditions (owner text + kind; a region that isn't live is "Closed")
	local expedition = o.ExpeditionService
	f.lossStreak = if expedition then expedition:LossStreak(player, nil, now) else 0
	local record = data.Expedition
	local recent = if type(record) == "table" and type(record.Recent) == "table" then record.Recent else {}
	local last = recent[#recent]
	if type(last) == "table" and last.O == "Extracted" and type(last.At) == "number" then
		f.justSettled = now - last.At < Activities.StopPointSeconds
		nextChange = soonest(nextChange, last.At + Activities.StopPointSeconds, now)
	end
	if type(record) == "table" and type(record.LastSettledAt) == "number" and record.LastSettledAt > 0 then
		nextChange = soonest(nextChange, record.LastSettledAt + Expedition.ReentryCooldownSeconds, now)
	end
	local queue = o.QueueService
	if queue then
		for _, mapId in Maps.Order do
			local text, why = queue:Admission(player, mapId)
			f[`admit.{mapId}`] = text or ""
			f[`admitWhy.{mapId}`] = why
		end
		local text, why = queue:PoliceAdmission(player)
		f.watchAdmit = text or ""
		f.watchWhy = why
	end
	f.bountyRows = if o.HubBountyService then count(o.HubBountyService:Rows()) else 0
	-- quests
	local quests = if o.QuestService then o.QuestService:GuideSummary(player) else nil
	if quests then
		f.questActive = quests.active
		f.questTitle = quests.title
		f.questAvailable = quests.available
		f.questSlots = quests.slots
		f.quest047Active = quests.active047
	end
	-- contracts (the owner is inert while its flag is off)
	if FeatureFlags.isEnabled("Contracts") and type(data.Contracts) == "table" then
		local active = count(data.Contracts.Active)
		f.contractsActive = active
		f.contractSlots = math.max(0, Contracts.MaxActive - active)
	end
	-- school study
	local view = if o.SchoolStudyService then o.SchoolStudyService:View(player) else nil
	if view then
		local remaining = SchoolStudy.remaining(view)
		f.studyActive = remaining ~= nil and remaining > 0
		f.studyCollect = remaining == 0
		if view.active then
			nextChange = soonest(nextChange, view.active.endsAt, clockNow)
		end
		local open = 0
		for _, entry in SchoolStudy.catalogue(view) do
			if entry.reason == nil then
				open += 1
			end
		end
		f.studyAvailable = open
	end
	-- the home (FA-0.47-11): crafting, research, garden
	local house = data.House
	f.houseOwned = type(house) == "table" and type(house.Tier) == "number" and house.Tier > 0
	local crafting = data.Crafting
	if type(crafting) == "table" and type(crafting.Jobs) == "table" then
		for facility, job in crafting.Jobs :: { [string]: any } do
			if type(job) == "table" and type(job.EndsAt) == "number" then
				f[`craftReady.{facility}`] = job.EndsAt <= clockNow
				nextChange = soonest(nextChange, job.EndsAt, clockNow)
			end
		end
	end
	local research = data.Research
	if type(research) == "table" then
		local active = research.Active
		if type(active) == "table" and type(active.EndsAt) == "number" then
			f.researchReady = active.EndsAt <= clockNow
			nextChange = soonest(nextChange, active.EndsAt, clockNow)
		else
			f.researchIdle = f.houseOwned and count(research.Queue) == 0
		end
	end
	local professions = o.ProfessionService
	if professions and FeatureFlags.isEnabled("Professions047") then
		local planted, ready = 0, 0
		for _, planting in professions:Garden(player) do
			planted += 1
			local left = GardenRules.remaining(planting, clockNow)
			if left <= 0 then
				ready += 1
			else
				nextChange = soonest(nextChange, clockNow + left, clockNow)
			end
		end
		f.gardenReady = ready
		f.gardenFree = math.max(0, PropertyRooms.greenhouseSlots(data) - planted)
	end
	-- the Grimoire: a chapter close to its next milestone (a reachable goal),
	-- on the LIVE denominator (0.48 ED-0.48-01: only reachable entries count)
	local entries = grimoireEntries(data)
	local liveFlags = function(flag: string): boolean
		return FeatureFlags.isEnabled(flag)
	end
	for _, chapter in Grimoire.Chapters do
		local progress = GrimoireRules.progress(entries, chapter, liveFlags)
		if progress.total > 0 then
			for _, milestone in Grimoire.Milestones do
				if progress.pct < milestone.pct then
					if milestone.pct - progress.pct <= Activities.GrimoireNearPct then
						f.grimoireNear = true
						f.grimoireChapter = chapter.displayName
					end
					break
				end
			end
		end
		if f.grimoireNear then
			break
		end
	end
	local members = if o.SquadService then o.SquadService:GetMembers(player) else nil
	f.squadSize = if members then #members else 1
	f.nextChange = nextChange -- seconds until the earliest known boundary (one timer)
	return f
end

-- What the ambition rules see (Shared/Util/GuideGoals.View).
function GuideSources.view(player: Player, data: any, o: Owners, facts: { [string]: any }): GuideGoals.View
	local learnedList = Spellbook.list(data)
	local learned: { [string]: boolean } = {}
	for _, spellId in learnedList do
		learned[spellId] = true
	end
	local owned: { [string]: boolean } = {}
	local function own(item: any)
		if type(item) == "table" and type(item.id) == "string" then
			owned[item.id] = true
		end
	end
	local inventory = o.InventoryService
	for _, item in (if inventory then inventory:GetStash(player) else {}) :: { any } do
		own(item)
	end
	local equipped = if inventory then inventory:GetEquipped(player) else nil
	if type(equipped) == "table" then
		for slot, item in equipped do
			if slot == "Spells" and type(item) == "table" then
				for _, spell in item do
					own(spell)
				end
			else
				own(item)
			end
		end
	end
	for _, item in (if type(data.Packed) == "table" then data.Packed else {}) :: { any } do
		own(item)
	end
	local level = facts.level or 1
	local study = if o.SchoolStudyService then o.SchoolStudyService:View(player) else nil
	local house = if type(data.House) == "table" then data.House else {}
	-- 0.48 guidance: feat stat values and spell mastery XP (read only; the
	-- same readers the Grimoire uses), so collection targets show numbers
	local stats: { [string]: number } = {}
	for _, achievement in Achievements.List do
		if stats[achievement.stat] == nil then
			stats[achievement.stat] = GrimoireRules.statValue(data, achievement.stat)
		end
	end
	local mastery: { [string]: number } = {}
	local extras = if type(data.Extras) == "table" then data.Extras.Mastery else nil
	for spellId, xp in (if type(extras) == "table" then extras else {}) :: { [any]: any } do
		if type(spellId) == "string" and type(xp) == "number" then
			mastery[spellId] = xp
		end
	end
	return {
		stats = stats,
		mastery = mastery,
		learned = learned,
		level = level,
		starterDue = facts.starterDue == true,
		owned = owned,
		grimoire = grimoireEntries(data),
		houseTier = if type(house.Tier) == "number" then house.Tier else 0,
		buildings = house.Buildings,
		study = study or {
			learned = learned,
			level = level,
			proven = if o.SchoolStudyService then o.SchoolStudyService:GetProven(player) else 0,
			active = nil,
			now = Clock.now(),
		},
		recipe = RecipeGates.facts(data, level, learnedList),
	}
end

return GuideSources
