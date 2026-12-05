--!strict
-- 0.48 WP07 Recovery rules (docs/audits/0.48/RECOVERY.md; Bible §21 / §22).
-- Pure, unit-tested (tests/Recovery048). The server's RecoveryService calls
-- these with owner facts; nothing here reads or writes anything else.
--
--   reasonClass(outcome, reason)  recorded run-end reason -> reason class
--   ownedUids(data)               every uid the profile owns now (read only)
--   recap(summary, owned, bound)  the saved recap of ONE settlement record
--   view(recap, ctx)              the read model the client shows
--   choices(recap, ctx)           practice / recover / change activity / leave
--   suggestion(recap)             a tip only when the recorded cause supports it
--   session(inRun, state, wanted) what leaving now means (PX05-59 / PX05-25)
--   waits(data, now, clock, extra) read-only timers (PX05-42 / PX05-43)
--   friction(kind)                technical-friction category (WP12 hook)
--   kitDue(equipped)              a starter-kit slot is empty (free recovery kit)
--
-- The recap is a projection of the authoritative settlement record
-- (RaidService summaryOf(record)): outcome, recorded reason, lost / kept
-- items, gold. It never guesses a cause, never shows a hidden stat (an
-- unidentified find keeps its teaser name) and never offers a purchase.

local Shared = script.Parent.Parent
local Activities = require(Shared.Config.Activities)
local Config = require(Shared.Config.Recovery048)
local Expedition = require(Shared.Config.Expedition)
local Identification = require(Shared.Util.Identification)
local Items = require(Shared.Config.Items)
local Maps = require(Shared.Config.Maps)
local PlayerConfig = require(Shared.Config.Player)

local RecoveryRules = {}

export type Row = { N: string, T: number, F: boolean? }
export type Recap = {
	Id: string,
	O: string, -- outcome: Extracted | Died | Returned | Arrested
	Why: string, -- reason class (Config/Recovery048.Reasons, or Defeated / Extracted / Arrested / Returned)
	Cause: string?, -- the recorded defeat cause (DeathCause text), only for Defeated
	Class: string?, -- recorded loss class (DeathCause.lossClass)
	Map: string,
	At: number,
	Start: number?,
	Gold: number,
	Role: string?,
	Lost: { Row }, -- actually lost (not owned after every settlement step)
	Back: { Row }, -- lost in the run, given back by a Restoration Sigil
	Kept: { Row }, -- brought home (extracted / returned) or kept on arrest
	More: number, -- rows beyond MaxRows (counted, not listed)
	Free: number, -- lost free-kit items (bound: they cost nothing, claim again)
	Xp: { [string]: number }?, -- DebriefService split (attached after settlement)
	Seen: boolean?,
}

export type Ctx = {
	place: string,
	pending: boolean, -- RaidService:HasPendingSettlement
	kitDue: boolean, -- a starter-kit slot is empty
	inbox: number, -- items waiting in the recovery inbox
	lossStreak: number, -- ExpeditionService:LossStreak
	gold: number?,
	stash: number?,
	level: number?,
	house: boolean?,
}

local MaxRows = Config.MaxRows

local function name(item: any): string
	return if type(item) == "table" and type(item.name) == "string" then item.name else "?"
end

-- An owned item instance's display name (an unidentified find keeps its teaser).
local function itemName(item: any): string
	if Identification.isUnidentified(item) then
		return Identification.name(item)
	end
	local template = (Items :: any)[item.id]
	return if template then template.displayName else tostring(item.id)
end

local function tier(item: any): number
	return if type(item) == "table" and type(item.tier) == "number" then item.tier else 1
end

-- Is any starter-kit slot empty (the free recovery kit would fill it)?
-- Same rule as the guide's "Recovery.StarterKit" fact (FreeClaims.StarterKit).
function RecoveryRules.kitDue(equipped: any): boolean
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

-- The reason class of a recorded run end. Extracted / Arrested are their own
-- class; a Died reason not listed in Config is a recorded defeat cause.
function RecoveryRules.reasonClass(outcome: string, reason: string?): string
	if outcome == "Extracted" or outcome == "Arrested" then
		return outcome
	end
	local listed = if type(reason) == "string" then Config.Reasons[reason] else nil
	if listed then
		return listed
	end
	return if outcome == "Died" then "Defeated" else "Returned"
