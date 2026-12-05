--!strict
-- 0.48 WP10 social rules (Social048; docs/audits/0.48/SOCIAL.md). Pure and
-- unit-tested (tests/Social048). Every input is a server fact handed in by an
-- owner; nothing here grants, saves or decides admission:
--   inviteCheck / inviteRecord   PX07-35 reject / suppress / rate-limit asks
--   readiness / sharedMaps       PX07-04 / PX07-03 squad readiness (the
--                                admission verdict is Util/Admission's, as is)
--   matchStatus / alternatives   PX07-28 / PX07-27 / PX07-18 honest status
--   creditLines                  PX07-05 / PX07-09 personal credit rules
--   assist / supportLines        PX07-08 / PX07-23 recognition from real facts
--   celebrate                    PX03-092 / PX07-19 shared victory, rate-limited
--   regroup                      PX07-10 last-run squad mates here to re-invite
--   mentoring                    PX07-29 recognition only, never a currency
--   stories                      PX03-100 verified accomplishments journal
--   playAllowed                  PX03-093 harmless magic play, safe spaces only
--   reactRecipients / fixtureRoles  PX03-091 / PX07-17 no-voice reactions and roles

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Social048)
local Achievements = require(Shared.Config.Achievements)
local Secrets = require(Shared.Config.Secrets)
local Quests = require(Shared.Config.Quests)
local Fixtures = require(Shared.Config.Fixtures)

local SocialRules = {}

---------------------------------------------------------------------------
-- Invitation controls (PX07-35)
---------------------------------------------------------------------------

export type InviteLimits = {
	WindowSeconds: number,
	PerPair: number,
	PerTarget: number,
	DeclineWeight: number,
	SuppressSeconds: number,
}
type Window = { count: number, since: number, suppressedUntil: number? }
export type InviteState = { pairs: { [string]: Window }, targets: { [number]: Window } }

function SocialRules.newInviteState(): InviteState
	return { pairs = {}, targets = {} }
end

local function pairKey(actorId: number, targetId: number, kind: string): string
	return `{actorId}:{targetId}:{kind}`
end

local function window(entry: Window?, now: number, seconds: number): Window
	if not entry or now - entry.since >= seconds then
		return { count = 0, since = now, suppressedUntil = entry and entry.suppressedUntil }
	end
	return entry
end

-- May `actorId` ask `targetId` (kind = Squad / Duel / Trade) now?
-- Returns (true, nil) or (false, "Suppressed" | "Busy").
function SocialRules.inviteCheck(
	state: InviteState,
	actorId: number,
	targetId: number,
	kind: string,
	now: number,
	limits: InviteLimits
): (boolean, string?)
	local entry = state.pairs[pairKey(actorId, targetId, kind)]
	if entry and entry.suppressedUntil and now < entry.suppressedUntil then
		return false, "Suppressed"
	end
	local target = state.targets[targetId]
	if target and now - target.since < limits.WindowSeconds and target.count >= limits.PerTarget then
		return false, "Busy"
	end
	return true, nil
end

-- Records an ask (weight 1) or a decline (limits.DeclineWeight) from the pair.
function SocialRules.inviteRecord(
	state: InviteState,
	actorId: number,
	targetId: number,
	kind: string,
	now: number,
	limits: InviteLimits,
	declined: boolean?
)
	local key = pairKey(actorId, targetId, kind)
	local entry = window(state.pairs[key], now, limits.WindowSeconds)
	entry.count += if declined then limits.DeclineWeight else 1
	if entry.count >= limits.PerPair then
		entry.suppressedUntil = now + limits.SuppressSeconds
		entry.count = 0
		entry.since = now
	end
	state.pairs[key] = entry
	if not declined then
		local target = window(state.targets[targetId], now, limits.WindowSeconds)
		target.count += 1
		state.targets[targetId] = target
	end
end

