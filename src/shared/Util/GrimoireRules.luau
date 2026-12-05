--!strict
-- Grimoire entry states, chapter progress and milestone rewards (0.46 M9.7,
-- M9.8, CC.8; Config/Grimoire). Pure and shared: the server decides with it
-- (ProgressionService owns the save's Grimoire map, GrimoireService runs the
-- hooks and rewards) and the client draws the same numbers.
--
-- States: key absent = Unknown, false = Discovered, true = Catalogued. Every
-- change is an upgrade (Unknown -> Discovered -> Catalogued, or straight to
-- Catalogued); nothing here ever turns true back into false or removes a key.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Shared.Config
local Grimoire = require(Config.Grimoire)
local Progression03 = require(Config.Progression03)
local Regions = require(Config.Regions)
local Achievements = require(Config.Achievements)
local FeatureFlags = require(script.Parent.FeatureFlags)
local GrimoireLive = require(script.Parent.GrimoireLive)

export type State = "Unknown" | "Discovered" | "Catalogued"
export type Entries = { [string]: boolean }
export type Progress = { catalogued: number, discovered: number, total: number, pct: number }

local GrimoireRules = {}

function GrimoireRules.state(entries: Entries?, key: string): State
	local value = entries and entries[key]
	return if value == true then "Catalogued" elseif value == false then "Discovered" else "Unknown"
end

local function validKey(key: any): boolean
	return type(key) == "string" and #key > 0 and #key <= 80
end

-- Unknown -> Discovered. True when the entry changed.
function GrimoireRules.discover(entries: Entries, key: string): boolean
	if not validKey(key) or entries[key] ~= nil then
		return false
	end
	entries[key] = false
	return true
end

-- Unknown / Discovered -> Catalogued. True when the entry changed.
function GrimoireRules.catalogue(entries: Entries, key: string): boolean
	if not validKey(key) or entries[key] == true then
		return false
	end
	entries[key] = true
	return true
end

-- Applies derived states (upgrades only). Returns the number of changes.
function GrimoireRules.merge(entries: Entries, derived: Entries): number
	local changed = 0
	for key, catalogued in derived do
		local did = if catalogued then GrimoireRules.catalogue(entries, key) else GrimoireRules.discover(entries, key)
		if did then
			changed += 1
		end
	end
	return changed
end

-- 0.48 ED-0.48-01: the flag reader the live denominator uses (server: the
-- real flags; client: GrimoireLive.fromTable(snapshot.liveFlags)).
export type IsOn = GrimoireLive.IsOn

local function serverFlags(flag: string): boolean
	return FeatureFlags.isEnabled(flag)
end

-- The chapter's live entries under `isOn` (ED-0.48-01): an entry whose every
-- acquisition source is gated off is neither listed nor counted. Order kept.
function GrimoireRules.liveEntries(chapter: Grimoire.Chapter, isOn: IsOn?): { string }
	local read = GrimoireLive.reader(isOn or serverFlags)
	local out: { string } = {}
	for _, key in chapter.entries do
		if GrimoireLive.live(key, read) then
			table.insert(out, key)
		end
	end
	return out
end

-- Is this one entry live (listed / counted) under `isOn`?
function GrimoireRules.isLive(key: string, isOn: IsOn?): boolean
	return GrimoireLive.live(key, isOn or serverFlags)
end

-- How far a chapter is, over its LIVE entries (ED-0.48-01). pct is floored
-- (24.9 % is not 25 %); a chapter with no live entry is 0 % (never due).
function GrimoireRules.progress(entries: Entries?, chapter: Grimoire.Chapter, isOn: IsOn?): Progress
	local catalogued, discovered = 0, 0
	local live = GrimoireRules.liveEntries(chapter, isOn)
	for _, key in live do
		local value = entries and entries[key]
		if value == true then
			catalogued += 1
		elseif value == false then
			discovered += 1
		end
	end
	local total = #live
	return {
		catalogued = catalogued,
		discovered = discovered,
		total = total,
		pct = if total > 0 then math.floor(catalogued * 100 / total) else 0,
	}
end

-- Permanent proof a milestone was paid (data.Unlocks, version independent).
function GrimoireRules.markerId(chapterId: string, pct: number): string
	return `Grimoire_{chapterId}_{pct}`
end

function GrimoireRules.receiptKey(chapter: Grimoire.Chapter, pct: number): string
	return `grimoire:{chapter.id}:{pct}:v{chapter.version}`
end

function GrimoireRules.emblemId(chapterId: string): string
	return `Emblem_Grimoire{chapterId}`
end

function GrimoireRules.trophyId(chapterId: string): string
	return `Trophy_Grimoire{chapterId}`
end

-- 0.47 G seams (OB-G-51): the whole Grimoire is complete once every chapter's
-- 100 % milestone has been paid (its permanent marker; nothing is revoked
-- when a later version grows a chapter). CompleteMarker is the durable
-- second guard of the one-time Aether Shard grant (receipt
-- shards:grimoire:complete, ProgressionService:GrantShards).
GrimoireRules.CompleteMarker = "Grimoire_Complete"
GrimoireRules.CompleteShardKey = "grimoire:complete"

function GrimoireRules.complete(unlocks: { [string]: any }?): boolean
	if type(unlocks) ~= "table" or #Grimoire.Chapters == 0 then
		return false
	end
	for _, chapter in Grimoire.Chapters do
		if not unlocks[GrimoireRules.markerId(chapter.id, 100)] then
			return false
		end
	end
	return true
end

