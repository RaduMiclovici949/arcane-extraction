--!strict
-- Saved player settings (0.46 WP16; FD42.42, FD42.43, IP.5, FDL.R12.8,
-- FDL.R12.55, QOL.42/45/47/48). The whitelist schema for
-- data.Settings.Prefs (owner: SettingsService, rules: Util/SettingsRules).
-- A key not listed here can't be saved. Values are [DEFAULT] choices.
--
-- kind:
--   bool   true / false
--   number min..max on `step`
--   enum   one of `options`
--   key    a KeyCode name from Settings.Keys (or "None"); two actions can't
--          share a key

export type Pref = {
	kind: "bool" | "number" | "enum" | "key",
	default: any,
	label: string,
	group: string,
	min: number?,
	max: number?,
	step: number?,
	options: { string }?,
	-- 0.48: a Config/Features flag; while it is off the pref is hidden from the
	-- Settings menu and its key never blocks another binding (SettingsRules.active)
	flag: string?,
	-- 0.48 Access: while this flag is on the pref is hidden and can't be set
	-- (its job moved elsewhere; the saved value is still read, never lost)
	supersededBy: string?,
}

local Access = require(script.Parent.Access)

local Settings = {}

-- Keys an action can be bound to. Movement (WASD, Space), the interact key
-- (E) and Roblox's own keys (Escape, Slash, Tab for the player list) are
-- never offered.
Settings.Keys = table.freeze({
	"None",
	"Q",
	"R",
	"T",
	"Y",
	"U",
	"I",
	"O",
	"P",
	"F",
	"G",
	"H",
	"J",
	"K",
	"L",
	"Z",
	"X",
	"C",
	"V",
	"B",
	"N",
	"M",
	"One",
	"Two",
	"Three",
	"Four",
	"Five",
	"Six",
	"Seven",
	"Eight",
	"Nine",
	"Zero",
	"LeftShift",
	"LeftControl",
	"LeftAlt",
	"CapsLock",
})

-- 0.48 Access: "Audio" (a group with no live pref is not shown, MenuTabs)
Settings.Groups =
	table.freeze({ "Accessibility", "Controls", "Camera", "HUD", "Notifications", "Touch", "Gameplay", "Audio" })

