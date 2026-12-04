--!strict
-- 0.47 E closure (FA-0.47-06): pure rules of the boss piece traits
-- (Config/BossGear047). BossGearService feeds them the facts of a cast, a
-- direct hit, a hit taken, a plate break, a kill or a lethal hit and runs
-- the returned actions through the owners (CombatService, StatusService,
-- PlayerStateService, SpellService). Everything here is deterministic given
-- `now`, so every trait is unit-tested without the engine.
--
--   traitOf(item)        the boss trait of an equipped piece (the template's
--                        fixed primary, or its Witnessed variant when the
--                        instance was attuned); nil for any other item
--   score(item)          gear score on top of the tier (Util/GearScore)
--   onCast               cast-driven gauges (pressure, citation, tone)
--   outgoing             before a direct hit lands: +damage fraction (capped)
--                        and the riders that hit carries
--   afterHit             after it landed: the actions it triggers
--   onKill / incoming / onPlateBroken / lethal  (see each)
--   charge               the "BossCharge" telegraph value
--   attune               Witness attunement (OB-E-17): status + transaction
--   challengeRewards     the Witness Seal of each challenger (OB-E-17)

local Config = script.Parent.Parent.Config
local Items = require(Config.Items)
local BossGear = require(Config.BossGear047)
local StatCaps = require(Config.StatCaps)

local Caps = StatCaps.BossTraits

export type Action = { [string]: any }
export type State = {
	ready: { [string]: number },
	targetReady: { [any]: number },
	hits: { [any]: { n: number, at: number } },
	weights: { [any]: { n: number, at: number } },
	pressure: number,
	pressureAt: number,
	citations: { { id: string, at: number } },
	citeReady: boolean,
	casts: number,
	toneReady: boolean,
	lastElement: string?,
	lastElementAt: number,
	taken: number,
	recent: { number },
	calmUntil: number,
	relayUsed: boolean,
}

local BossGearRules = {}

local NEVER = -math.huge

local function weak(): any
	return setmetatable({}, { __mode = "k" })
end

function BossGearRules.newState(): State
	return {
		ready = {},
		targetReady = weak(),
		hits = weak(),
		weights = weak(),
		pressure = 0,
		pressureAt = NEVER,
		citations = {},
		citeReady = false,
		casts = 0,
		toneReady = false,
		lastElement = nil,
		lastElementAt = NEVER,
		taken = 0,
		recent = {},
		calmUntil = NEVER,
		relayUsed = false,
	}
end

-- A new run: the once-per-run Spare Relay is armed again.
function BossGearRules.resetRun(state: State)
	state.relayUsed = false
end

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------

-- The boss trait of a piece: the template's trait if it is a boss trait,
-- its Witnessed variant when the instance carries it. An instance `trait`
-- never replaces a boss piece's primary with anything else.
function BossGearRules.traitOf(item: any): BossGear.Trait?
	if type(item) ~= "table" then
		return nil
	end
	local template = Items[item.id]
	local base = template and template.trait and BossGear.Traits[template.trait]
	if not base or base.witnessed then
		return nil
	end
	if base.witnessedId and item.trait == base.witnessedId then
		return BossGear.Traits[base.witnessedId]
	end
	return base
end

function BossGearRules.isWitnessed(item: any): boolean
	local def = BossGearRules.traitOf(item)
	return def ~= nil and def.witnessed == true
end

-- Gear score a boss piece adds on top of its tier (0 for anything else and
-- for bound items).
function BossGearRules.score(item: any): number
	if type(item) ~= "table" or item.bound then
		return 0
	end
	local def = BossGearRules.traitOf(item)
	if not def then
		return 0
	end
	return BossGear.ScorePerTrait + (if def.witnessed then BossGear.ScoreWitnessed else 0)
end

---------------------------------------------------------------------------
-- Shared helpers
---------------------------------------------------------------------------

local function isReady(state: State, name: string, now: number): boolean
	return (state.ready[name] or NEVER) <= now
end

local function arm(state: State, name: string, now: number, seconds: number?)
	if seconds and seconds > 0 then
		state.ready[name] = now + seconds
	end
end

local function hasElement(list: { string }?, element: string?): boolean
	if not list then
		return true
	end
	return element ~= nil and table.find(list, element) ~= nil
