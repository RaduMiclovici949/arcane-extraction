--!strict
-- 0.47 E closure OB-E-26 (FA-0.47-06 PvP counterplay): pure telegraph rules
-- of the boss piece traits, shared by the server (BossGearService decides
-- WHEN a fact is sent) and the client (BossTelegraphController reads it).
-- Styles are data in Config/BossTelegraph047.
--
--   style(traitId)            the cue style (a Witnessed variant -> its base)
--   primed(traitId, v, max)   is this gauge value primed (about to fire)?
--   gaugeText(traitId, v, max) the HUD gauge text (Config/Strings)
--   gaugesShown(prefs)        OB-E-27: show the gauge pills (HUD setting)?
--   draws(style, phase, own, prefs)  OB-E-27: the draw kinds one fact shows
--                             under the player's effects setting
--   read(data)                client: a "BossTraitCue" payload type-checked
--                             and clamped to display bounds, or nil
-- The client never decides an effect: it only draws facts the server sent.

local Config = script.Parent.Parent.Config
local BossGear = require(Config.BossGear047)
local Telegraph = require(Config.BossTelegraph047)
local Text = require(script.Parent.Text)

export type Fact = {
	trait: string,
	phase: "fire" | "prime",
	source: Instance?,
	at: Vector3,
	from: Vector3?,
	to: Vector3?,
	target: Instance?,
	radius: number?,
	duration: number?,
	count: number?,
}

local BossTelegraph = {}

-- The base trait id of a trait (Witnessed variants share their base's cue).
function BossTelegraph.baseId(traitId: string): string?
	local def = BossGear.Traits[traitId]
	if not def then
		return nil
	end
	return def.base or def.id
end

function BossTelegraph.style(traitId: string): Telegraph.Style?
	local base = BossTelegraph.baseId(traitId)
	return if base then Telegraph.Styles[base] else nil
end

-- A gauge is primed when the trait's next hit / proc fires (or, for a
-- ready / armed gauge of max 1, while it is ready).
function BossTelegraph.primed(traitId: string, value: number?, max: number?): boolean
	local style = BossTelegraph.style(traitId)
	local gauge = style and style.gauge
	if not gauge or type(value) ~= "number" or type(max) ~= "number" or max <= 0 then
		return false
	end
	if gauge.primeAt == "last" and max > 1 then
		return value >= max - 1
	end
	return value >= max
end

-- The local player's HUD gauge text for one trait.
function BossTelegraph.gaugeText(traitId: string, value: number, max: number): string
	local def = BossGear.Traits[traitId]
	local name = if def then def.displayName else traitId
	if max <= 1 then
		local on = def and def.trigger.on
		if value >= 1 then
			return Text.format(if on == "burstTaken" then "Ui.BossTelegraph.Active" else "Ui.BossTelegraph.Ready", {
				trait = name,
			})
		end
		if on == "lethal" then
			return Text.format("Ui.BossTelegraph.Spent", { trait = name })
		end
		return Text.format(if on == "burstTaken" then "Ui.BossTelegraph.Idle" else "Ui.BossTelegraph.Recharging", {
			trait = name,
		})
	end
	return Text.format(
		if BossTelegraph.primed(traitId, value, max) then "Ui.BossTelegraph.Primed" else "Ui.BossTelegraph.Gauge",
		{ trait = name, value = value, max = max }
	)
end

local function finite(n: any, low: number, high: number): number?
	if type(n) ~= "number" or n ~= n or n == math.huge or n == -math.huge then
		return nil
	end
	return math.clamp(n, low, high)
end

local function vector(v: any): Vector3?
	if typeof(v) ~= "Vector3" then
		return nil
	end
	local x, y, z = v.X, v.Y, v.Z
	if x ~= x or y ~= y or z ~= z or math.abs(x) > 1e6 or math.abs(y) > 1e6 or math.abs(z) > 1e6 then
		return nil
	end
	return v
end

-- OB-E-27: the player's saved settings (SettingsRules.resolve output).
-- The gauge pills sit on the hotbar, so they follow the "Spell hotbar" HUD
-- toggle (Hud_Hotbar), as the hotbar itself does in HudController.
function BossTelegraph.gaugesShown(prefs: { [string]: any }): boolean
	return prefs.Hud_Hotbar ~= false
end

-- Static draws (a billboard glyph, no motion) kept in the reduced mode.
local STATIC = table.freeze({ mark = true, weights = true })

-- OB-E-27: the draw kinds one fact shows under the player's settings.
-- Normal: the style's full cue. "Reduced motion" (the only effects setting)
-- [DEFAULT] (0.47 autonomous design): your own cues draw nothing (your gauge
-- pill already shows them); an opponent's cue collapses to its static glyph
-- mark (the style's mark / weights, else one mark), so the counterplay
-- information stays readable without moving or flashing effects.
function BossTelegraph.draws(style: Telegraph.Style, phase: string, own: boolean, prefs: { [string]: any }): { string }
	local full: { string } = (if phase == "prime" then style.prime else style.draw) or {}
	if prefs.ReducedMotion ~= true then
		return full
	end
	if own then
		return {}
	end
	local out: { string } = {}
	for _, kind in full do
		if STATIC[kind] then
			table.insert(out, kind)
		end
	end
	if #out == 0 then
		table.insert(out, "mark")
	end
	return out
end

-- Client: a server fact, checked and clamped (display only), or nil.
function BossTelegraph.read(data: any): Fact?
	if type(data) ~= "table" or type(data.trait) ~= "string" then
		return nil
	end
	if not BossTelegraph.style(data.trait) then
		return nil
	end
	local at = vector(data.at)
	if not at or (data.phase ~= "fire" and data.phase ~= "prime") then
		return nil
	end
	local count = finite(data.count, 0, Telegraph.MaxCount)
	return {
		trait = data.trait,
		phase = data.phase,
		source = if typeof(data.source) == "Instance" then data.source else nil,
		at = at,
		from = vector(data.from),
		to = vector(data.to),
		target = if typeof(data.target) == "Instance" then data.target else nil,
		radius = finite(data.radius, 0.5, Telegraph.MaxRadius),
		duration = finite(data.duration, 0.1, Telegraph.MaxDuration),
		count = if count then math.floor(count) else nil,
	}
end

return table.freeze(BossTelegraph)
