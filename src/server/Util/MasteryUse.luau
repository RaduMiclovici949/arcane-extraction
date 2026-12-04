--!strict
-- 0.47 G02 meaningful use (pure, unit-tested in Mastery047G). A spell use earns
-- mastery only when its accepted cast hits, heals, shields or controls a valid
-- target (Spells/Context and the handlers report those facts), never into empty
-- air. One accepted cast is credited at most once, and only while its effects
-- can still land (MasteryRules.UseWindowSeconds). Self / movement spells with
-- no target of their own count only under a real threat (the caster took damage
-- from someone else, or hit a valid target, in the last ThreatSeconds).
-- Owner of the in-memory ledger: SpellService (nothing here is saved).

local MasteryRules = require(game:GetService("ReplicatedStorage").Shared.Util.MasteryRules)

export type Open = { at: number, credited: boolean }
export type Ledger = {
	open: { [any]: { [string]: Open } },
	threat: { [any]: number },
}

local MasteryUse = {}

function MasteryUse.new(): Ledger
	return { open = {}, threat = {} }
end

-- An accepted cast of `spellId` starts (before its handler runs: instant
-- effects land inside it).
function MasteryUse.open(ledger: Ledger, who: any, spellId: string, now: number)
	local byPlayer = ledger.open[who] or {}
	ledger.open[who] = byPlayer
	byPlayer[spellId] = { at = now, credited = false }
end

-- The handler refused: nothing was cast, nothing can be credited.
function MasteryUse.cancel(ledger: Ledger, who: any, spellId: string)
	local byPlayer = ledger.open[who]
	if byPlayer then
		byPlayer[spellId] = nil
	end
end

-- A valid effect of `spellId` landed. True the first time for the current
-- cast (inside the window); false for repeats, stale or unknown casts.
function MasteryUse.credit(ledger: Ledger, who: any, spellId: string, now: number): boolean
	local entry = ledger.open[who] and ledger.open[who][spellId]
	if not entry or entry.credited or now - entry.at > MasteryRules.UseWindowSeconds then
		return false
	end
	entry.credited = true
	return true
end

function MasteryUse.markThreat(ledger: Ledger, who: any, now: number)
	ledger.threat[who] = now
end

function MasteryUse.underThreat(ledger: Ledger, who: any, now: number): boolean
	local at = ledger.threat[who]
	return at ~= nil and now - at <= MasteryRules.ThreatSeconds
end

function MasteryUse.forget(ledger: Ledger, who: any)
	ledger.open[who] = nil
	ledger.threat[who] = nil
end

-- Which spells report their own valid targets ("effect") and which have none
-- of their own and count only under a real threat ("threat").
-- FA-0.47-13 (OB-G-15): single-use spells report themselves: a Phoenix rebirth
-- that saved you from a hostile lethal hit, a Recall started under threat and
-- completed (Spells/SingleUse); starting a Recall alone is not a use.
local THREAT_TELEPORT = { Blink = true, PhaseDoor = true, Rewind = true }
local THREAT_SUMMON = { Decoy = true, Owl = true }
function MasteryUse.useClass(spell: any): "effect" | "threat"
	local kind = spell.kind
	if kind == "Teleport" then
		return if THREAT_TELEPORT[spell.mode or ""] then "threat" else "effect"
	elseif kind == "Dash" then
		return if spell.damage or spell.statuses or spell.wake then "effect" else "threat"
	elseif kind == "Summon" then
		return if THREAT_SUMMON[spell.mode or ""] then "threat" else "effect"
	elseif kind == "Utility" then
		return if spell.mode == "Decoy" then "threat" else "effect"
	elseif kind == "SingleUse" then
		return "effect"
	elseif kind == "Wall" then
		-- a blocking wall has no target of its own; a burning one hits
		return if spell.touchDps then "effect" else "threat"
	elseif kind == "Zone" then
		local acts = spell.damage or spell.statuses or spell.heal or spell.pull or spell.interrupt or spell.castPenalty
		return if acts then "effect" else "threat"
	elseif kind == "Self" then
		if spell.heal or spell.cleanse or spell.retaliate or spell.restoreAfterHit then
			return "effect"
		end
		for _, status in spell.statuses or {} do
			if status.id == "Regen" then
				return "effect"
			end
		end
		return "threat"
	end
	return "effect"
end

-- Trial progress for one run: true when `spellId` reaches `need` counted uses.
function MasteryUse.trialStep(progress: { [string]: number }, spellId: string, need: number): boolean
	local count = (progress[spellId] or 0) + 1
	progress[spellId] = count
	return count >= need
end

return MasteryUse