end

-- One effect with its magnitudes scaled (Witnessed) and capped.
local function scaled(effect: BossGear.Effect, scale: number, base: number?): Action
	local a: Action = table.clone(effect)
	local kind = effect.kind
	if kind == "amp" then
		a.amount = math.min(Caps.outgoing, effect.amount * scale)
	elseif kind == "burst" or kind == "nova" or kind == "shield" and effect.amount then
		a.amount = effect.amount * scale
	elseif kind == "zone" then
		a.dps = effect.dps * scale
	elseif kind == "heal" then
		a.amount = (base or 0) * math.min(Caps.heal, effect.ratio * scale)
	elseif kind == "arc" or kind == "mana" or kind == "shield" then
		a.amount = (base or 0) * effect.ratio * scale
	elseif kind == "reflect" then
		a.amount = (base or 0) * math.min(Caps.reflect, effect.ratio * scale)
	elseif kind == "cooldowns" then
		a.seconds = effect.seconds * scale
	elseif kind == "drain" then
		a.amount = effect.amount * scale
		a.npcMana = effect.npcMana * scale
	elseif kind == "status" and effect.magnitude then
		if effect.id == "Slow" then
			a.magnitude = math.max(Caps.slowMin, 1 - (1 - effect.magnitude) * scale)
		elseif effect.id == "Frailty" then
			a.magnitude = math.min(Caps.frailty, effect.magnitude * scale)
		end
	elseif kind == "haste" then
		a.magnitude = 1 + (effect.magnitude - 1) * scale
	end
	return a
end

-- A continuous incoming multiplier, scaled and floored.
local function reduction(multiplier: number, scale: number): number
	return math.max(Caps.incomingMin, 1 - (1 - multiplier) * scale)
end

---------------------------------------------------------------------------
-- Focus (offense)
---------------------------------------------------------------------------

-- An accepted cast. Returns nothing; updates the cast-driven gauges.
function BossGearRules.onCast(state: State, def: BossGear.Trait, spellId: string, now: number)
	local t = def.trigger
	if t.on == "pressure" then
		if now - state.pressureAt > t.decay then
			state.pressure = 0
		end
		state.pressure = math.min(t.max, state.pressure + 1)
		state.pressureAt = now
	elseif t.on == "citation" then
		local kept: { { id: string, at: number } } = {}
		for _, c in state.citations do
			if now - c.at <= t.window and c.id ~= spellId then
				table.insert(kept, c)
			end
		end
		table.insert(kept, { id = spellId, at = now })
		state.citations = kept
		if #kept >= t.distinct and isReady(state, "citation", now) then
			state.citeReady = true
		end
	elseif t.on == "tone" then
		state.casts += 1
		if state.casts >= t.every then
			state.casts = 0
			state.toneReady = true
		end
	end
end

export type HitFacts = {
	target: any, -- a key for the victim (its Humanoid)
	element: string?,
	distance: number?,
	targetFraction: number?, -- victim health / max health before the hit
	shielded: boolean?,
	slowed: boolean?, -- Slowed or Rooted
	isPlayer: boolean?,
	dealt: number?, -- afterHit: what the hit actually took
	riders: { Action }?, -- afterHit: what `outgoing` armed for this hit
}

-- Before a direct hit lands: the +damage fraction it gains (capped) and the
-- riders it carries (run after it lands, by afterHit).
function BossGearRules.outgoing(state: State, def: BossGear.Trait, facts: HitFacts, now: number): (number, { Action })
	local t = def.trigger
	local fires = false
	if t.on == "farHit" then
		fires = (facts.distance or 0) >= t.distance
	elseif t.on == "lowTarget" then
		fires = facts.targetFraction ~= nil and facts.targetFraction < t.below
	elseif t.on == "elementSwap" then
		fires = facts.element ~= nil
			and state.lastElement ~= nil
			and facts.element ~= state.lastElement
			and now - state.lastElementAt <= t.window
		if facts.element then
			state.lastElement = facts.element
			state.lastElementAt = now
		end
	elseif t.on == "pressure" then
		if now - state.pressureAt > t.decay then
			state.pressure = 0
		end
		fires = state.pressure >= t.max
		if fires then
			state.pressure = 0
		end
	elseif t.on == "citation" then
		fires = state.citeReady
		if fires then
			state.citeReady = false
			state.citations = {}
			arm(state, "citation", now, t.cooldown)
		end
	elseif t.on == "tone" then
		fires = state.toneReady
		state.toneReady = false
	elseif t.on == "shieldedHit" then
		fires = facts.shielded == true and isReady(state, "trait", now)
		if fires then
			arm(state, "trait", now, t.cooldown)
		end
	end
	if not fires then
		return 0, {}
	end
	local amp = 0
	local riders: { Action } = {}
	for _, effect in def.effects do
		local a = scaled(effect, def.scale)
		if a.kind == "amp" then
			amp += a.amount
		else
			table.insert(riders, a)
		end
	end
	return math.min(Caps.outgoing, amp), riders