end

function RecoveryRules.isTechnical(class: string): boolean
	return Config.Technical[class] == true
end

-- Every item uid the profile owns now, uid -> the item (read only).
function RecoveryRules.ownedUids(data: any): { [string]: any }
	local owned: { [string]: any } = {}
	local function add(item: any)
		if type(item) == "table" and type(item.uid) == "string" then
			owned[item.uid] = item
		end
	end
	local function addList(list: any)
		if type(list) == "table" then
			for _, item in list do
				add(item)
			end
		end
	end
	if type(data) ~= "table" then
		return owned
	end
	addList(data.Stash)
	addList(data.Packed)
	addList(type(data.Recovery) == "table" and data.Recovery.Inbox)
	addList(type(data.Run) == "table" and data.Run.Carried)
	local equipped = data.Equipped
	if type(equipped) == "table" then
		for slot, item in equipped do
			if slot == "Spells" then
				addList(item)
			else
				add(item)
			end
		end
	end
	return owned
end

local function push(list: { Row }, row: Row, state: { more: number })
	if #list < MaxRows then
		table.insert(list, row)
	else
		state.more += 1
	end
end

-- 0.48 WP07: adds items an arrest confiscated from the pouch (StorageService
-- settlement step) to a recap's lost list, once per uid. Pure.
function RecoveryRules.addConfiscated(recap: Recap, items: { any }, seen: { [string]: boolean })
	local state = { more = recap.More }
	for _, item in items do
		if type(item) == "table" and type(item.uid) == "string" and not seen[item.uid] then
			seen[item.uid] = true
			push(recap.Lost, { N = itemName(item), T = tier(item) }, state)
		end
	end
	recap.More = state.more
end

-- The recap of ONE settlement record (summary = RaidService summaryOf(record)).
-- owned = ownedUids(data) AFTER the settlement steps that give items back
-- (Restoration Sigils); bound = uids of the lost items that were bound free
-- kit (InventoryService:OnRunItemsLost), when known.
function RecoveryRules.recap(summary: any, owned: { [string]: any }, bound: { [string]: boolean }?): Recap
	local outcome = tostring(summary.outcome)
	local class = RecoveryRules.reasonClass(outcome, summary.reason)
	local state = { more = 0 }
	local lost: { Row } = {}
	local back: { Row } = {}
	local kept: { Row } = {}
	local free = 0
	local items = if type(summary.items) == "table" then summary.items else {}
	if outcome == "Died" or outcome == "Arrested" then
		for _, item in items do
			local uid = if type(item) == "table" then item.uid else nil
			if type(uid) == "string" and owned[uid] ~= nil then
				push(back, { N = name(item), T = tier(item) }, state)
			else
				local isFree = type(uid) == "string" and bound ~= nil and bound[uid] == true
				if isFree then
					free += 1
				end
				push(lost, { N = name(item), T = tier(item), F = if isFree then true else nil }, state)
			end
		end
		if outcome == "Arrested" then
			-- kept on arrest: what was brought in and is still owned (to the stash / equipped)
			for _, uid in (if type(summary.brought) == "table" then summary.brought else {}) :: { any } do
				local item = owned[uid]
				if item then
					push(kept, { N = itemName(item), T = tier(item) }, state)
				end
			end
		end
	else
		for _, item in items do
			push(kept, { N = name(item), T = tier(item) }, state)
		end
	end
	return {
		Id = tostring(summary.runId),
		O = outcome,
		Why = class,
		-- only a recorded defeat cause; never a guess, never for technical ends
		Cause = if class == "Defeated" and type(summary.reason) == "string" then summary.reason else nil,
		Class = if outcome == "Died" and type(summary.lossClass) == "string" then summary.lossClass else nil,
		Map = tostring(summary.mapId),
		At = if type(summary.settledAt) == "number" then summary.settledAt else 0,
		Start = if type(summary.startedAt) == "number" then summary.startedAt else nil,
		Gold = if type(summary.gold) == "number" then summary.gold else 0,
		Role = if summary.role == "Police" then "Police" else nil,
		Lost = lost,
		Back = back,
		Kept = kept,
		More = state.more,
		Free = free,
	}
end

