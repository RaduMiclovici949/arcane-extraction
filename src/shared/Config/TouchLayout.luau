--!strict
-- 0.48 WP09 touch layout (flag Access048; PX06-11..15, 20, 63). Data only:
-- the rules are in Shared/Util/TouchLayout (pure) and the validation of the
-- saved `Settings.Layout[controlId] = { X, Y, S }` in Shared/Util/SettingsRules
-- (owner SettingsService, contract C-OWN).
--
-- Coordinates: a saved X / Y is the control's CENTRE as a fraction of the
-- safe area (every Ui.screen uses DeviceSafeInsets, so the safe area is the
-- ScreenGui's AbsoluteSize). S multiplies the control's base size. Saved
-- entries are always in RIGHT-HANDED form: the left-handed preset mirrors
-- them (and the defaults) at display time, so switching hands never loses a
-- custom placement.
--
-- A default is placed from a screen anchor: centre =
--   (ax * W + ox - (px - 0.5) * w, ay * H + oy - (py - 0.5) * h)
-- (ax, ay) = the screen point, (px, py) = the control's own anchor point.
-- Every number below is [DEFAULT] (0.48 autonomous design); real-device
-- comfort is 0.6 work (PX06-69).

export type Anchor = { ax: number, ay: number, px: number, py: number, ox: number, oy: number }

export type Control = {
	order: number, -- placement priority (lower = placed first, keeps its spot)
	w: number, -- base size in px (the bar's size is measured at run time)
	h: number,
	default: Anchor?, -- nil = lives in the action bar until the player detaches it
	large: Anchor?, -- the default on large screens (min axis > Reserved.SmallScreen)
	bar: boolean?, -- the TouchActions bar itself
	label: string, -- Strings048/Access key
}

local TouchLayout = {}

-- Size multiplier range for a saved S, and the smallest touch target any
-- control may shrink to (44 px, the common platform minimum).
TouchLayout.MinScale = 0.75
TouchLayout.MaxScale = 1.5
TouchLayout.MinTarget = 44
TouchLayout.Margin = 8 -- px from every safe-area edge
TouchLayout.Gap = 4 -- px between two controls / a control and a reserved zone
TouchLayout.SearchStep = 8 -- px grid of the free-spot search
TouchLayout.MaxEntries = 32 -- a saved layout never has more entries than this
TouchLayout.NudgeStep = 0.02 -- editor arrow buttons move by 2 % of the screen

local function anchor(ax: number, ay: number, px: number, py: number, ox: number, oy: number): Anchor
	return table.freeze({ ax = ax, ay = ay, px = px, py = py, ox = ox, oy = oy })
end

local controls: { [string]: Control } = {
	-- InputController's own buttons (PlayerGui.TouchControls.TouchCast / TouchSwap)
	Cast = {
		order = 1,
		w = 90,
		h = 90,
		-- above the jump button (small) / above-left of it (large)
		default = anchor(1, 1, 0.5, 0.5, -72, -140),
		large = anchor(1, 1, 0.5, 0.5, -110, -259),
		label = "Access.Control.Cast",
	},
	Swap = {
		order = 3,
		w = 70,
		h = 70,
		-- left of the jump button, right of the hotbar
		default = anchor(1, 1, 0.5, 0.5, -155, -55),
		large = anchor(1, 1, 0.5, 0.5, -213, -150),
		label = "Access.Control.Swap",
	},
	-- The TouchActions bar (top right, under the compass). Placed before Swap:
	-- it is the biggest control and can't shrink below the touch minimum.
	Bar = {
		order = 2,
		w = 0,
		h = 0,
		bar = true,
		default = anchor(1, 0, 1, 0, -8, 40),
		label = "Access.Control.Bar",
	},
}

-- Bar actions the player may detach and place on their own. They stay in the
-- bar until then (Reset puts them back). Names are TouchActions action names.
TouchLayout.Detachable = table.freeze({
	"Dodge",
	"Sprint",
	"WandStrike",
	"Crouch",
	"TargetLock",
	"TargetSwitch",
	"TargetCancel",
	"UseHeal",
	"UseMend",
	"Quick1",
	"Quick2",
	"Quick3",
	"Quick4",
	"ToggleBroom",
	"BroomUp",
	"BroomDown",
	"TouchMap",
})
TouchLayout.DetachedSize = 52

for index, name in TouchLayout.Detachable do
	controls[name] = {
		order = 10 + index,
		w = TouchLayout.DetachedSize,
		h = TouchLayout.DetachedSize,
		default = nil,
		label = `Access.Control.{name}`,
	}
end

for _, control in controls do
	table.freeze(control)
end
TouchLayout.Controls = table.freeze(controls)

-- Screen areas no control may cover (PX06-11 / PX06-63): Roblox's own
-- movement thumbstick and jump button (platform conventions are kept, never
-- replaced), the hotbar + vitals, the compass. `side` = the zone follows the
-- side the movement controls are on (mirrored for the left hand).
TouchLayout.Reserved = table.freeze({
	-- Dynamic thumbstick: the lower two thirds of the left 40 % of the screen
	Move = table.freeze({ fx = 0, fy = 1 / 3, fw = 0.4, fh = 2 / 3, side = true }),
	-- Jump button (Roblox TouchJump geometry; small screens have min axis <= 500)
	JumpSmall = table.freeze({ right = 95, bottom = 90, size = 70, side = true }),
	JumpLarge = table.freeze({ right = 170, bottom = 210, size = 120, side = true }),
	SmallScreen = 500,
	-- Hotbar (Ui.Hotbar slots) + vitals, bottom centre
	HotbarBottom = 148,
	HotbarMinHalf = 160,
	-- Compass, top centre
	Compass = table.freeze({ half = 184, h = 34 }), -- 8 + 26: the bar starts at 40 below it
})

-- Reference safe areas the defaults must fit without any overlap (tests;
-- the 0.6 real-device list is in docs/audits/0.48/ACCESS.md).
TouchLayout.ReferenceViews = table.freeze({
	table.freeze({ name = "Phone 667x375", w = 667, h = 375 }),
	table.freeze({ name = "Phone 750x390 (notched, safe area)", w = 750, h = 390 }),
	table.freeze({ name = "Phone 896x414", w = 896, h = 414 }),
	table.freeze({ name = "Tablet 1024x768", w = 1024, h = 768 }),
	table.freeze({ name = "Tablet 1366x1024", w = 1366, h = 1024 }),
	table.freeze({ name = "Phone portrait 390x750", w = 390, h = 750 }),
	table.freeze({ name = "Desktop 1920x1080", w = 1920, h = 1080 }),
})

-- 0.46 TouchCast* / TouchSwap* prefs (px size, screen fractions): read once
-- as the Cast / Swap custom placement when the layout has none (nothing the
-- player set before 0.48 is lost).
export type LegacyKeys = { x: string, y: string, size: string, default: number }
local legacy: { [string]: LegacyKeys } = {
	Cast = table.freeze({ x = "TouchCastX", y = "TouchCastY", size = "TouchCastSize", default = 90 }),
	Swap = table.freeze({ x = "TouchSwapX", y = "TouchSwapY", size = "TouchSwapSize", default = 70 }),
}
TouchLayout.Legacy = table.freeze(legacy)

-- Contextual actions (PX06-18): in flight the ground-only actions leave the
-- bar and the flight actions join it. Same mechanics: these only pick which
-- buttons are shown; the server still decides every action.
TouchLayout.Contexts = table.freeze({
	Ground = table.freeze({ hide = table.freeze({ "BroomUp", "BroomDown" }) }),
	Flight = table.freeze({ hide = table.freeze({ "Sprint", "Crouch", "WandStrike", "Dodge" }) }),
})

return table.freeze(TouchLayout)