end

-- After a direct hit landed (`facts.dealt` > 0): the actions it triggers.
function BossGearRules.afterHit(state: State, def: BossGear.Trait, facts: HitFacts, now: number): { Action }
	local actions: { Action } = {}
	for _, rider in (facts.riders or {}) :: { Action } do
		table.insert(actions, rider)
	end
	local dealt = facts.dealt or 0
	if dealt <= 0 then
		return actions
	end
	local t = def.trigger
	local function emit()
		for _, effect in def.effects do
			if effect.kind == "stackSlow" then
				local w = state.weights[facts.target]
				local n = if w and now - w.at <= effect.duration then w.n else 0
				n = math.min(effect.max, n + 1)
				state.weights[facts.target] = { n = n, at = now }
				table.insert(actions, {
					kind = "status",
					id = "Slow",
					magnitude = math.max(Caps.slowMin, 1 - effect.step * n * def.scale),
					duration = effect.duration,
					weights = n,
				})
			else
				table.insert(actions, scaled(effect, def.scale, dealt))
			end
		end
	end
	if t.on == "hit" then
		if not hasElement(t.element, facts.element) then
			return actions
		end
		if t.perTarget then
			if (state.targetReady[facts.target] or NEVER) > now then
				return actions
			end
			state.targetReady[facts.target] = now + t.perTarget
		elseif t.cooldown then
			if not isReady(state, "trait", now) then
				return actions
			end
			arm(state, "trait", now, t.cooldown)
		end
		emit()
	elseif t.on == "nthHit" then
		local h = state.hits[facts.target]
		local n = if h and now - h.at <= t.window then h.n + 1 else 1
		if n >= t.count then
			state.hits[facts.target] = nil
			emit()
		else
			state.hits[facts.target] = { n = n, at = now }
			if n == t.count - 1 then
				table.insert(actions, { kind = "omen", duration = t.window })
			end
		end
	elseif t.on == "slowedHit" then
		if facts.slowed then
			emit()
		end
	end
	return actions
end

-- You killed something.
function BossGearRules.onKill(state: State, def: BossGear.Trait, now: number): { Action }
	local t = def.trigger
	if t.on ~= "kill" or not isReady(state, "trait", now) then
		return {}
	end
	arm(state, "trait", now, t.cooldown)
	local actions: { Action } = {}
	for _, effect in def.effects do
		table.insert(actions, scaled(effect, def.scale))
	end
	return actions
end

---------------------------------------------------------------------------
-- Wardcoat (defense)
---------------------------------------------------------------------------

export type TakenFacts = {
	amount: number,
	maxHealth: number,
	health: number,
	plateHp: number?,
	plates: number?, -- intact plates
	element: string?,
	direct: boolean?,
	isTick: boolean?,
	channeling: boolean?,
	lastDamagedAt: number?, -- before this hit (0 / nil = never)
}

