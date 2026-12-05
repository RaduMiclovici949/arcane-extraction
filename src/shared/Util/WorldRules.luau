--!strict
-- 0.48 WP05 magical-world presentation rules (pure, unit-tested; World048).
-- The client controllers (WorldReactionController, WorldAmbienceController)
-- ask these before drawing anything; nothing here touches game state.
--   * place: which region / Tavern / neighborhood the client is in.
--   * reactions: which decorations a spell's element wakes, per-decoration
--     cooldown and a cap on decorations reacting at once.
--   * ambient beats: one foreground beat at a time, BeatGap apart, none in
--     combat, none at Minimal effects (PX05-38 / 40: no compulsory or
--     constant interruptions).
--   * vignettes: first local visit, then MomentCooldown (bible initial tuning).
--   * rare spectacle: deterministic per world day and place, no reward, no
--     announcement, no "last chance" (PX03-087, no FOMO).
--   * underground identity and viewpoints from the layout data.

local Shared = script.Parent.Parent
local World048 = require(Shared.Config.World048)
local World = require(Shared.Config.World)
local Maps = require(Shared.Config.Maps)
local Regions = require(Shared.Config.Regions)

local WorldRules = {}

local Caps = World048.Caps

export type Fx = { scale: number, motion: boolean }
export type Beats = { last: number?, moments: { [string]: number } }
export type Reacting = { active: number, at: { [string]: number } }

-- "T" (Tavern), a region id (H / S / M / A) or a neighborhood hub id.
function WorldRules.placeKey(kind: string, mapId: string?, hubId: string?): string?
	if kind == "Tavern" then
		return "T"
	elseif kind == "Neighborhood" then
		return hubId or "H.HOME"
	elseif kind == "Map" then
		local region = Regions.ByMapId[mapId or Maps.Order[1]]
		return if region then region.id else nil
	end
	return nil
end

-- The Config/Layouts name of a map place (nil = a generated region).
function WorldRules.layoutOf(mapId: string?): string?
	local map = Maps.ById[mapId or Maps.Order[1]]
	return if map then map.layout else nil
end

function WorldRules.reactsTo(react: string, element: string?): boolean
	local def = World048.Reactions[react]
	return def ~= nil and element ~= nil and table.find(def.elements, element) ~= nil
end

-- May this decoration react now? Applies the cooldown and the concurrent cap.
function WorldRules.canReact(state: Reacting, key: string, now: number): boolean
	local last = state.at[key]
	if last and now - last < Caps.PropCooldown then
		return false
	end
	return state.active < Caps.MaxReactions
end

function WorldRules.newReacting(): Reacting
	return { active = 0, at = {} }
end

function WorldRules.newBeats(): Beats
	return { moments = {} }
end

-- Recent damage or an own cast within CombatQuiet = combat.
function WorldRules.inCombat(lastHurt: number?, lastCast: number?, now: number): boolean
	local quiet = Caps.CombatQuiet
	return (lastHurt ~= nil and now - lastHurt < quiet) or (lastCast ~= nil and now - lastCast < quiet)
end

-- May an ambient beat (vignette, phenomenon, wildlife, mystery cue, rare
-- spectacle) start now?
function WorldRules.canBeat(beats: Beats, now: number, combat: boolean, fx: Fx): boolean
	if combat or fx.scale <= 0 then
		return false
	end
	return beats.last == nil or now - beats.last >= Caps.BeatGap
end

function WorldRules.beat(beats: Beats, now: number)
	beats.last = now
end

-- A vignette plays on the first local visit, then at most every MomentCooldown.
function WorldRules.momentReady(beats: Beats, id: string, now: number, nightOnly: boolean, isNight: boolean): boolean
	if nightOnly and not isNight then
		return false
	end
	local last = beats.moments[id]
	return last == nil or now - last >= Caps.MomentCooldown
end

function WorldRules.markMoment(beats: Beats, id: string, now: number)
	beats.moments[id] = now
	beats.last = now
end

-- How a prop moves: under Reduced motion only a still glow.
function WorldRules.motion(motion: string, fx: Fx): string
	return if fx.motion then motion else "Glow"
end

-- Night by the local clock hour (Lighting.ClockTime, set by WorldService).
function WorldRules.isNightHour(hour: number): boolean
	return hour >= 18 or hour < 6
end

function WorldRules.dayIndex(now: number): number
	return math.floor(now / ((World.DayMinutes + World.NightMinutes) * 60))
end

local function hash(text: string): number
	local h = 7
	for i = 1, #text do
		h = (h * 131 + string.byte(text, i)) % 1000003
	end
	return h
end

-- The rare spectacle of this world night here, if any (deterministic, so
-- every client in the place sees the same sky).
function WorldRules.rare(day: number, place: string): any
	local h = hash(`{place}:{day}`)
	if h % Caps.RareOneIn ~= 0 then
		return nil
	end
	return World048.Rare[(math.floor(h / Caps.RareOneIn)) % #World048.Rare + 1]
end

-- The underground building (Config/Layouts shape "underground") around a
-- point, by building type.
function WorldRules.underground(layout: any, at: Vector3): string?
	for _, b in layout.buildings or {} do
		if b.shape == "underground" then
			local half = b.size / 2
			local floor = b.at.Y
			if
				math.abs(at.X - b.at.X) <= half.X
				and math.abs(at.Z - b.at.Z) <= half.Z
				and at.Y >= floor - 2
				and at.Y <= floor + b.size.Y
			then
				return b.type
			end
		end
	end
	return nil
end

-- The viewpoint the player stands on, if any.
function WorldRules.viewpoint(layoutName: string?, at: Vector3): string?
	for _, v in World048.Viewpoints do
		if v.layout == layoutName and at.Y >= v.y then
			local flat = Vector3.new(at.X - v.at.X, 0, at.Z - v.at.Z)
			if flat.Magnitude <= v.radius then
				return v.id
			end
		end
	end
	return nil
end

-- Decorations a spell's end point (or burst of `radius`) wakes.
export type Decor = { key: string, react: string, at: Vector3 }
function WorldRules.targets(decor: { Decor }, element: string?, point: Vector3, radius: number?): { Decor }
	local out: { Decor } = {}
	local reach = Caps.ReactRadius + (radius or 0)
	for _, d in decor do
		if WorldRules.reactsTo(d.react, element) and (d.at - point).Magnitude <= reach then
			table.insert(out, d)
		end
	end
	return out
end

return table.freeze(WorldRules)