-- PX05-05: a short tip only when the recorded loss class supports it.
function RecoveryRules.suggestion(recap: Recap): string?
	if recap.Why ~= "Defeated" then
		return nil
	end
	if recap.Class == "Fall" then
		return "Recovery.Tip.Fall"
	elseif recap.Class == "Hostile" then
		return "Recovery.Tip.Hostile"
	elseif recap.Class == "Self" then
		return "Recovery.Tip.Self"
	end
	return nil
end

local function isLoss(recap: Recap): boolean
	return recap.O == "Died" or recap.O == "Arrested"
end

export type Choice = { id: string, key: string, note: string?, enabled: boolean }

-- PX05-09 / PX05-20: options only. None is pre-selected or automatic, there is
-- no "go again" button and never a store, offer or purchase (PX05-10).
function RecoveryRules.choices(recap: Recap, ctx: Ctx): { Choice }
	local hub = ctx.place == "Tavern" or ctx.place == "Neighborhood"
	local out: { Choice } = {}
	for _, id in Config.Choices do
		if id == "Recover" then
			if ctx.kitDue then
				table.insert(
					out,
					{
						id = id,
						key = "Recovery.Choice.Kit",
						note = if ctx.place == "Tavern"
							then "Recovery.Choice.KitNote"
							else "Recovery.Choice.KitInTavern",
						enabled = ctx.place == "Tavern",
					} :: Choice
				)
			elseif ctx.inbox > 0 then
				table.insert(out, { id = id, key = "Recovery.Choice.Inbox", note = nil, enabled = hub } :: Choice)
			end
		elseif id == "Practice" then
			if isLoss(recap) then
				table.insert(
					out,
					{
						id = id,
						key = "Recovery.Choice.Practice",
						note = "Recovery.Choice.PracticeNote",
						enabled = ctx.place == "Tavern",
					} :: Choice
				)
			end
		elseif id == "ChangeActivity" then
			table.insert(
				out,
				{
					id = id,
					key = "Recovery.Choice.Other",
					note = "Recovery.Choice.OtherNote",
					enabled = true,
				} :: Choice
			)
		elseif id == "Leave" then
			table.insert(
				out,
				{
					id = id,
					key = "Recovery.Choice.Leave",
					note = if ctx.pending then "Recovery.Choice.LeavePending" else "Recovery.Choice.LeaveNote",
					enabled = true,
				} :: Choice
			)
		end
	end
	return out
end

export type View = {
	id: string,
	outcome: string,
	why: string,
	technical: boolean,
	cause: string?,
	map: string,
	at: number,
	duration: number?,
	state: "Settled" | "Pending",
	gold: number,
	goldKind: string?, -- Banked | Lost | Confiscated
	lost: { Row },
	back: { Row },
	kept: { Row },
	more: number,
	free: number,
	police: boolean,
	xp: { [string]: number }?,
	retained: { gold: number?, stash: number?, level: number?, house: boolean? }?,
	choices: { Choice },
	suggestion: string?,
	repeated: boolean,
}

-- The client's read model. Rewards the settlement steps still owe (XP,
-- quests, Grimoire) are not confirmed while the record is pending (PX05-54).
function RecoveryRules.view(recap: Recap, ctx: Ctx): View
	local goldKind = if recap.Gold <= 0
		then nil
		elseif recap.O == "Died" then "Lost"
		elseif recap.O == "Arrested" then "Confiscated"
		else "Banked"
	return {
		id = recap.Id,
		outcome = recap.O,
		why = recap.Why,
		technical = RecoveryRules.isTechnical(recap.Why),
		cause = recap.Cause,
		map = if Maps.ById[recap.Map] then Maps.ById[recap.Map].displayName else recap.Map,
		at = recap.At,
		duration = if recap.Start and recap.At > 0 then math.max(0, recap.At - recap.Start) else nil,
		state = if ctx.pending then "Pending" else "Settled",
		gold = recap.Gold,
		goldKind = goldKind,
		lost = recap.Lost,
		back = recap.Back,
		kept = recap.Kept,
		more = recap.More,
		free = recap.Free,
		police = recap.Role == "Police",
		xp = if ctx.pending then nil else recap.Xp,
		retained = if isLoss(recap)
			then { gold = ctx.gold, stash = ctx.stash, level = ctx.level, house = ctx.house }
			else nil,
		choices = RecoveryRules.choices(recap, ctx),
		suggestion = RecoveryRules.suggestion(recap),
		repeated = isLoss(recap) and ctx.lossStreak >= Activities.LossStreakRecovery,
	}