-- A hit you are about to take: the multiplier for it and the actions it
-- triggers on you.
function BossGearRules.incoming(state: State, def: BossGear.Trait, facts: TakenFacts, now: number): (number, { Action })
	local t = def.trigger
	local multiplier = 1
	local actions: { Action } = {}
	local amount = math.max(0, facts.amount)
	local fraction = if facts.maxHealth > 0 then facts.health / facts.maxHealth else 1
	local function each(fn: (Action) -> ())
		for _, effect in def.effects do
			fn(scaled(effect, def.scale, amount))
		end
	end
	if t.on == "lowHealth" then
		if fraction < t.below then
			if t.cooldown then
				if isReady(state, "trait", now) then
					arm(state, "trait", now, t.cooldown)
					each(function(a)
						table.insert(actions, a)
					end)
				end
			else
				multiplier = reduction(def.effects[1].multiplier, def.scale)
			end
		end
	elseif t.on == "calm" then
		local last = facts.lastDamagedAt or 0
		if last <= 0 or now - last >= t.seconds then
			multiplier = reduction(def.effects[1].multiplier, def.scale)
		end
	elseif t.on == "bigHit" then
		if amount >= t.ratio * facts.maxHealth and isReady(state, "trait", now) then
			arm(state, "trait", now, t.cooldown)
			for _, effect in def.effects do
				if effect.kind == "echo" then
					local share = math.min(0.5, effect.ratio * def.scale)
					multiplier = 1 - share
					table.insert(actions, { kind = "echo", amount = amount * share, delay = effect.delay })
				else
					table.insert(actions, scaled(effect, def.scale, amount))
				end
			end
		end
	elseif t.on == "nthTaken" then
		state.taken += 1
		if state.taken >= t.count then
			state.taken = 0
			multiplier = 0
			table.insert(actions, { kind = "negate" })
		end
	elseif t.on == "elementTaken" then
		if hasElement(t.element, facts.element) and (not t.cooldown or isReady(state, "trait", now)) then
			arm(state, "trait", now, t.cooldown)
			for _, effect in def.effects do
				if effect.kind == "reduce" then
					multiplier = reduction(effect.multiplier, def.scale)
				else
					table.insert(actions, scaled(effect, def.scale, amount))
				end
			end
		end
	elseif t.on == "burstTaken" then
		if state.calmUntil > now then
			multiplier = reduction(def.effects[1].multiplier, def.scale)
		else
			local kept: { number } = {}
			for _, at in state.recent do
				if now - at <= t.window then
					table.insert(kept, at)
				end
			end
			table.insert(kept, now)
			state.recent = kept
			if #kept >= t.count and isReady(state, "trait", now) then
				arm(state, "trait", now, t.cooldown)
				state.calmUntil = now + def.effects[1].duration
				state.recent = {}
				table.insert(actions, { kind = "calm", untilTime = state.calmUntil })
			end
		end
	elseif t.on == "indirectTaken" then
		if not facts.direct then
			multiplier = reduction(def.effects[1].multiplier, def.scale)
		end
	elseif t.on == "directTaken" then
		if facts.direct then
			local effect = def.effects[1]
			if effect.kind == "perPlate" then
				local plates = math.min(effect.max, facts.plates or 0)
				multiplier = math.max(Caps.incomingMin, 1 - effect.amount * plates * def.scale)
			elseif isReady(state, "trait", now) then
				arm(state, "trait", now, t.cooldown)
				each(function(a)
					table.insert(actions, a)
				end)
			end
		end
	elseif t.on == "channeling" then
		if facts.channeling then
			multiplier = reduction(def.effects[1].multiplier, def.scale)
		end
	elseif t.on == "crossHalf" then
		local pool = facts.health + (facts.plateHp or 0)
		local threshold = t.at * facts.maxHealth
		local after = pool - amount
		if facts.health > threshold and after < threshold and amount > 0 and isReady(state, "trait", now) then
			arm(state, "trait", now, t.cooldown)
			local below = threshold - math.max(0, after)
			local saved = below * math.min(0.75, def.effects[1].ratio * def.scale)
			multiplier = (amount - saved) / amount
			table.insert(actions, { kind = "clamp", saved = saved })
		end
	end
	return multiplier, actions
end

-- One of your armor plates broke.
function BossGearRules.onPlateBroken(state: State, def: BossGear.Trait, now: number): { Action }
	local t = def.trigger
	if t.on ~= "plateBreak" or not isReady(state, "trait", now) then
		return {}
	end
	arm(state, "trait", now, t.cooldown)
	local actions: { Action } = {}
	for _, effect in def.effects do
		table.insert(actions, scaled(effect, def.scale))
	end
	return actions
end

