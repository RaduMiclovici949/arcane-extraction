--!strict
-- 0.48 WP09 accessibility rules (flag Access048). Pure: the client
-- controllers and tests/Access048 share them. Data: Config/Access,
-- Config/TouchLayout, Config/InputActions.
--
--   sprint(mode, sprinting, state)   hold / toggle sprint -> next state + move mode
--   contextVisible(action, context)  ground / flight action sets (PX06-18)
--   inputKind(lastInputType, touch)  "Touch" | "Gamepad" | "KeyboardMouse" (PX06-62)
--   deviceCategory(view, touch, tenFoot)  "Phone" | "Tablet" | "Desktop" | "Console"
--   audioGroup(slot) / volume(prefs, group)  separate volume groups (PX06-49)
--   textScale(pref, platform)         platform text preference floor (PX06-43)
--   readSeconds(base, text, pace)     player reading pace (PX06-55)
--   effectPrefs(prefs, quality, on)   low-end step-down (PX06-65)
--   confirmTap(state, key, now)       two-tap confirmation (PX06-36)
--   glossary(strings)                 terminology deviations (PX06-52)
--   quickEffect(prefs, slot)          the consumable effect of an item quick slot

local Access = require(script.Parent.Parent.Config.Access)
local TouchLayout = require(script.Parent.Parent.Config.TouchLayout)

local AccessRules = {}

export type MoveMode = "Sprint" | "Walk"

-- Sprint input (PX06-17). Same mechanics either way: only when "Sprint" /
-- "Walk" is requested changes. `state` is the input state name ("Begin",
-- "End", "Cancel"). Cancel (focus lost, action unbound) always stops a
-- sprint, so a toggle never sticks after an interruption (PX06-67).
-- Returns the new sprinting flag and the move mode to request (nil = none).
function AccessRules.sprint(mode: unknown, sprinting: boolean, state: string): (boolean, MoveMode?)
	if state == "Cancel" then
		return false, if sprinting then "Walk" else nil
	end
	if mode == "Toggle" then
		if state == "Begin" then
			return not sprinting, if sprinting then "Walk" else "Sprint"
		end
		return sprinting, nil
	end
	if state == "Begin" then
		return true, "Sprint"
	elseif state == "End" then
		return false, "Walk"
	end
	return sprinting, nil
end

-- Is a bar action shown in this context? (Ground / Flight; unknown = shown)
function AccessRules.contextVisible(action: string, context: string?): boolean
	local set = TouchLayout.Contexts[context or "Ground"]
	if not set then
		return true
	end
	return table.find(set.hide, action) == nil
end

-- The input family from UserInputService:GetLastInputType().Name.
function AccessRules.inputKind(lastInputType: string?, touchEnabled: boolean): string
	local name = lastInputType or ""
	if string.sub(name, 1, 7) == "Gamepad" then
		return "Gamepad"
	elseif name == "Touch" then
		return "Touch"
	elseif name == "Keyboard" or string.sub(name, 1, 5) == "Mouse" or name == "TextInput" then
		return "KeyboardMouse"
	end
	return if touchEnabled then "Touch" else "KeyboardMouse"
end

-- Coarse device category for the friction hook (no model, no id, no OS).
function AccessRules.deviceCategory(view: { w: number, h: number }, touch: boolean, tenFoot: boolean): string
	if tenFoot then
		return "Console"
	elseif touch then
		return if math.min(view.w, view.h) <= Access.PhoneMaxAxis then "Phone" else "Tablet"
	end
	return "Desktop"
end

-- The volume group of a Config/Feedback.Sounds slot ("Tell.Heavy" -> Combat).
function AccessRules.audioGroup(slot: string?): string
	local prefix = string.match(slot or "", "^([%a]+)") or ""
	return Access.SlotGroups[prefix] or "UI"
end

-- Volume 0..1 for a group from resolved prefs (missing / bad = 1).
function AccessRules.volume(prefs: { [string]: any }, group: string): number
	local value = prefs[`Volume_{group}`]
	if type(value) ~= "number" or value ~= value then
		return 1
	end
	return math.clamp(value, 0, 1)
end

-- UI scale: the player's setting, raised to the platform's preferred text
-- size when that is larger (a smaller platform size never shrinks it).
function AccessRules.textScale(pref: unknown, platform: string?): number
	local own = if type(pref) == "number" and pref == pref then pref else 1
	local floor = Access.PlatformTextScale[platform or "Medium"] or 1
	return math.max(own, floor)
end

-- How long timed text stays: the base time, at least the reading time of
-- its words, times the reading pace.
function AccessRules.readSeconds(base: number, text: string?, pace: unknown): number
	local words = 0
	for _ in string.gmatch(text or "", "%S+") do
		words += 1
	end
	local seconds = math.max(base, Access.ReadMinSeconds, words * Access.ReadSecondsPerWord)
	local factor = Access.ReadingPace[pace :: any] or 1
	return seconds * factor
end

-- Effect prefs as the device should use them: with "Adapt effects" on and a
-- low graphics quality, decorative intensity steps down one level. Critical
-- cues are unaffected (FeedbackRules never reduces them). Flag off = prefs.
function AccessRules.effectPrefs(prefs: { [string]: any }, quality: number?, on: boolean): { [string]: any }
	if not on or prefs.AutoEffects == false or type(quality) ~= "number" or quality > Access.LowEndQuality then
		return prefs
	end
	if quality <= 0 then
		return prefs -- 0 = Automatic (Roblox picks): no step-down
	end
	local steps = Access.EffectSteps
	local at = table.find(steps, prefs.EffectIntensity) or 1
	local out = table.clone(prefs)
	out.EffectIntensity = steps[math.min(#steps, at + 1)]
	return out
end

export type Confirm = { key: string?, until_: number }

function AccessRules.newConfirm(): Confirm
	return { key = nil, until_ = 0 }
end

-- A consequential tap: the first tap arms (returns false), a second tap on
-- the same thing within the window confirms (true). Another key re-arms.
function AccessRules.confirmTap(state: Confirm, key: string, now: number): boolean
	if state.key == key and now <= state.until_ then
		state.key, state.until_ = nil, 0
		return true
	end
	state.key, state.until_ = key, now + Access.ConfirmWindow
	return false
end

function AccessRules.armed(state: Confirm, key: string, now: number): boolean
	return state.key == key and now <= state.until_
end

-- The consumable effect in item quick slot `slot` (1..4), or nil if empty.
function AccessRules.quickEffect(prefs: { [string]: any }, slot: number): string?
	local value = prefs[`QuickSlot{slot}`]
	if type(value) ~= "string" or value == "None" or table.find(Access.QuickEffects, value) == nil then
		return nil
	end
	return value
end

local function lowerWords(text: string): string
	local cleaned = string.gsub(text, "[^%w]+", " ")
	return " " .. string.lower(cleaned) .. " "
end

-- Terminology deviations: "key: avoid -> term" for every player string that
-- uses an avoided word outside its glossary entry's known list.
function AccessRules.glossary(strings: { [string]: string }): { string }
	local out: { string } = {}
	local keys: { string } = {}
	for key in strings do
		table.insert(keys, key)
	end
	table.sort(keys)
	for _, entry in Access.Glossary do
		for _, key in keys do
			if table.find(entry.known, key) == nil then
				local text = lowerWords(strings[key])
				for _, word in entry.avoid do
					if string.find(text, " " .. string.lower(word) .. " ", 1, true) then
						table.insert(out, `{key}: {word} -> {entry.term}`)
					end
				end
			end
		end
	end
	return out
end

return table.freeze(AccessRules)