end

-- PX05-59 / PX05-25: what leaving the game now means, and how Red resolves.
export type Session = { key: string, resolve: string?, wanted: number? }
function RecoveryRules.session(inRun: boolean, runState: string?, wanted: number?): Session?
	if not inRun then
		return nil
	elseif runState == "Police" then
		return { key = "Recovery.Session.Police" }
	elseif runState == "Red" then
		return {
			key = "Recovery.Session.Red",
			resolve = "Recovery.Session.RedResolve",
			wanted = if type(wanted) == "number" and wanted > 0 then wanted else nil,
		}
	end
	return { key = "Recovery.Session.Ghost" }
end

export type Wait = { id: string, key: string, left: number, args: { [string]: any } }

-- PX05-42 / PX05-43: the player's own timers, read only (no action from
-- here: collecting still happens at the facility). os clock for the reentry
-- cooldown (A14), the server Clock for claims, jobs and research.
function RecoveryRules.waits(data: any, osNow: number, clockNow: number, extra: { [string]: any }?): { Wait }
	local out: { Wait } = {}
	if type(data) ~= "table" then
		return out
	end
	local record = data.Expedition
	if type(record) == "table" and type(record.LastSettledAt) == "number" and record.LastSettledAt > 0 then
		local left = record.LastSettledAt + Expedition.ReentryCooldownSeconds - osNow
		local map = Maps.ById[record.LastMapId]
		if left > 0 and map then
			table.insert(
				out,
				{ id = "Reentry", key = "Recovery.Wait.Reentry", left = left, args = { map = map.displayName } }
			)
		end
	end
	local times = if type(data.ClaimTimes) == "table" then data.ClaimTimes else {}
	for _, claimId in PlayerConfig.ClaimOrder do
		local claim = PlayerConfig.FreeClaims[claimId]
		local last = times[claimId]
		if claim and claim.cooldown > 0 and type(last) == "number" then
			local left = last + claim.cooldown - clockNow
			if left > 0 then
				table.insert(out, {
					id = `Claim.{claimId}`,
					key = "Recovery.Wait.Claim",
					left = left,
					args = { name = claim.displayName },
				})
			end
		end
	end
	local crafting = data.Crafting
	if type(crafting) == "table" and type(crafting.Jobs) == "table" then
		local facilities = {}
		for facility in crafting.Jobs :: { [string]: any } do
			table.insert(facilities, facility)
		end
		table.sort(facilities)
		for _, facility in facilities do
			local job = crafting.Jobs[facility]
			if type(job) == "table" and type(job.EndsAt) == "number" then
				table.insert(out, {
					id = `Craft.{facility}`,
					key = "Recovery.Wait.Craft",
					left = math.max(0, job.EndsAt - clockNow),
					args = { facility = facility },
				})
			end
		end
	end
	local research = data.Research
	if type(research) == "table" and type(research.Active) == "table" and type(research.Active.EndsAt) == "number" then
		table.insert(out, {
			id = "Research",
			key = "Recovery.Wait.Research",
			left = math.max(0, research.Active.EndsAt - clockNow),
			args = {},
		})
	end
	local study = extra and extra.study
	if type(study) == "table" and type(study.remaining) == "number" then
		table.insert(out, {
			id = "Study",
			key = "Recovery.Wait.Study",
			left = math.max(0, study.remaining),
			args = { name = tostring(study.name or "") },
		})
	end
	local garden = extra and extra.garden
	if type(garden) == "table" and type(garden.planted) == "number" and garden.planted > 0 then
		table.insert(out, {
			id = "Garden",
			key = "Recovery.Wait.Garden",
			left = math.max(0, tonumber(garden.soonest) or 0),
			args = { ready = tonumber(garden.ready) or 0, planted = garden.planted },
		})
	end
	return out
end

-- PX05-60: technical friction vs gameplay / rule / experience (WP12 hook).
function RecoveryRules.friction(kind: string): string
	return Config.Friction[kind] or "Experience"
end

-- PX05-56: the next legitimate action for an existing refusal key (or nil).
function RecoveryRules.nextAction(key: string): string?
	return Config.NextAction[key]
end

return table.freeze(RecoveryRules)