-- A player who leaves takes their counters with them.
function SocialRules.inviteForget(state: InviteState, userId: number)
	local prefix = `{userId}:`
	for key in state.pairs do
		if string.sub(key, 1, #prefix) == prefix or string.find(key, `:{userId}:`, 1, true) then
			state.pairs[key] = nil
		end
	end
	state.targets[userId] = nil
end

---------------------------------------------------------------------------
-- Squad readiness (PX07-04 / PX07-03 / PX07-02)
---------------------------------------------------------------------------

export type Member = {
	userId: number,
	name: string,
	level: number,
	leader: boolean,
	verdictText: string?, -- Util/Admission.verdict text (owner's own words), nil = admitted
	verdictKind: string?,
	highestTier: number, -- highest equipped item tier (0 = nothing equipped)
	kitDue: boolean, -- nothing equipped and the free starter kit is claimable
	packed: number, -- items packed for the run
	beginner: boolean, -- Admission.isBeginner(Expedition.Completed)
	ready: boolean, -- the member's own "Ready" cue this session
}
export type Line = { key: string, args: { [string]: any }?, tone: "Good" | "Warn" | "Info" }
export type MemberRow = { userId: number, name: string, admitted: boolean, ready: boolean, lines: { Line } }
export type Readiness = {
	mapId: string,
	rows: { MemberRow },
	admitted: number,
	ready: number,
	total: number,
	mentoring: boolean,
	summary: Line,
}

function SocialRules.mentoring(members: { Member }, gap: number): boolean
	for _, newcomer in members do
		if newcomer.beginner then
			for _, other in members do
				if other ~= newcomer and other.level >= newcomer.level + gap then
					return true
				end
			end
		end
	end
	return false
end

function SocialRules.readiness(mapId: string, members: { Member }, gap: number): Readiness
	local rows: { MemberRow } = {}
	local admitted, ready = 0, 0
	for _, member in members do
		local lines: { Line } = {}
		local ok = member.verdictText == nil
		if ok then
			admitted += 1
			table.insert(lines, { key = "Social.Ready.Admitted", tone = "Good" })
		else
			-- the owner's own refusal text, never re-worded (PX07-02: no bypass)
			table.insert(lines, { key = "Social.Ready.Blocked", args = { text = member.verdictText }, tone = "Warn" })
		end
		if member.kitDue then
			table.insert(lines, { key = "Social.Ready.KitDue", tone = "Warn" })
		elseif member.highestTier > 0 then
			table.insert(lines, { key = "Social.Ready.Gear", args = { tier = member.highestTier }, tone = "Info" })
		end
		table.insert(lines, {
			key = if member.packed > 0 then "Social.Ready.Packed" else "Social.Ready.NothingPacked",
			args = { count = member.packed },
			tone = "Info",
		})
		if member.ready then
			ready += 1
		end
		table.insert(
			rows,
			{ userId = member.userId, name = member.name, admitted = ok, ready = member.ready, lines = lines }
		)
	end
	local total = #members
	local summary: Line
	if admitted < total then
		summary = { key = "Social.Ready.SummaryBlocked", args = { count = total - admitted }, tone = "Warn" }
	elseif ready < total then
		summary = { key = "Social.Ready.SummaryWaiting", args = { ready = ready, total = total }, tone = "Info" }
	else
		summary = { key = "Social.Ready.SummaryAll", tone = "Good" }
	end
	return {
		mapId = mapId,
		rows = rows,
		admitted = admitted,
		ready = ready,
		total = total,
		mentoring = total > 1 and SocialRules.mentoring(members, gap),
		summary = summary,
	}
end

-- Maps every member is admitted to (verdicts[i][mapId] = nil means admitted).
function SocialRules.sharedMaps(mapIds: { string }, verdicts: { { [string]: string } }): { string }
	local out: { string } = {}
	for _, mapId in mapIds do
		local all = true
		for _, byMap in verdicts do
			if byMap[mapId] ~= nil then
				all = false
				break
			end
		end
		if all then
			table.insert(out, mapId)
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Matchmaking transparency and low-population alternatives (PX07-27/28, PX07-18)
---------------------------------------------------------------------------

export type MatchInput = {
	squadSize: number,
	maxSize: number,
	leader: boolean,
	autoFillLive: boolean, -- the AutoFill flag
	autoFillOn: boolean, -- this player is in the fill pool
	poolSize: number, -- players waiting in this server's pool
	playersHere: number,
}

function SocialRules.matchStatus(input: MatchInput): { Line }
	local lines: { Line } = {}
	if input.squadSize <= 1 then
		table.insert(lines, { key = "Social.Match.Solo", tone = "Info" })
	else
		table.insert(lines, {
			key = if input.leader then "Social.Match.Leader" else "Social.Match.Member",
			args = { size = input.squadSize, max = input.maxSize },
			tone = "Info",
		})
	end
	if input.autoFillLive then
		if input.autoFillOn then
			table.insert(lines, { key = "Social.Match.FillWaiting", args = { count = input.poolSize }, tone = "Info" })
		else
			table.insert(lines, { key = "Social.Match.FillAvailable", tone = "Info" })
		end
	else
		table.insert(lines, { key = "Social.Match.FillOff", tone = "Info" })
	end
	table.insert(lines, { key = "Social.Match.ThisServer", args = { count = input.playersHere }, tone = "Info" })
	return lines
end

-- PX07-27 / PX07-18: existing solo activities, shown when the server is quiet
-- or the player has no squad. Keys only; each names a real station / window.
function SocialRules.alternatives(place: string, playersHere: number, squadSize: number): { string }
	if playersHere > 2 and squadSize > 1 then
		return {}
	end
	if place == "Neighborhood" then
		return { "Social.Alt.Home", "Social.Alt.Exhibitions", "Social.Alt.Practice", "Social.Alt.Solo" }
	end
	return { "Social.Alt.Solo", "Social.Alt.Quests", "Social.Alt.Training", "Social.Alt.Guide" }
end

-- PX07-05 / PX07-09: what is personal and what is shared (current rules).
function SocialRules.creditLines(coopRange: number): { Line }
	return {
		{ key = "Social.Credit.OwnGear", tone = "Info" },
		{ key = "Social.Credit.OwnLoot", tone = "Info" },
		{ key = "Social.Credit.OwnExtract", tone = "Info" },
		{ key = "Social.Credit.Quests", args = { range = coopRange }, tone = "Info" },
		{ key = "Social.Credit.Events", tone = "Info" },
	}
end

---------------------------------------------------------------------------
-- Assistance and support recognition (PX07-08 / PX07-23)
---------------------------------------------------------------------------

export type AssistLimits = { HealMin: number, PairCooldown: number }
export type AssistLedger = { [string]: { heal: number, last: number? } }
export type Support = { Heal: number, Revive: number, Shield: number }

-- A real fact happened (an effective heal, a completed revive, a shield that
-- absorbed real hostile damage). True = recognise it now. Self-help never counts.
function SocialRules.assist(
	ledger: AssistLedger,
	helperId: number,
	allyId: number,
	kind: string,
	amount: number,
	now: number,
	limits: AssistLimits
): boolean
	if helperId == allyId or amount ~= amount or amount <= 0 then
		return false
	end
	if kind ~= "Heal" and kind ~= "Revive" and kind ~= "Shield" then
		return false
	end
	local key = `{helperId}:{allyId}`
	local entry = ledger[key] or { heal = 0, last = nil }
	ledger[key] = entry
	if kind == "Heal" then
		entry.heal += amount
		if entry.heal < limits.HealMin then
			return false
		end
	end
	if kind ~= "Revive" and entry.last and now - entry.last < limits.PairCooldown then
		return false
	end
	entry.last = now
	entry.heal = 0
	return true
end

function SocialRules.newSupport(): Support
	return { Heal = 0, Revive = 0, Shield = 0 }
end

function SocialRules.addSupport(support: Support, kind: string, amount: number)
	if kind == "Heal" then
		support.Heal += math.floor(amount + 0.5)
	elseif kind == "Revive" then
		support.Revive += 1
	elseif kind == "Shield" then
		support.Shield += 1
	end
end

-- The end-of-run support line, or nil when there was no support.
function SocialRules.supportLine(support: Support): Line?
	if support.Heal <= 0 and support.Revive <= 0 and support.Shield <= 0 then
		return nil
	end
	return {
		key = "Social.Support.Summary",
		args = { heal = support.Heal, revive = support.Revive, shield = support.Shield },
		tone = "Good",
	}
end

---------------------------------------------------------------------------
-- Celebration, regrouping, reactions (PX03-091 / 092, PX07-10 / 17 / 19)
---------------------------------------------------------------------------

-- Who celebrates a shared victory: at least two participants, each at most
-- once per cooldown. Updates `last`.
function SocialRules.celebrate(
	last: { [number]: number },
	userIds: { number },
	now: number,
	cooldown: number
): { number }
	if #userIds < 2 then
		return {}
	end
	local out: { number } = {}
	for _, id in userIds do
		local at = last[id]
		if not at or now - at >= cooldown then
			last[id] = now
			table.insert(out, id)
		end
	end
	return out
end

export type RecentEntry = { Name: string?, At: number?, How: string? }
export type RegroupRow = { userId: number, name: string }

-- Last-run squad mates (Social.Recent, How = "Squad") seen within `seconds`,
-- here in this server and not already in the player's squad; newest first.
function SocialRules.regroup(
	recent: { [string]: RecentEntry },
	now: number,
	seconds: number,
	here: (number) -> boolean,
	inSquad: (number) -> boolean
): { RegroupRow }
	local rows: { { userId: number, name: string, at: number } } = {}
	for key, entry in recent do
		local id = tonumber(key)
		local at = type(entry) == "table" and entry.At or nil
		if
			id
			and type(at) == "number"
			and entry.How == "Squad"
			and now - at <= seconds
			and here(id)
			and not inSquad(id)
		then
			table.insert(rows, { userId = id, name = tostring(entry.Name or id), at = at })
		end
	end
	table.sort(rows, function(a, b)
		if a.at ~= b.at then
			return a.at > b.at
		end
		return a.userId < b.userId
	end)
	local out: { RegroupRow } = {}
	for _, row in rows do
		table.insert(out, { userId = row.userId, name = row.name })
	end
	return out
end

-- Squad mates close enough to see a reaction (discovery, fixture use).
function SocialRules.reactRecipients(mates: { { userId: number, distance: number? } }, range: number): { number }
	local out: { number } = {}
	for _, mate in mates do
		if mate.distance and mate.distance <= range then
			table.insert(out, mate.userId)
		end
	end
	return out
end

-- PX07-17: who can work this fixture with their equipped spells (role cue).
function SocialRules.fixtureRoles(kind: string, loadouts: { [number]: { string } }): { number }
	local def = Fixtures.Kinds[kind]
	local out: { number } = {}
	if not def then
		return out
	end
	for userId, spells in loadouts do
		if table.find(spells, def.spell) then
			table.insert(out, userId)
		end
	end
	table.sort(out)
	return out
end

---------------------------------------------------------------------------
-- Harmless magic play (PX03-093 / PX03-094)
---------------------------------------------------------------------------

-- `targetAllowed` = the target's Emotes privacy and blocks (SocialService:Allows).
function SocialRules.playAllowed(
	playId: string,
	place: string,
	inRun: boolean,
	hasTarget: boolean,
	targetAllowed: boolean,
	distance: number?
): (boolean, string?)
	local play = Config.PlayById[playId]
	if not play then
		return false, "Unknown"
	end
	if not Config.PlaySpaces[place] or inRun then
		return false, "Space"
	end
	if play.targeted then
		if not hasTarget then
			return false, "NoTarget"
		end
		if not targetAllowed then
			return false, "Privacy"
		end
		if not distance or distance > Config.PlayRange then
			return false, "Range"
		end
	elseif hasTarget then
		return false, "Unknown"
	end
	return true, nil
end

---------------------------------------------------------------------------
-- Player stories (PX03-100): verified facts from the owners' saves only
---------------------------------------------------------------------------

export type Story = { at: number, key: string, args: { [string]: any } }

-- Achievements earned, Atlas discoveries and finished quests, each with its
-- saved time (AchievementService / QuestService records), newest first. An
-- id the configs don't know is skipped, never guessed.
function SocialRules.stories(data: any, limit: number): { Story }
	local out: { Story } = {}
	local progress = type(data) == "table" and data.Progress or nil
	if type(progress) == "table" then
		for id, at in (if type(progress.Achievements) == "table" then progress.Achievements else {}) :: any do
			local def = Achievements.ById[id]
			if def and type(at) == "number" then
				table.insert(out, { at = at, key = "Social.Story.Achievement", args = { name = def.displayName } })
			end
		end
		for id, at in (if type(progress.Atlas) == "table" then progress.Atlas else {}) :: any do
			local def = Secrets.ById[id]
			if def and type(at) == "number" then
				table.insert(out, { at = at, key = "Social.Story.Discovery", args = { name = def.displayName } })
			end
		end
	end
	local quests = type(data) == "table" and data.Quests or nil
	if type(quests) == "table" and type(quests.Done) == "table" then
		for id, at in quests.Done do
			local def = Quests.ById[id]
			if def and type(at) == "number" then
				table.insert(out, { at = at, key = "Social.Story.Quest", args = { name = def.displayName } })
			end
		end
	end
	table.sort(out, function(a, b)
		if a.at ~= b.at then
			return a.at > b.at
		end
		return a.args.name < b.args.name
	end)
	while #out > limit do
		table.remove(out)
	end
	return out
end

-- Lifetime totals (RaidService stats) shown above the journal.
function SocialRules.storyTotals(data: any): { Line }
	local stats = type(data) == "table" and type(data.Stats) == "table" and data.Stats or {}
	local function count(name: string): number
		local value = stats[name]
		return if type(value) == "number" then value else 0
	end
	return {
		{ key = "Social.Story.Extractions", args = { count = count("Extractions") }, tone = "Info" },
		{ key = "Social.Story.Bosses", args = { count = count("Bosses") }, tone = "Info" },
	}
end

return SocialRules