-- Milestones reached and not yet paid. `paid(markerId)` reads the permanent
-- markers, so a milestone paid at an older version is never paid again.
-- 0.48 ED-0.48-01: judged on the live denominator; a milestone already paid
-- (its marker) is never paid again, whatever the denominator does later.
function GrimoireRules.due(
	chapter: Grimoire.Chapter,
	entries: Entries?,
	paid: (markerId: string) -> boolean,
	isOn: IsOn?
): { Grimoire.Milestone }
	local pct = GrimoireRules.progress(entries, chapter, isOn).pct
	local result: { Grimoire.Milestone } = {}
	for _, milestone in Grimoire.Milestones do
		if pct >= milestone.pct and not paid(GrimoireRules.markerId(chapter.id, milestone.pct)) then
			table.insert(result, milestone)
		end
	end
	return result
end

-- "250 gold tier-normalized": GoldPerTier x the highest region tier whose
-- minimum level the player has reached.
function GrimoireRules.goldFor(level: number): number
	local tier = 1
	for _, region in Regions.List do
		if level >= region.minLevel and region.tier > tier then
			tier = region.tier
		end
	end
	return Grimoire.GoldPerTier * tier
end

-- What the milestone grants, as unlock ids (gold separately).
function GrimoireRules.unlocksOf(chapter: Grimoire.Chapter, milestone: Grimoire.Milestone): { string }
	local list: { string } = {}
	if milestone.emblem then
		table.insert(list, GrimoireRules.emblemId(chapter.id))
	end
	if milestone.cosmetic then
		table.insert(list, `Cosmetic_{chapter.cosmetic}`)
	end
	if milestone.title then
		table.insert(list, `Cosmetic_{chapter.title}`)
	end
	if milestone.trophy then
		table.insert(list, GrimoireRules.trophyId(chapter.id))
	end
	return list
end

-- Paid milestones per chapter, from the save's Unlocks.
function GrimoireRules.paid(unlocks: { [string]: any }?): { [string]: { number } }
	local result: { [string]: { number } } = {}
	for _, chapter in Grimoire.Chapters do
		local list: { number } = {}
		for _, milestone in Grimoire.Milestones do
			if unlocks and unlocks[GrimoireRules.markerId(chapter.id, milestone.pct)] then
				table.insert(list, milestone.pct)
			end
		end
		result[chapter.id] = list
	end
	return result
end

local function count(t: any, onlyTrue: boolean?): number
	local n = 0
	for _, value in (if type(t) == "table" then t else {}) :: { [any]: any } do
		if not onlyTrue or value == true then
			n += 1
		end
	end
	return n
end

function GrimoireRules.masteryRank(xp: number): number
	local rank = 1
	for i, need in Progression03.MasteryRanks do
		if xp >= need then
			rank = i
		end
	end
	return rank
end

-- Value of an achievement's counted stat (same sources as AchievementService).
function GrimoireRules.statValue(data: any, stat: string): number
	if stat == "Grimoire" then
		return count(data.Grimoire, true)
	elseif stat == "Atlas" then
		return count(data.Progress and data.Progress.Atlas)
	elseif stat == "Ascension" then
		return if type(data.Ascension) == "table" then data.Ascension.Rank or 0 else 0
	end
	local value = type(data.Stats) == "table" and data.Stats[stat]
	return if type(value) == "number" then value else 0
end

local function known(key: string): boolean
	return Grimoire.ChapterOf[key] ~= nil
end

-- States other owners' records already prove (Quests, Progress.Achievements,
-- Progress.Atlas, Extras.Mastery). Only keys the chapters list.
function GrimoireRules.derive(data: any): Entries
	local derived: Entries = {}
	local function put(key: string, catalogued: boolean)
		if known(key) and derived[key] ~= true then
			derived[key] = catalogued
		end
	end
	local quests = type(data.Quests) == "table" and data.Quests or {}
	for _, active in (quests.Active or {}) :: { any } do
		if type(active) == "table" and type(active.Id) == "string" then
			put(`Quest:{active.Id}`, false)
		end
	end
	for questId in (quests.Done or {}) :: { [any]: any } do
		if type(questId) == "string" then
			put(`Quest:{questId}`, true)
		end
	end
	local progress = type(data.Progress) == "table" and data.Progress or {}
	local earned = progress.Achievements or {}
	for _, achievement in Achievements.List do
		if earned[achievement.id] then
			put(`Feat:{achievement.id}`, true)
		elseif GrimoireRules.statValue(data, achievement.stat) >= 1 then
			put(`Feat:{achievement.id}`, false)
		end
	end
	for placeId in (progress.Atlas or {}) :: { [any]: any } do
		if type(placeId) == "string" then
			put(`Place:{placeId}`, true) -- a recorded secret is solved
		end
	end
	local mastery = type(data.Extras) == "table" and data.Extras.Mastery or {}
	for spellId, xp in (mastery or {}) :: { [any]: any } do
		if type(spellId) == "string" and type(xp) == "number" and xp > 0 then
			put(`Spell:{spellId}`, GrimoireRules.masteryRank(xp) >= Grimoire.SpellCatalogueRank)
		end
	end
	return derived
end

-- When an entry was recorded, where an owner keeps a date (FD42.44 history).
function GrimoireRules.dates(data: any): { [string]: number }
	local result: { [string]: number } = {}
	local function put(key: string, at: any)
		if known(key) and type(at) == "number" and at > 0 then
			result[key] = at
		end
	end
	local quests = type(data.Quests) == "table" and data.Quests or {}
	for questId, at in (quests.Done or {}) :: { [any]: any } do
		put(`Quest:{questId}`, at)
	end
	local progress = type(data.Progress) == "table" and data.Progress or {}
	for id, at in (progress.Achievements or {}) :: { [any]: any } do
		put(`Feat:{id}`, at)
	end
	for id, at in (progress.Atlas or {}) :: { [any]: any } do
		put(`Place:{id}`, at)
	end
	return result
end

return GrimoireRules