-- A hit would kill you: the health to keep (nil = die) and its actions.
function BossGearRules.lethal(state: State, def: BossGear.Trait, mana: number): (number?, { Action })
	local t = def.trigger
	if t.on ~= "lethal" or state.relayUsed or mana < t.minMana then
		return nil, {}
	end
	state.relayUsed = true
	local effect = def.effects[1]
	return effect.health, { { kind = "survive", invulnerable = effect.invulnerable, mana = mana } }
end

---------------------------------------------------------------------------
-- Telegraph
---------------------------------------------------------------------------

-- The public "BossCharge" value (and its max) of the wearer's trait, or nil
-- when the trait has no gauge. OB-E-26: Third Ring counts the hits on its
-- most-hit target in the window; Broken Gate is 1 while the gate is ready
-- (`facts.lastDamagedAt`: the wearer's last damage, 0 / nil = never).
function BossGearRules.charge(
	state: State,
	def: BossGear.Trait,
	now: number,
	facts: { lastDamagedAt: number? }?
): (number?, number?)
	local t = def.trigger
	if t.on == "nthHit" then
		local best = 0
		for _, h in state.hits do
			if now - h.at <= t.window then
				best = math.max(best, h.n)
			end
		end
		return best, t.count
	elseif t.on == "calm" then
		local last = facts and facts.lastDamagedAt or 0
		return if last <= 0 or now - last >= t.seconds then 1 else 0, 1
	elseif t.on == "pressure" then
		return if now - state.pressureAt > t.decay then 0 else state.pressure, t.max
	elseif t.on == "citation" then
		return if state.citeReady then t.distinct else #state.citations, t.distinct
	elseif t.on == "tone" then
		return if state.toneReady then t.every else state.casts, t.every
	elseif t.on == "nthTaken" then
		return state.taken, t.count
	elseif t.on == "burstTaken" then
		return if state.calmUntil > now then 1 else 0, 1
	elseif t.on == "lethal" then
		return if state.relayUsed then 0 else 1, 1
	elseif t.on == "shieldedHit" or t.on == "kill" or t.on == "crossHalf" or (t.on == "lowHealth" and t.cooldown) then
		return if isReady(state, "trait", now) then 1 else 0, 1
	end
	return nil, nil
end

---------------------------------------------------------------------------
-- Challenge incentive (OB-E-17)
---------------------------------------------------------------------------

-- userId -> the boss's Witness Seal, for every challenger (one each).
function BossGearRules.challengeRewards(bossId: string, challengers: { [number]: boolean }): { [string]: string }
	local seal = BossGear.Seals[bossId]
	local out: { [string]: string } = {}
	if not seal then
		return out
	end
	for userId, passed in challengers do
		if passed then
			out[tostring(userId)] = seal
		end
	end
	return out
end

-- Witness attunement: can this stash piece be attuned? nil = yes, else a
-- Config/Strings key. One Witness Seal of the piece's boss and gold.
function BossGearRules.attuneBlocked(item: any, stash: { any }, gold: number): string?
	local def = BossGearRules.traitOf(item)
	if not def then
		return "BossGear.AttuneNotBossPiece"
	end
	if def.witnessed then
		return "BossGear.AttuneAlready"
	end
	if item.bound then
		return "BossGear.AttuneNotBossPiece"
	end
	local seal = BossGear.Seals[def.boss]
	local have = false
	for _, other in stash do
		if other.id == seal and not other.bound then
			have = true
			break
		end
	end
	if not have then
		return "BossGear.AttuneNeedsSeal"
	end
	if gold < BossGear.AttuneGold[def.tier] then
		return "BossGear.AttuneNeedsGold"
	end
	return nil
end

-- The one InventoryService transaction of an attunement (the caller checked
-- attuneBlocked; Transact re-checks everything it owns).
function BossGearRules.attuneTransaction(item: any): any
	local def = assert(BossGearRules.traitOf(item))
	return {
		reason = `BossAttune:{item.uid}`,
		spendGold = BossGear.AttuneGold[def.tier],
		takeFromStash = { { templateId = BossGear.Seals[def.boss], count = 1 } },
		setFields = { uid = item.uid, fields = { trait = def.witnessedId } },
	}
end

return table.freeze(BossGearRules)
