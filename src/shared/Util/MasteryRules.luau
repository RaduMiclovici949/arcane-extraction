--!strict
-- 0.47 G02 spell mastery choices: pure, shared rules (server authority, client
-- display / cast prediction). Data: Config/Mastery047 (bible, generated).
-- Notes and every [DEFAULT]: docs/audits/0.47/G/MASTERY.md.
--
--   resolve(choiceId)     what the choice does to its REAL spell: a list of
--                         applied modifiers, or the exact reason it is blocked
--                         (a modifier with no real counterpart blocks the whole
--                         choice; the bible: "block and report; never silently
--                         substitute"). superseded_modifiers are never applied.
--   effective(spell, choiceId, combatModel)
--                         the spell definition the SAME SpellService pipeline
--                         and handlers run (same id, statuses, caps). Pipeline
--                         scalars (manaScale, cooldownScale, windUpScale,
--                         windUpAdd, damageScale, directScale) are read by
--                         SpellService / CombatRules / Context and land under
--                         Config/StatCaps (costMultiplier) and Util/CombatMath.
--   canEquip / canUnlock  the equip rule: at most one choice per spell, chosen
--                         at safe preparation only (never in a run), base spell
--                         always available (clear = base), Watch spells are not
--                         ordinary choices.
--   trial facts           where and how often a verified trial counts.
--   accounting(choiceId)  "live" (bible as authored), "adapted" (FA-0.47-13
--                         re-design against the real spell: Config/Mastery047
--                         `adapted`) or "blocked" (with the resolve reason).
--   Watch choices (Bind / Siren Light, OB-G-16) resolve like any other but are
--                         equipped only by a player who has served the Watch
--                         and run only on a police run (ProgressExtrasService).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Shared.Config
local Mastery047 = require(Config.Mastery047)
local Spells = require(Config.Spells)
local SpellBalance = require(Config.SpellBalance)
local StatCaps = require(Config.StatCaps)
local CombatFeel = require(Config.CombatFeel)
local Statuses = require(Config.Statuses)

local MasteryRules = {}

export type Applied = { key: string, value: number, target: string }

-- [DEFAULT] (0.47 autonomous design): the most one authored modifier may move a
-- number (the bible's are within +-25 %), and the pipeline scalar bounds.
MasteryRules.MaxPct = 25
MasteryRules.ScaleMin = 0.5
MasteryRules.ScaleMax = 1.5
-- Trials: a site counts within its footprint plus this margin (studs) [DEFAULT]
MasteryRules.SiteMargin = 10
-- A delayed (telegraphed) spell's warning never drops under this [DEFAULT]
MasteryRules.MinWarning = 0.5
-- A meaningful use is credited at most once per accepted cast, and only while
-- the cast's effects can still land (lingering zones, walls, shields) [DEFAULT]
MasteryRules.UseWindowSeconds = 20
-- A self / movement spell is meaningful only under a real threat: the caster
-- took damage from someone else or hit a valid target this recently [DEFAULT]
MasteryRules.ThreatSeconds = 8
MasteryRules.TrialUnlockPrefix = "MasteryTrial_"
MasteryRules.AttributeName = "MasteryEquip"

local function pct(value: number): number
	return 1 + value / 100
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = deepCopy(v)
	end
	return copy
end

local function positive(value: any): boolean
	return type(value) == "number" and value > 0
end

-- Live wind-up seconds of a base spell (Util/CombatRules.windUp without the
-- mastery scalars): tier 3-4 spells of kinds that are not instant.
function MasteryRules.baseWindUp(spell: any): number
	if CombatFeel.WindUp.InstantKinds[spell.kind] then
		return 0
	end
	return CombatFeel.WindUp.ByTier[spell.tier or 1] or 0
end

-- The per-hit (or per-second) base damage the live pipeline uses.
function MasteryRules.baseDamage(spell: any, combatModel: boolean): number
	local balance = SpellBalance.ById[spell.id]
	if combatModel and spell.damage and balance and balance.damage then
		return balance.damage
	end
	return spell.damage or 0
end

local function baseMana(spell: any): number
	local balance = SpellBalance.ById[spell.id]
	return math.max(spell.manaCost or 0, balance and balance.manaCost or 0)
end

local function dealsDamage(spell: any): boolean
	if positive(spell.damage) or positive(spell.touchDps) or positive(spell.castPenalty) then
		return true
	end
	for _, strike in spell.pattern or {} do
		if positive(strike.damage) then
			return true
		end
	end
	return false
end

-- Scales the durations of the spell's statuses with these ids (nil = all).
local function scaleStatuses(d: any, ids: { [string]: boolean }?, factor: number, field: string?): boolean
	local found = false
	for _, status in d.statuses or {} do
		if not ids or ids[status.id] then
			local key = field or "duration"
			if type(status[key]) == "number" then
				status[key] *= factor
				found = true
			end
		end
	end
	return found
end

local function scaleField(d: any, field: string, factor: number): boolean
	if positive(d[field]) then
		d[field] *= factor
		return true
	end
	return false
end

local function mulScalar(d: any, field: string, factor: number)
	d[field] = (d[field] or 1) * factor
end

-- One modifier: mutate the copy `d` (base `s`), return the target name, or
-- nil + why it has no real counterpart on this spell.
type Modifier = (d: any, s: any, value: number) -> (string?, string?)

local function fieldModifier(fields: { string }): Modifier
	return function(d, _s, value)
		for _, field in fields do
			if scaleField(d, field, pct(value)) then
				return field, nil
			end
		end
		return nil, `no {table.concat(fields, " / ")}`
	end
end

local function statusModifier(ids: { string }): Modifier
	local set: { [string]: boolean } = {}
	for _, id in ids do
		set[id] = true
	end
	return function(d, _s, value)
		if scaleStatuses(d, set, pct(value)) then
			return `statuses {table.concat(ids, "/")} duration`, nil
		end
		return nil, `no {table.concat(ids, "/")} status`
	end
end

-- A number inside a nested table of the spell (onBreak.damage, wake.dps...).
local function nestedModifier(field: string, key: string, mode: "pct" | "pp" | "add"): Modifier
	return function(d, _s, value)
		local t = d[field]
		if type(t) ~= "table" or type(t[key]) ~= "number" then
			return nil, `no {field}.{key}`
		end
		if mode == "pct" then
			if t[key] <= 0 then
				return nil, `no {field}.{key}`
			end
			t[key] *= pct(value)
		elseif mode == "pp" then
			t[key] += value / 100
		else
			t[key] += value
		end
		return `{field}.{key}`, nil
	end
end

-- Durations of the spell's mark statuses (Config/Statuses mark = true:
-- Coalbrand, Radiance, Mark) that a later hit cashes in.
local function markDurations(d: any, factor: number): boolean
	local found = false
	for _, status in d.statuses or {} do
		local def = Statuses[status.id]
		if def and def.mark and type(status.duration) == "number" then
			status.duration *= factor
			found = true
		end
	end
	return found
end

local MODIFIERS: { [string]: Modifier } = {
	mana_cost_pct = function(d, s, value)
		if baseMana(s) <= 0 then
			return nil, "costs no mana"
		end
		mulScalar(d, "manaScale", pct(value))
		return "manaScale", nil
	end,
	mana_per_second_pct = function(d, s, value)
		if s.kind ~= "Beam" or baseMana(s) <= 0 then
			return nil, "no mana per second"
		end
		mulScalar(d, "manaScale", pct(value))
		return "manaScale", nil
	end,
	cooldown_pct = function(d, s, value)
		if not positive(s.cooldown) then
			return nil, "no cooldown"
		end
		mulScalar(d, "cooldownScale", pct(value))
		return "cooldownScale", nil
	end,
	windup_pct = function(d, s, value)
		if MasteryRules.baseWindUp(s) <= 0 then
			return nil, "no wind-up (instant kind or tier 1-2)"
		end
		mulScalar(d, "windUpScale", pct(value))
		return "windUpScale", nil
	end,
	windup_seconds_add = function(d, s, value)
		if MasteryRules.baseWindUp(s) <= 0 then
			return nil, "no wind-up (instant kind or tier 1-2)"
		end
		d.windUpAdd = (d.windUpAdd or 0) + value
		return "windUpAdd", nil
	end,
	hit_damage_pct = function(d, s, value)
		if not dealsDamage(s) then
			return nil, "deals no damage"
		end
		mulScalar(d, "damageScale", pct(value))
		return "damageScale", nil
	end,
	damage_per_second_pct = function(d, s, value)
		if s.kind == "Status" and scaleStatuses(d, { Burn = true }, pct(value), "magnitude") then
			return "statuses Burn magnitude", nil
		end
		if not dealsDamage(s) or s.kind == "Status" then
			return nil, "deals no damage per second"
		end
		mulScalar(d, "damageScale", pct(value))
		return "damageScale", nil
	end,
	damage_pct = function(d, s, value)
		if positive(s.damage) then
			mulScalar(d, "damageScale", pct(value))
			return "damageScale", nil
		end
		-- Static Field's only damage is its cast penalty [DEFAULT]
		if scaleField(d, "castPenalty", pct(value)) then
			return "castPenalty", nil
		end
		return nil, "deals no damage"
	end,
	first_hit_damage_pct = function(d, s, value)
		if not positive(s.damage) then
			return nil, "deals no damage"
		end
		mulScalar(d, "directScale", pct(value))
		return "directScale", nil
	end,
	duration_pct = function(d, s, value)
		if scaleField(d, "duration", pct(value)) then
			return "duration", nil
		end
		if (s.kind == "Self" or s.kind == "Status") and scaleStatuses(d, nil, pct(value)) then
			return "statuses duration", nil
		end
		return nil, "no duration"
	end,
	-- a Teleport's reach is its `distance`; a Crossing / Illuminate / Decoy
	-- utility's reach is its `castRange` (their only range field)
	range_pct = function(d, s, value)
		if scaleField(d, "range", pct(value)) then
			return "range", nil
		end
		if s.kind == "Teleport" and scaleField(d, "distance", pct(value)) then
			return "distance (teleport reach)", nil
		end
		if s.kind == "Utility" and scaleField(d, "castRange", pct(value)) then
			return "castRange (utility reach)", nil
		end
		return nil, "no range"
	end,
	cast_range_pct = function(d, s, value)
		if scaleField(d, "castRange", pct(value)) then
			return "castRange", nil
		end
		if s.allyTarget and scaleField(d, "range", pct(value)) then
			return "range (ally reach)", nil
		end
		return nil, "no cast range"
	end,
	projectile_speed_pct = fieldModifier({ "speed" }),
	radius_pct = function(d, _s, value)
		local factor = pct(value)
		if not scaleField(d, "radius", factor) then
			return nil, "no radius"
		end
		for _, strike in d.pattern or {} do
			for _, key in { "radius", "inner", "length" } do
				if type(strike[key]) == "number" then
					strike[key] *= factor
				end
			end
		end
		return if d.pattern then "radius + pattern" else "radius", nil
	end,
	travel_pct = fieldModifier({ "distance" }),
	distance_pct = fieldModifier({ "distance" }),
	pull_distance_pct = fieldModifier({ "distance" }),
	cone_width_pct = function(d, _s, value)
		if scaleField(d, "coneAngle", pct(value)) then
			return "coneAngle", nil
		end
		if d.pellets and positive(d.pellets.spread) then
			d.pellets.spread *= pct(value)
			return "pellets.spread", nil
		end
		return nil, "no cone"
	end,
	spread_pct = function(d, _s, value)
		if d.pellets and positive(d.pellets.spread) then
			d.pellets.spread *= pct(value)
			return "pellets.spread", nil
		end
		return nil, "no spread"
	end,
	warning_seconds_add = function(d, s, value)
		if not positive(s.delay) then
			return nil, "no warning delay"
		end
		-- a shorter warning stays a real warning: at most 20 % shorter and never
		-- under MinWarning seconds [DEFAULT]
		if value < 0 and s.delay + value < math.max(MasteryRules.MinWarning, s.delay * 0.8) then
			return nil, "would cut the explicit warning below its floor"
		end
		d.delay += value
		return "delay", nil
	end,
	blast_radius_pct = function(d, s, value)
		if scaleField(d, "impactRadius", pct(value)) then
			return "impactRadius", nil
		end
		if s.kind == "Area" and scaleField(d, "radius", pct(value)) then
			return "radius", nil
		end
		return nil, "no blast radius"
	end,
	zone_radius_pct = function(d, _s, value)
		if d.strikes and positive(d.strikes.radius) then
			d.strikes.radius *= pct(value)
			return "strikes.radius", nil
		end
		return nil, "no strike zone"
	end,
	shield_pct = fieldModifier({ "absorb" }),
	temporary_armor_pct = fieldModifier({ "absorb" }), -- Stone Skin's armor is its absorb [DEFAULT]
	total_heal_pct = function(d, _s, value)
		if scaleField(d, "heal", pct(value)) then
			return "heal", nil
		end
		if scaleStatuses(d, { Regen = true }, pct(value), "magnitude") then
			return "statuses Regen magnitude", nil
		end
		return nil, "no healing"
	end,
	revive_hp_flat = function(d, _s, value)
		if not positive(d.reviveHealth) then
			return nil, "no revive"
		end
		d.reviveHealth += value
		return "reviveHealth", nil
	end,
	root_duration_pct = statusModifier({ "Root" }),
	slow_duration_pct = statusModifier({ "Slow" }),
	mark_duration_pct = statusModifier({ "Mark" }),
	reveal_duration_pct = statusModifier({ "Revealed" }),
	wall_length_pct = fieldModifier({ "length" }),
	knockback_pct = fieldModifier({ "knockback" }),
	time_saved_seconds_add = function(d, _s, value)
		if not positive(d.timeSaved) then
			return nil, "no time saved"
		end
		d.timeSaved += value
		return "timeSaved", nil
	end,
	history_seconds_add = function(d, s, value)
		if s.mode ~= "Rewind" or not positive(d.duration) then
			return nil, "no rewind history"
		end
		d.duration += value
		return "duration (rewind history)", nil
	end,
	channel_seconds_add = function(d, _s, value)
		if not positive(d.channelSeconds) then
			return nil, "no channel"
		end
		d.channelSeconds += value
		return "channelSeconds", nil
	end,
	window_seconds_add = function(d, s, value)
		if not s.reflect or not positive(d.duration) then
			return nil, "no reflect window"
		end
		d.duration += value
		return "duration (reflect window)", nil
	end,
	vulnerability_pp = function(d, _s, value)
		for _, status in d.statuses or {} do
			if status.id == "Frailty" and type(status.magnitude) == "number" then
				status.magnitude += value / 100
				return "statuses Frailty magnitude", nil
			end
		end
		return nil, "no vulnerability status"
	end,
	heal_fraction_pp = function(d, _s, value)
		if not positive(d.lifesteal) then
			return nil, "no lifesteal"
		end
		d.lifesteal += value / 100
		return "lifesteal", nil
	end,
	combo_bonus_pp = function(d, _s, value)
		if not d.combo then
			return nil, "no combo"
		end
		d.combo.multiplier += value / 100
		return "combo.multiplier", nil
	end,
	jump_range_pct = function(d, _s, value)
		if not d.chain then
			return nil, "no chain"
		end
		d.chain.range *= pct(value)
		return "chain.range", nil
	end,
	homing_strength_pct = fieldModifier({ "homing" }),
	steal_rate_pct = fieldModifier({ "manaSteal" }),
	pull_strength_pct = fieldModifier({ "pull" }),
	leash_pct = function(d, s, value)
		if s.mode == "Owl" and scaleField(d, "range", pct(value)) then
			return "range (owl leash)", nil
		end
		return nil, "no leash"
	end,
	-- "unchanged" is an assertion, not a change: it applies nothing
	max_mana_saved_unchanged = function(_d, _s, _value)
		return "unchanged", nil
	end,
	-- No live counterpart (kept for the bible's `adapted.from` records): Overcharge
	-- grants free casts (no discount), Night Eyes has no scan radius.
	discount_pp = function()
		return nil, "Overcharge has free casts, no discount"
	end,
	scan_radius_pct = function()
		return nil, "Night Eyes has no scan radius"
	end,

	-- FA-0.47-13 (OB-G-11..16): keys of the adapted choices, each a real field
	-- its handler reads (Config/Mastery047 `adapted`; docs/audits/0.47/G/MASTERY.md).
	-- Built: Burn's healing reduction is now a per-application value
	-- (StatusService healTaken); a lower healTaken = less healing taken.
	healing_reduction_pp = function(d, _s, value)
		for _, status in d.statuses or {} do
			if status.id == "Burn" then
				local base = Statuses.Burn.healTaken or 1
				status.healTaken = math.clamp(base - value / 100, 0.3, 1)
				return "statuses Burn healTaken", nil
			end
		end
		return nil, "no Burn status"
	end,
	-- Built: Rewind's heal back is capped at the health you return to minus this
	heal_cap_flat = function(d, s, value)
		if s.mode ~= "Rewind" or value >= 0 then
			return nil, "no rewind heal to cap"
		end
		d.rewindHealCut = -value
		return "rewindHealCut", nil
	end,
	break_damage_pct = nestedModifier("onBreak", "damage", "pct"),
	break_slow_duration_pct = nestedModifier("onBreak", "slowSeconds", "pct"),
	break_decoy_duration_pct = nestedModifier("onBreak", "decoy", "pct"),
	wake_dps_pct = nestedModifier("wake", "dps", "pct"),
	wake_duration_pct = nestedModifier("wake", "duration", "pct"),
	retaliate_cooldown_pct = nestedModifier("retaliate", "cooldown", "pct"),
	absorb_haste_duration_pct = nestedModifier("onProjectileAbsorb", "duration", "pct"),
	ward_share_pp = nestedModifier("ward", "share", "pp"),
	ward_count_add = nestedModifier("ward", "count", "add"),
	ward_interval_pct = nestedModifier("ward", "interval", "pct"),
	restore_pct = nestedModifier("restoreAfterHit", "max", "pct"),
	mark_bonus_pct = nestedModifier("consumeMark", "bonus", "pct"),
	brand_duration_pct = function(d, _s, value)
		if markDurations(d, pct(value)) then
			return "statuses mark duration", nil
		end
		return nil, "no mark status"
	end,
	channel_duration_pct = fieldModifier({ "maxDuration" }),
	caster_speed_pct = function(d, _s, value)
		if not scaleField(d, "casterSpeed", pct(value)) then
			return nil, "no casterSpeed"
		end
		d.casterSpeed = math.min(d.casterSpeed, 1)
		return "casterSpeed", nil
	end,
	turn_rate_pct = fieldModifier({ "turnRate" }),
	beam_width_pct = fieldModifier({ "width" }),
	entry_push_pct = fieldModifier({ "entryPush" }),
	regen_pause_pct = fieldModifier({ "regenPause" }),
	gravity_pct = fieldModifier({ "gravity" }),
	-- a speed buff on yourself (Slipstream): +pp on its magnitude
	haste_pp = function(d, _s, value)
		for _, status in d.statuses or {} do
			local def = Statuses[status.id]
			if def and def.buff and def.speed == "magnitude" and type(status.magnitude) == "number" then
				status.magnitude += value / 100
				return `statuses {status.id} magnitude`, nil
			end
		end
		return nil, "no speed buff"
	end,
	-- Braced: scales the slow amount (1 - selfSlow), never above full speed
	brace_slow_pct = function(d, _s, value)
		if not positive(d.selfSlow) then
			return nil, "no selfSlow"
		end
		d.selfSlow = math.min(1, 1 - (1 - d.selfSlow) * pct(value))
		return "selfSlow", nil
	end,
	ally_count_add = function(d, _s, value)
		if not positive(d.allyCount) then
			return nil, "no allyCount"
		end
		d.allyCount += value
		return "allyCount", nil
	end,
	-- Night Eyes glows at any range; this limits the glow (client draws it)
	glow_range_studs = function(d, _s, value)
		for _, status in d.statuses or {} do
			if status.id == "NightEyes" then
				d.scanRadius = value
				return "scanRadius", nil
			end
		end
		return nil, "no Night Eyes"
	end,
	-- Phoenix Rebirth (SingleUse death prevention): what follows the rebirth
	rebirth_hidden_seconds_add = function(d, s, value)
		if s.mode ~= "Phoenix" then
			return nil, "no rebirth"
		end
		d.rebirth = d.rebirth or {}
		d.rebirth.hidden = value
		return "rebirth.hidden", nil
	end,
	rebirth_revealed_seconds_add = function(d, s, value)
		if s.mode ~= "Phoenix" then
			return nil, "no rebirth"
		end
		d.rebirth = d.rebirth or {}
		d.rebirth.revealed = value
		return "rebirth.revealed", nil
	end,
	-- Recall Sigil channel: heavy hits it holds through / glowing while channeling
	channel_grace_hits_add = function(d, s, value)
		if s.mode ~= "Recall" then
			return nil, "no recall channel"
		end
		d.graceHits = (d.graceHits or 0) + value
		return "graceHits", nil
	end,
	channel_reveal_flag = function(d, s, _value)
		if s.mode ~= "Recall" then
			return nil, "no recall channel"
		end
		d.channelReveal = true
		return "channelReveal", nil
	end,
}
MasteryRules.Modifiers = MODIFIERS

-- The 12 behavioral variants: real handler behaviour through optional
-- SpellDef fields (Config/Spells/Types: wakeOn, twin, arch, drift, orbit,
-- sweep, curve, chain.finalRange / finalScale, directScale). Numbers the
-- bible leaves open are [DEFAULT] (0.47 autonomous design).
type Variant = (d: any, s: any, base: number) -> string?

local VARIANTS: { [string]: Variant } = {
	-- Ember Wake: 25 % of the direct hit becomes a 2 s ember patch at the first
	-- valid impact (1 application per target per second, capped so the total
	-- never exceeds the base hit).
	["GDE.Mastery.Fireball.A"] = function(d, _s, base)
		d.directScale = (d.directScale or 1) * 0.75
		d.wake = { duration = 2, radius = 3, dps = base * 0.25 / 2, cap = base * 0.25 }
		d.wakeOn = "Hit"
		return nil
	end,
	-- Cinder Gate: two segments with a visible gap, total length -15 %, same
	-- duration, one touch tick per target per tick across both.
	["GDE.Mastery.FlameWall.A"] = function(d, s)
		d.length = s.length * 0.85 / 2
		d.twin = 3
		return nil
	end,
	-- Splinter Frost: terrain impact only leaves a small slowing frost patch;
	-- direct damage -20 %; no hard CC.
	["GDE.Mastery.FrostBolt.A"] = function(d)
		d.directScale = (d.directScale or 1) * 0.8
		d.wake = { duration = 2, radius = 3, statuses = { { id = "Slow", duration = 1, magnitude = 0.75 } } }
		d.wakeOn = "Terrain"
		return nil
	end,
	-- Twin Ramparts: two separated pieces, combined length 80 %.
	["GDE.Mastery.IceWall.A"] = function(d, s)
		d.length = s.length * 0.8 / 2
		d.twin = 3
		return nil
	end,
	-- Storm Relay: nearest unhit target at each jump (the chain rule); the
	-- final jump reaches 20 % further for 25 % less damage; never an ally or a
	-- target already hit.
	["GDE.Mastery.ChainLightning.A"] = function(d)
		if not d.chain then
			return "no chain"
		end
		d.chain.finalRange = d.chain.range * 1.2
		d.chain.finalScale = 0.75
		return nil
	end,
	-- Orbit Break: launched 30 degrees off its heading (alternating sides) and
	-- curved back by its own homing; homing -20 %, speed -15 %. Only with a
	-- target the normal homing cone found (no hidden acquisition).
	["GDE.Mastery.ArcaneMissile.A"] = function(d)
		if not positive(d.homing) then
			return "no homing"
		end
		d.homing *= 0.8
		d.speed *= 0.85
		d.curve = 30
		return nil
	end,
	-- Moving Mist: the veil drifts along the cast direction (2 studs/s, at most
	-- 10 studs); radius -20 %; vision blocking unchanged.
	["GDE.Mastery.MistVeil.A"] = function(d)
		d.radius *= 0.8
		d.drift = { speed = 2, max = 10 }
		return nil
	end,
	-- Fault Line: a narrow forward line of three sequential spikes; one hit per
	-- actor (perTargetCap = one spike), total damage -10 %.
	["GDE.Mastery.EarthSpike.A"] = function(d, s, base)
		local delay = s.delay or 0.5
		local damage = base * 0.9
		d.pattern = {
			{ at = delay, shape = "Line", offset = { 0, -6 }, width = 3, length = 4, damage = damage },
			{ at = delay + 0.3, shape = "Line", offset = { 0, -2 }, width = 3, length = 4, damage = damage },
			{ at = delay + 0.6, shape = "Line", offset = { 0, 2 }, width = 3, length = 4, damage = damage },
		}
		d.perTargetCap = damage
		return nil
	end,
	-- Bramble Arch: four segments on an arc with an open center, total length
	-- -20 %, same duration and collision rules.
	["GDE.Mastery.ThornBarrier.A"] = function(d, s)
		d.length = s.length * 0.8 / 4
		d.arch = { radius = 8, angles = { -48, -24, 24, 48 } }
		return nil
	end,
	-- Prism Sweep: the beam sweeps +-20 degrees around your manual aim every
	-- 2 s; damage per second -20 %; walls still stop it.
	["GDE.Mastery.RadiantBeam.A"] = function(d)
		d.damageScale = (d.damageScale or 1) * 0.8
		d.sweep = { angle = 20, period = 2 }
		return nil
	end,
	-- Pilgrim Light: the sanctuary moves slowly along your aim (2 studs/s, at
	-- most 8 studs); radius -20 %, duration -15 %.
	["GDE.Mastery.Sanctuary.A"] = function(d)
		d.radius *= 0.8
		d.duration *= 0.85
		d.drift = { speed = 2, max = 8 }
		return nil
	end,
	-- Orbit Well: targets are pulled onto a visible orbit (half the radius)
	-- instead of the center; pull strength -25 %.
	["GDE.Mastery.GravityWell.A"] = function(d, s)
		if not positive(d.pull) then
			return "no pull"
		end
		d.pull *= 0.75
		d.orbit = s.radius * 0.5
		return nil
	end,
}
MasteryRules.Variants = VARIANTS

-- What the choice does to its real spell, or why it is blocked.
-- Returns (applied list, nil) or (nil, reason).
local resolveCache: { [string]: { applied: { Applied }?, reason: string? } } = {}

local function build(choiceId: string, combatModel: boolean): (any?, { Applied }?, string?)
	local choice = Mastery047.ChoiceById[choiceId]
	local record = Mastery047.RecordOfChoice[choiceId]
	local spell = record and Spells[record.spell]
	if not choice or not record or not spell then
		return nil, nil, "unknown choice or spell"
	end
	local d = deepCopy(spell)
	local applied: { Applied } = {}
	local keys: { string } = {}
	for key in choice.modifiers do
		table.insert(keys, key)
	end
	table.sort(keys)
	for _, key in keys do
		local value = choice.modifiers[key]
		local modifier = MODIFIERS[key]
		if not modifier then
			return nil, nil, `{key}: unknown modifier`
		end
		local target, why = modifier(d, spell, value)
		if not target then
			return nil, nil, `{key}: {why}`
		end
		table.insert(applied, { key = key, value = value, target = target })
	end
	if choice.variant then
		local variant = VARIANTS[choiceId]
		if not variant then
			return nil, nil, "behavioral variant not built"
		end
		local why = variant(d, spell, MasteryRules.baseDamage(spell, combatModel))
		if why then
			return nil, nil, `variant: {why}`
		end
		table.insert(applied, { key = "behavioral_variant", value = 1, target = "handler" })
	end
	for _, field in { "manaScale", "cooldownScale", "windUpScale", "damageScale", "directScale" } do
		if d[field] then
			d[field] = math.clamp(d[field], MasteryRules.ScaleMin, MasteryRules.ScaleMax)
		end
	end
	d.masteryChoice = choiceId
	return d, applied, nil
end

function MasteryRules.resolve(choiceId: string): ({ Applied }?, string?)
	local cached = resolveCache[choiceId]
	if not cached then
		local _, applied, reason = build(choiceId, false)
		cached = { applied = applied, reason = reason }
		resolveCache[choiceId] = cached
	end
	return cached.applied, cached.reason
end

-- Is this choice live (resolvable on its real spell)? Watch choices too:
-- who may equip them and where they run is canEquip / the server resolver.
function MasteryRules.isLive(choiceId: string): boolean
	if not Mastery047.RecordOfChoice[choiceId] then
		return false
	end
	local applied = MasteryRules.resolve(choiceId)
	return applied ~= nil
end

-- Count reconciliation (FA-0.47-13): every bible choice ends as exactly one of
-- live (as authored), adapted (re-designed, Config/Mastery047 `adapted`) or
-- blocked (resolve gives the reason).
function MasteryRules.accounting(choiceId: string): "live" | "adapted" | "blocked"
	local choice = Mastery047.ChoiceById[choiceId]
	if not choice or not MasteryRules.isLive(choiceId) then
		return "blocked"
	end
	return if choice.adapted then "adapted" else "live"
end

-- The definition the pipeline runs for `spell` with `choiceId` equipped
-- (the base definition when the choice is unknown, blocked or not its own).
local effectiveCache: { [string]: any } = {}
function MasteryRules.effective(spell: any, choiceId: string?, combatModel: boolean): any
	if not choiceId or choiceId == "" then
		return spell
	end
	local record = Mastery047.RecordOfChoice[choiceId]
	if not record or record.spell ~= spell.id or not MasteryRules.isLive(choiceId) then
		return spell
	end
	local cacheKey = `{choiceId}|{combatModel}`
	local cached = effectiveCache[cacheKey]
	if not cached then
		local d = build(choiceId, combatModel)
		cached = table.freeze(d :: any)
		effectiveCache[cacheKey] = cached
	end
	return cached
end

-- Mana / cooldown multiplier of gear x mastery, under the same StatCaps floor
-- the gear stats have (Config/StatCaps manaCost / cooldown min).
function MasteryRules.costMultiplier(gear: number, scale: number?, stat: string): number
	local cap = StatCaps.Caps[stat]
	local floor = if cap and cap.min then cap.min else 0
	return math.max(floor, gear * (scale or 1))
end

---------------------------------------------------------------------------
-- Unlock and equip rules
---------------------------------------------------------------------------

export type EquipState = {
	flag: boolean, -- SpellMastery047
	safe: boolean, -- a safe preparation place (Tavern / Neighborhood) and not in a run
	rank: number, -- current mastery rank (1..6) of the choice's spell
	trialDone: boolean, -- MasteryTrial_<spell> unlock owned
	watchServed: boolean?, -- served the Watch (Watch reputation > 0): Watch choices only
}

-- ok, or the Strings key suffix of why not.
function MasteryRules.canEquip(choiceId: string, state: EquipState): (boolean, string?)
	if not state.flag then
		return false, "Off"
	end
	local record = Mastery047.RecordOfChoice[choiceId]
	if not record then
		return false, "Unknown"
	end
	-- OB-G-16: Watch choices only for someone who has served the Watch; they
	-- run only on police runs (the server resolver), never for anyone else
	if record.watch and not state.watchServed then
		return false, "Watch"
	end
	if not MasteryRules.isLive(choiceId) then
		return false, "Blocked"
	end
	if not state.safe then
		return false, "NotSafe"
	end
	if state.rank < record.minRank then
		return false, "Rank"
	end
	if not state.trialDone then
		return false, "Trial"
	end
	return true, nil
end

-- Clearing back to the base spell: only the safe-preparation rule applies.
function MasteryRules.canClear(state: EquipState): (boolean, string?)
	if not state.flag then
		return false, "Off"
	end
	if not state.safe then
		return false, "NotSafe"
	end
	return true, nil
end

-- Equipped choices -> the replicated attribute (sorted, comma list) and back.
function MasteryRules.encode(equipped: { [string]: string }): string
	local list: { string } = {}
	for _, choiceId in equipped do
		table.insert(list, choiceId)
	end
	table.sort(list)
	return table.concat(list, ",")
end

-- spellId -> choiceId (only known choices of their own spell).
function MasteryRules.decode(text: string?): { [string]: string }
	local result: { [string]: string } = {}
	if type(text) ~= "string" or text == "" then
		return result
	end
	for choiceId in string.gmatch(text, "[^,]+") do
		local record = Mastery047.RecordOfChoice[choiceId]
		if record then
			result[record.spell] = choiceId
		end
	end
	return result
end

---------------------------------------------------------------------------
-- Trials
---------------------------------------------------------------------------

export type TrialPlace = {
	region: string?, -- the run's region letter (H/S/M/A)
	position: Vector3?, -- where the effect landed (target) or the caster
	sites: boolean, -- the authored sites are built (Exploration047 + AuthoredWorld)
	site: { at: Vector3, size: Vector3, region: string }?, -- the record's site, if any
}

-- Does this meaningful use count toward the record's verified trial?
function MasteryRules.trialCounts(record: any, place: TrialPlace): boolean
	if record.site then
		local site = place.site
		if not place.sites or not site or not place.position or place.region ~= site.region then
			return false
		end
		local reach = math.max(site.size.X, site.size.Z) / 2 + MasteryRules.SiteMargin
		local offset = place.position - site.at
		return Vector3.new(offset.X, 0, offset.Z).Magnitude <= reach
	end
	return record.region ~= nil and place.region == record.region
end

return MasteryRules
