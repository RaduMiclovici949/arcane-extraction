--!strict
-- Saved settings rules (0.46 WP16). Pure: SettingsService (server) and
-- SettingsController (client) share them; Lune tests pin them.
--   validate(key, value, prefs) -> ok, normalized  (Config/Settings schema)
--   resolve(prefs)  -> every pref with stored valid values over defaults
--   pin / addMarker / removeMarker   structured prefs (quest pins, map markers)
--   palette(mode)   colorblind-safe state + rarity colors (FDL R12.55)
--   allowed(prefs, notifyKind) -> show this notification? (QOL.42)
--   0.48 Access (contract C-OWN): validateLayout(layout) -> ok, normalized
--   (a request: all entries valid or refused) and layoutOf(settings) -> the
--   saved Settings.Layout cleaned (a bad entry falls back to its default).

local Settings = require(script.Parent.Parent.Config.Settings)
local FeatureFlags = require(script.Parent.FeatureFlags)
local TouchLayoutRules = require(script.Parent.TouchLayoutRules)

local SettingsRules = {}

-- 0.48: is this pref live? A pref with a `flag` is shown and may claim a key
-- only while that flag is on (flag off = exactly the old settings).
-- 0.48 Access: a pref `supersededBy` a flag is hidden (and can't be set)
-- while that flag is on; its saved value stays readable.
function SettingsRules.active(pref: Settings.Pref): boolean
	if pref.supersededBy ~= nil and FeatureFlags.isEnabled(pref.supersededBy) then
		return false
	end
	return pref.flag == nil or FeatureFlags.isEnabled(pref.flag)
end

local keySet: { [string]: boolean } = {}
for _, name in Settings.Keys do
	keySet[name] = true
end

local function snap(value: number, pref: Settings.Pref): number
	local step = pref.step or 1
	local min = pref.min or 0
	return math.floor((value - min) / step + 0.5) * step + min
end

-- Is `value` a valid setting for `key`? Returns the stored (normalized) value.
-- `prefs` (the player's current stored prefs) is needed for key conflicts.
function SettingsRules.validate(key: unknown, value: unknown, prefs: { [string]: any }?): (boolean, any)
	if type(key) ~= "string" then
		return false, nil
	end
	local pref = Settings.Prefs[key]
	if not pref then
		return false, nil
	end
	if pref.kind == "bool" then
		return type(value) == "boolean", value
	elseif pref.kind == "number" then
		if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
			return false, nil
		end
		local min, max = pref.min :: number, pref.max :: number
		if value < min - 1e-9 or value > max + 1e-9 then
			return false, nil
		end
		local stepped = math.clamp(snap(value, pref), min, max)
		return true, math.floor(stepped * 1000 + 0.5) / 1000
	elseif pref.kind == "enum" then
		return type(value) == "string" and table.find(pref.options :: { string }, value) ~= nil, value
	elseif pref.kind == "key" then
		if type(value) ~= "string" or not keySet[value] then
			return false, nil
		end
		if value ~= "None" then
			local current = SettingsRules.resolve(prefs or {})
			for other, otherPref in Settings.Prefs do
				if
					other ~= key
					and otherPref.kind == "key"
					and SettingsRules.active(otherPref)
					and current[other] == value
				then
					return false, nil -- already bound to another action
				end
			end
		end
		return true, value
	end
	return false, nil
end

-- Every pref: the stored value when it is still valid, else the default.
-- Structured prefs (Pins, Markers) are copied through `pinsOf` / `markersOf`.
function SettingsRules.resolve(stored: { [string]: any }): { [string]: any }
	local out: { [string]: any } = {}
	for key, pref in Settings.Prefs do
		local value = stored[key]
		local ok = false
		if value ~= nil then
			if pref.kind == "key" then
				ok = type(value) == "string" and keySet[value] == true
			else
				local valid, normalized = SettingsRules.validate(key, value, nil)
				ok = valid
				value = normalized
			end
		end
		out[key] = if ok then value else pref.default
	end
	-- two stored actions on one key (old save, schema change): the later
	-- one in name order falls back to its default or None (0.48: live prefs
	-- first, so a flagged pref never takes a key from a live binding)
	local used: { [string]: string } = {}
	local names: { string } = {}
	for key, pref in Settings.Prefs do
		if pref.kind == "key" then
			table.insert(names, key)
		end
	end
	table.sort(names, function(a, b)
		local liveA, liveB = SettingsRules.active(Settings.Prefs[a]), SettingsRules.active(Settings.Prefs[b])
		if liveA ~= liveB then
			return liveA
		end
		return a < b
	end)
	for _, key in names do
		local value = out[key]
		if value ~= "None" then
			if used[value] then
				out[key] = "None"
			else
				used[value] = key
			end
		end
	end
	return out
end

-- 0.48 Access: a whole touch layout from RequestTouchLayout. Every entry is
-- a known control with finite X / Y in 0..1 and S in the size range, or the
-- request is refused and the saved layout stays as it was.
function SettingsRules.validateLayout(layout: unknown): (boolean, TouchLayoutRules.Layout?)
	return TouchLayoutRules.validate(layout)
end

-- 0.48 Access: the saved Settings.Layout, cleaned (never trusted as stored).
function SettingsRules.layoutOf(settings: unknown): TouchLayoutRules.Layout
	if type(settings) ~= "table" then
		return {}
	end
	return TouchLayoutRules.clean((settings :: any).Layout)
end

-- Quest pins (FD42.21.b): pinned ids in pin order, at most MaxPins.
function SettingsRules.pin(pins: { string }, questId: unknown, on: unknown): (boolean, { string })
	if type(questId) ~= "string" or #questId == 0 or #questId > Settings.MaxIdLength or type(on) ~= "boolean" then
		return false, pins
	end
	local out = table.clone(pins)
	local at = table.find(out, questId)
	if on then
		if at then
			return true, out
		end
		if #out >= Settings.MaxPins then
			return false, pins
		end
		table.insert(out, questId)
	elseif at then
		table.remove(out, at)
	end
	return true, out
end

export type Marker = { x: number, z: number }

local function finite(n: unknown): boolean
	return type(n) == "number" and n == n and math.abs(n) <= Settings.MarkerRange
end

-- Personal map markers (FD42.39.a), per map.
function SettingsRules.addMarker(markers: { Marker }, x: unknown, z: unknown): (boolean, { Marker })
	if not finite(x) or not finite(z) or #markers >= Settings.MaxMarkers then
		return false, markers
	end
	local out = table.clone(markers)
	table.insert(out, { x = math.floor((x :: number) + 0.5), z = math.floor((z :: number) + 0.5) })
	return true, out
end

function SettingsRules.removeMarker(markers: { Marker }, index: unknown): (boolean, { Marker })
	if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > #markers then
		return false, markers
	end
	local out = table.clone(markers)
	table.remove(out, index)
	return true, out
end

-- Stored pins / markers, cleaned (a corrupt entry is dropped, never trusted).
function SettingsRules.pinsOf(stored: { [string]: any }): { string }
	local out: { string } = {}
	for _, id in (if type(stored.Pins) == "table" then stored.Pins else {}) do
		if type(id) == "string" and #id <= Settings.MaxIdLength and #out < Settings.MaxPins then
			table.insert(out, id)
		end
	end
	return out
end

function SettingsRules.markersOf(stored: { [string]: any }, mapId: string): { Marker }
	local out: { Marker } = {}
	local all = if type(stored.Markers) == "table" then stored.Markers else {}
	for _, marker in (if type(all[mapId]) == "table" then all[mapId] else {}) do
		if type(marker) == "table" and finite(marker.x) and finite(marker.z) and #out < Settings.MaxMarkers then
			table.insert(out, { x = marker.x, z = marker.z })
		end
	end
	return out
end

-- Should a Notify of `kind` be shown with these (resolved) prefs?
function SettingsRules.allowed(resolved: { [string]: any }, kind: string?): boolean
	local key = Settings.NotifyCategory[kind or "info"] or "Notify_Info"
	return resolved[key] ~= false
end

-- Colorblind-safe colors (Okabe-Ito based). Off = nil (use the normal look).
export type Palette = {
	Ghost: Color3,
	Red: Color3,
	Good: Color3,
	Bad: Color3,
	Rarity: { [string]: Color3 },
}

local RGB = Color3.fromRGB
local PALETTES: { [string]: Palette } = {
	RedGreen = {
		Ghost = RGB(86, 180, 233),
		Red = RGB(230, 159, 0),
		Good = RGB(0, 114, 178),
		Bad = RGB(213, 94, 0),
		Rarity = {
			Common = RGB(200, 200, 200),
			Uncommon = RGB(86, 180, 233),
			Rare = RGB(0, 114, 178),
			Epic = RGB(204, 121, 167),
			Legendary = RGB(230, 159, 0),
			Mythical = RGB(240, 228, 66),
			Divine = RGB(255, 255, 255),
		},
	},
	BlueYellow = {
		Ghost = RGB(200, 200, 200),
		Red = RGB(213, 94, 0),
		Good = RGB(0, 158, 115),
		Bad = RGB(213, 94, 0),
		Rarity = {
			Common = RGB(200, 200, 200),
			Uncommon = RGB(0, 158, 115),
			Rare = RGB(0, 90, 160),
			Epic = RGB(204, 121, 167),
			Legendary = RGB(213, 94, 0),
			Mythical = RGB(120, 40, 120),
			Divine = RGB(255, 255, 255),
		},
	},
}

function SettingsRules.palette(mode: unknown): Palette?
	if mode == "Deuteranopia" or mode == "Protanopia" then
		return PALETTES.RedGreen
	elseif mode == "Tritanopia" then
		return PALETTES.BlueYellow
	end
	return nil
end

return table.freeze(SettingsRules)