local prefs: { [string]: Pref } = {
	-- Accessibility
	ReducedMotion = { kind = "bool", default = false, label = "Reduced motion", group = "Accessibility" },
	TextScale = {
		kind = "number",
		default = 1,
		min = 0.8,
		max = 1.4,
		step = 0.1,
		label = "Text and UI scale",
		group = "Accessibility",
	},
	Colorblind = {
		kind = "enum",
		default = "Off",
		options = { "Off", "Deuteranopia", "Protanopia", "Tritanopia" },
		label = "Colorblind colors",
		group = "Accessibility",
	},
	Captions = { kind = "bool", default = false, label = "Sound captions", group = "Accessibility" },
	-- Controls (keyboard; gamepad bindings are fixed, see InputController)
	AimAssist = { kind = "bool", default = true, label = "Touch aim assist", group = "Controls" },
	Key_Cast = { kind = "key", default = "None", label = "Cast (extra key)", group = "Controls" },
	Key_Swap = { kind = "key", default = "Q", label = "Swap spell", group = "Controls" },
	Key_Slot1 = { kind = "key", default = "One", label = "Spell slot 1", group = "Controls" },
	Key_Slot2 = { kind = "key", default = "Two", label = "Spell slot 2", group = "Controls" },
	Key_Slot3 = { kind = "key", default = "Three", label = "Spell slot 3", group = "Controls" },
	Key_Slot4 = { kind = "key", default = "Four", label = "Spell slot 4", group = "Controls" },
	Key_Menu = { kind = "key", default = "N", label = "Open menu", group = "Controls" },
	Key_Map = { kind = "key", default = "M", label = "Open map", group = "Controls" },
	-- Camera (FDL R12.8: third person, optional over-the-shoulder offset)
	CameraDistance = {
		kind = "number",
		default = 14,
		min = 6,
		max = 30,
		step = 1,
		label = "Camera distance",
		group = "Camera",
	},
	ShoulderOffset = {
		kind = "number",
		default = 0,
		min = -3,
		max = 3,
		step = 0.5,
		label = "Over-the-shoulder offset",
		group = "Camera",
	},
	-- HUD elements (FD42.42.b)
	Hud_Hotbar = { kind = "bool", default = true, label = "Spell hotbar", group = "HUD" },
	Hud_Vitals = { kind = "bool", default = true, label = "Health and mana", group = "HUD" },
	Hud_Quests = { kind = "bool", default = true, label = "Quest tracker", group = "HUD" },
	Hud_Minimap = { kind = "bool", default = true, label = "Minimap", group = "HUD" },
	Hud_Compass = { kind = "bool", default = true, label = "Compass", group = "HUD" },
	Hud_DamageNumbers = { kind = "bool", default = true, label = "Damage numbers", group = "HUD" },
	-- 0.48 WP08 (Ui048, PX02-67 / 75): the minimal default HUD or the opt-in
	-- detailed one (level / XP line, the run bag list, event details).
	-- [DEFAULT] (0.48 autonomous design) Minimal.
	HudDetail = {
		kind = "enum",
		default = "Minimal",
		options = { "Minimal", "Detailed" },
		label = "HUD detail",
		group = "HUD",
		flag = "Ui048",
	},
	-- Notification categories (FD42.42.c, QOL.42)
	Notify_Rewards = { kind = "bool", default = true, label = "Rewards and progress", group = "Notifications" },
	Notify_Warnings = { kind = "bool", default = true, label = "Warnings and refusals", group = "Notifications" },
	Notify_Info = { kind = "bool", default = true, label = "General information", group = "Notifications" },
	Notify_Server = { kind = "bool", default = true, label = "Server-wide finds", group = "Notifications" },
	-- 0.47 C03 announcement privacy: how YOUR great finds are announced to
	-- others (Name = as before, Anonymous = "A wizard", Off = never) and
	-- whether your rarest certified find shows on your hub nameplate.
	-- [DEFAULT] (0.47 autonomous design)
	AnnounceFinds = {
		kind = "enum",
		default = "Name",
		options = { "Name", "Anonymous", "Off" },
		label = "Announce my great finds",
		group = "Notifications",
	},
	ShowRareFlex = { kind = "bool", default = true, label = "Show my rarest find", group = "Notifications" },
	-- Touch layout (FD42.43.b): button centres as screen fractions, size in px
	TouchCastX = {
		kind = "number",
		default = 0.86,
		min = 0.05,
		max = 0.95,
		step = 0.01,
		label = "Cast X",
		group = "Touch",
		supersededBy = "Access048", -- 0.48: Settings.Layout (Cast / Swap entries)
	},
	TouchCastY = {
		kind = "number",
		default = 0.7,
		min = 0.1,
		max = 0.95,
		step = 0.01,
		label = "Cast Y",
		group = "Touch",
		supersededBy = "Access048", -- 0.48: Settings.Layout (Cast / Swap entries)
	},
	TouchCastSize = {
		kind = "number",
		default = 90,
		min = 50,
		max = 140,
		step = 5,
		label = "Cast size",
		group = "Touch",
		supersededBy = "Access048", -- 0.48: Settings.Layout (Cast / Swap entries)
	},
	TouchSwapX = {
		kind = "number",
		default = 0.74,
		min = 0.05,
		max = 0.95,
		step = 0.01,
		label = "Swap X",
		group = "Touch",
		supersededBy = "Access048", -- 0.48: Settings.Layout (Cast / Swap entries)
	},
	TouchSwapY = {
		kind = "number",
		default = 0.8,
		min = 0.1,
		max = 0.95,
		step = 0.01,
		label = "Swap Y",
		group = "Touch",
		supersededBy = "Access048", -- 0.48: Settings.Layout (Cast / Swap entries)
	},
	TouchSwapSize = {
		kind = "number",
		default = 70,
		min = 50,
		max = 140,
		step = 5,
		label = "Swap size",
		group = "Touch",
		supersededBy = "Access048", -- 0.48: Settings.Layout (Cast / Swap entries)
	},
	-- Gameplay
	QuestWaypoints = { kind = "bool", default = false, label = "Quest waypoints", group = "Gameplay" },
	-- 0.48 Feedback (WP04, Feedback048): decorative effect amount (critical
	-- telegraphs and warnings are never reduced) and photosensitivity safe mode
	-- (at most one soft flash a second, never white). Config/Feedback.
	EffectIntensity = {
		kind = "enum",
		default = "Full",
		options = { "Full", "Reduced", "Minimal" },
		label = "Effect intensity",
		group = "Accessibility",
		flag = "Feedback048",
	},
	PhotosensitiveSafe = {
		kind = "bool",
		default = false,
		label = "Photosensitivity safe mode",
		group = "Accessibility",
		flag = "Feedback048",
	},
	-- 0.48 Loot (WP06, Loot048): how much a Trophy Gallery plaque tells
	-- visitors: Full (name, rarity, region, certificate) or NameOnly.
	-- [DEFAULT] (0.48 autonomous design) Full; never the stash or a location.
	MuseumPlaques = {
		kind = "enum",
		default = "Full",
		options = { "Full", "NameOnly" },
		label = "Trophy plaques",
		group = "Notifications",
		flag = "Loot048",
	},
	-- 0.48 Return (WP11, Return048, PX07-48): the welcome-back summary after
	-- time away. Full (adapted to the absence), Brief (pending claims and the
	-- goal only) or Off (no card). [DEFAULT] (0.48 autonomous design) Full.
	ReturnRecap = {
		kind = "enum",
		default = "Full",
		options = { "Full", "Brief", "Off" },
		label = "Welcome-back summary",
		group = "Notifications",
		flag = "Return048",
	},
	-- 0.48 Targeting (FA-0.48-02, ED-0.48-11). [DEFAULT] (0.48 autonomous design):
	-- Assisted on every device; strength scales the aim correction (PvP stays
	-- capped, Config/Targeting.PvpCap); Manual turns every assist off. Keys:
	-- lock / release and switch (mouse: middle click locks; gamepad L2 / R3).
	-- Sensitivities: camera (mouse look) and aim (while holding a beam or
	-- placing an area spell), independent of each other (PX06-16).
	TargetMode = {
		kind = "enum",
		default = "Assisted",
		options = { "Assisted", "LockOn", "Manual" },
		label = "Targeting mode",
		group = "Controls",
		flag = "Targeting048",
	},
	TargetStrength = {
		kind = "number",
		default = 1,
		min = 0,
		max = 1,
		step = 0.1,
		label = "Targeting assistance strength",
		group = "Controls",
		flag = "Targeting048",
	},
	Key_TargetLock = {
		kind = "key",
		default = "T",
		label = "Lock / release target",
		group = "Controls",
		flag = "Targeting048",
	},
	Key_TargetSwitch = {
		kind = "key",
		default = "R",
		label = "Switch target",
		group = "Controls",
		flag = "Targeting048",
	},
	TargetHighlight = {
		kind = "bool",
		default = true,
		label = "Target highlight",
		group = "Accessibility",
		flag = "Targeting048",
	},
	TargetGlyphs = {
		kind = "bool",
		default = true,
		label = "Target shape markers",
		group = "Accessibility",
		flag = "Targeting048",
	},
	CameraSensitivity = {
		kind = "number",
		default = 1,
		min = 0.2,
		max = 2,
		step = 0.1,
		label = "Camera sensitivity",
		group = "Camera",
		flag = "Targeting048",
	},
	AimSensitivity = {
		kind = "number",
		default = 1,
		min = 0.2,
		max = 2,
		step = 0.1,
		label = "Aim sensitivity (held and placed spells)",
		group = "Camera",
		flag = "Targeting048",
	},
	-- 0.48 Access (WP09, Access048; Config/Access, docs/audits/0.48/ACCESS.md).
	-- [DEFAULT] (0.48 autonomous design) values. The touch layout itself is
	-- Settings.Layout (Shared/Util/TouchLayoutRules); TouchHand mirrors it.
	TouchHand = {
		kind = "enum",
		default = "Right",
		options = { "Right", "Left" },
		label = "Touch controls hand",
		group = "Touch",
		flag = "Access048",
	},
	SprintMode = {
		kind = "enum",
		default = "Hold",
		options = { "Hold", "Toggle" },
		label = "Sprint input",
		group = "Controls",
		flag = "Access048",
	},
	Volume_Music = {
		kind = "number",
		default = 1,
		min = 0,
		max = 1,
		step = 0.1,
		label = "Music volume",
		group = "Audio",
		flag = "Access048",
	},
	Volume_Ambience = {
		kind = "number",
		default = 1,
		min = 0,
		max = 1,
		step = 0.1,
		label = "Ambience volume",
		group = "Audio",
		flag = "Access048",
	},
	Volume_Combat = {
		kind = "number",
		default = 1,
		min = 0,
		max = 1,
		step = 0.1,
		label = "Combat volume",
		group = "Audio",
		flag = "Access048",
	},
	Volume_UI = {
		kind = "number",
		default = 1,
		min = 0,
		max = 1,
		step = 0.1,
		label = "Interface volume",
		group = "Audio",
		flag = "Access048",
	},
	HighContrast = {
		kind = "bool",
		default = false,
		label = "High contrast text and panels",
		group = "Accessibility",
		flag = "Access048",
	},
	ReadingPace = {
		kind = "enum",
		default = "Standard",
		options = { "Standard", "Relaxed", "Extended" },
		label = "Reading time for timed text",
		group = "Accessibility",
		flag = "Access048",
	},
	DeviceTextSize = {
		kind = "bool",
		default = true,
		label = "Follow the device text size",
		group = "Accessibility",
		flag = "Access048",
	},
	AutoEffects = {
		kind = "bool",
		default = true,
		label = "Adapt effects to this device",
		group = "Accessibility",
		flag = "Access048",
	},
	QuickSlot1 = {
		kind = "enum",
		default = "Heal",
		options = Access.QuickEffects,
		label = "Item quick slot 1",
		group = "Gameplay",
		flag = "Access048",
	},
	QuickSlot2 = {
		kind = "enum",
		default = "Plate",
		options = Access.QuickEffects,
		label = "Item quick slot 2",
		group = "Gameplay",
		flag = "Access048",
	},
	QuickSlot3 = {
		kind = "enum",
		default = "Mana",
		options = Access.QuickEffects,
		label = "Item quick slot 3",
		group = "Gameplay",
		flag = "Access048",
	},
	QuickSlot4 = {
		kind = "enum",
		default = "Haste",
		options = Access.QuickEffects,
		label = "Item quick slot 4",
		group = "Gameplay",
		flag = "Access048",
	},
	Key_Quick1 = { kind = "key", default = "F", label = "Item quick slot 1", group = "Controls", flag = "Access048" },
	Key_Quick2 = { kind = "key", default = "G", label = "Item quick slot 2", group = "Controls", flag = "Access048" },
	Key_Quick3 = {
		kind = "key",
		default = "None",
		label = "Item quick slot 3",
		group = "Controls",
		flag = "Access048",
	},
	Key_Quick4 = {
		kind = "key",
		default = "None",
		label = "Item quick slot 4",
		group = "Controls",
		flag = "Access048",
	},
}
for _, pref in prefs do
	if pref.options and not table.isfrozen(pref.options) then
		table.freeze(pref.options)
	end
	table.freeze(pref)
end
Settings.Prefs = table.freeze(prefs)

-- Structured prefs (own remotes, own rules in Util/SettingsRules)
Settings.MaxPins = 3 -- tracked quests (FD42.21.b)
Settings.MaxMarkers = 5 -- personal map markers per map (FD42.39.a)
Settings.MarkerRange = 5000 -- |x|, |z| limit in studs
Settings.MaxIdLength = 40

-- Server Notify kind -> notification category pref (QOL.42)
Settings.NotifyCategory = table.freeze({
	good = "Notify_Rewards",
	bad = "Notify_Warnings",
	info = "Notify_Info",
	legendary = "Notify_Server",
})

return table.freeze(Settings)
