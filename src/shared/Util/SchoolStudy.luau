--!strict
-- Pure rules for the School Starter choice and public school study
-- (Config/SchoolStudy). Server services decide; clients only display the
-- entries the server sends. No instances, no saves touched here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.SchoolStudy)
local Spells = require(Shared.Config.Spells)
local Research = require(Shared.Config.Research)

local SchoolStudy = {}

-- What the rules need to know about a wizard (built by the server).
export type View = {
	learned: { [string]: boolean }, -- every spell the wizard knows
	level: number,
	proven: number, -- highest region tier extracted from (0 = none)
	active: { id: string, endsAt: number }?, -- the study in progress
	now: number,
}

export type Quote = {
	spellId: string,
	name: string,
	school: string,
	tier: number,
	gold: number,
	seconds: number,
	valuables: { { templateId: string, count: number } },
}

-- nil = can study now; otherwise a reason key (Config/Strings SchoolStudy.Why<reason>)
export type Reason = "Unknown" | "Learned" | "HomeOnly" | "Busy" | "School" | "Level" | "Proof"

export type Entry = Quote & { reason: Reason?, level: number, proof: number }

local SCHOOL_ORDER: { [string]: number } = {}
local SCHOOL_BY_ID: { [string]: Config.School } = {}
for index, school in Config.Schools do
	SCHOOL_ORDER[school.id] = index
	SCHOOL_BY_ID[school.id] = school
end

function SchoolStudy.school(id: string): Config.School?
	return SCHOOL_BY_ID[id]
end

-- Kit template swaps for a chosen school ("" or nil = no choice = none).
-- Fireball -> the school's starter; Frost swaps the two legacy starters.
function SchoolStudy.kitSwap(starterSchool: string?): { [string]: string }
	local school = if starterSchool then SCHOOL_BY_ID[starterSchool] else nil
	if not school or school.starter == Config.LegacyKitSpell then
		return {}
	end
	local swap = { [`Spell_{Config.LegacyKitSpell}`] = `Spell_{school.starter}` }
	if school.starter == Config.LegacyClaimSpell then
		swap[`Spell_{Config.LegacyClaimSpell}`] = `Spell_{Config.LegacyKitSpell}`
	end
	return swap
end

-- Lesson level and extraction proof needed for a spell tier.
function SchoolStudy.lessonLevel(tier: number): number
	return Config.LessonLevel[tier] or math.huge
end

function SchoolStudy.proofTier(tier: number): number
	return if tier >= Config.ProofFromTier then tier else 0
end

-- The public price of studying a Research spell (nil for anything else).
function SchoolStudy.quote(spellId: string): Quote?
	local spell = (Spells :: any)[spellId]
	local recipe = Research.ById[spellId]
	if not spell or spell.source ~= "Research" or not recipe or not SCHOOL_BY_ID[spell.element] then
		return nil
	end
	return {
		spellId = spellId,
		name = spell.displayName,
		school = spell.element,
		tier = spell.tier,
		gold = math.floor(recipe.gold * Config.GoldFactor + 0.5),
		seconds = math.floor(recipe.seconds * Config.TimeFactor + 0.5),
		valuables = recipe.valuables,
	}
end

local function knowsSchool(view: View, school: string): boolean
	for spellId in view.learned do
		local spell = (Spells :: any)[spellId]
		if spell and spell.element == school and spell.source ~= "Issued" then
			return true
		end
	end
	return false
end

-- Why `spellId` can't be studied now (nil = it can).
function SchoolStudy.check(view: View, spellId: string): Reason?
	local quote = SchoolStudy.quote(spellId)
	if not quote then
		return "Unknown"
	end
	if view.learned[spellId] then
		return "Learned"
	end
	-- FA-0.47-10: tier 3-4 is home-Library research, never public study
	if quote.tier > Config.PublicMaxTier then
		return "HomeOnly"
	end
	if view.active then
		return "Busy"
	end
	if not knowsSchool(view, quote.school) then
		return "School"
	end
	if view.level < SchoolStudy.lessonLevel(quote.tier) then
		return "Level"
	end
	if view.proven < SchoolStudy.proofTier(quote.tier) then
		return "Proof"
	end
	return nil
end

-- Every studiable spell with its status, by school order, tier, then name.
function SchoolStudy.catalogue(view: View): { Entry }
	local out: { Entry } = {}
	for spellId in Spells :: any do
		local quote = SchoolStudy.quote(spellId)
		if quote then
			local entry = table.clone(quote) :: any
			entry.reason = SchoolStudy.check(view, spellId)
			entry.level = SchoolStudy.lessonLevel(quote.tier)
			entry.proof = SchoolStudy.proofTier(quote.tier)
			table.insert(out, entry :: Entry)
		end
	end
	table.sort(out, function(a, b)
		if a.school ~= b.school then
			return SCHOOL_ORDER[a.school] < SCHOOL_ORDER[b.school]
		end
		if a.tier ~= b.tier then
			return a.tier < b.tier
		end
		return a.name < b.name
	end)
	return out
end

-- Seconds left on the active study (0 = ready to collect; nil = none).
function SchoolStudy.remaining(view: View): number?
	if not view.active then
		return nil
	end
	return math.max(0, view.active.endsAt - view.now)
end

return SchoolStudy
