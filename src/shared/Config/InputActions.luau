--!strict
-- 0.48 WP09 shared input action registry (PX06-61, 62, 64). Inspected from
-- the real bindings (not a migration): each action lists who binds it and
-- its keyboard / gamepad / touch inputs, so hints, the layout editor and
-- tests read one table. tests/Access048 proves every TouchActions.bind name
-- in src is listed here and every touch action listed here is really bound.
--
--   key      a Config/Settings key pref (rebindable) or a fixed KeyCode name
--   pad      gamepad KeyCode name (fixed; controller foundation, no console launch)
--   touch    "own" = an InputController button, "bar" = TouchActions bar,
--            "platform" = Roblox's own control (thumbstick, jump), nil = none
--   context  where it is offered: "Any" | "Map" | "Flight" | "Placement"
--   owner    the controller that binds it
--   hint     Strings048/Access key prefix for the input hint

export type Action = {
	key: string?,
	keyPref: string?,
	pad: string?,
	touch: string?,
	context: string,
	owner: string,
	hold: boolean?, -- needs a held press (an alternative exists: see `alt`)
	alt: string?, -- the non-hold / non-precision alternative (PX06-40, 60)
}

local A: { [string]: Action } = {
	Move = { key = "W A S D", pad = "Thumbstick1", touch = "platform", context = "Any", owner = "PlayerModule" },
	Jump = { key = "Space", pad = "ButtonA", touch = "platform", context = "Any", owner = "PlayerModule" },
	Camera = { key = "MouseButton2", pad = "Thumbstick2", touch = "platform", context = "Any", owner = "PlayerModule" },
	Cast = {
		keyPref = "Key_Cast",
		key = "MouseButton1",
		pad = "ButtonR2",
		touch = "own",
		context = "Any",
		owner = "InputController",
		hold = true,
		alt = "beams release on lift; a tap casts every non-beam spell",
	},
	Swap = { keyPref = "Key_Swap", pad = "ButtonR1", touch = "own", context = "Any", owner = "InputController" },
	SelectSlot = {
		keyPref = "Key_Slot1",
		pad = "DPad",
		touch = "hotbar",
		context = "Any",
		owner = "InputController",
	},
	Menu = { keyPref = "Key_Menu", pad = "ButtonY", touch = "menu", context = "Any", owner = "InputController" },
	MapToggle = { keyPref = "Key_Map", pad = "ButtonL3", context = "Map", owner = "InputController" }, -- touch: TouchMap
	Dodge = { key = "X", pad = "ButtonX", touch = "bar", context = "Any", owner = "MovementController" },
	Sprint = {
		key = "LeftShift",
		pad = "ButtonL3",
		touch = "bar",
		context = "Any",
		owner = "MovementController",
		hold = true,
		alt = "Sprint input: Toggle (Settings > Controls)",
	},
	Crouch = { key = "C", pad = "ButtonB", touch = "bar", context = "Any", owner = "MovementController" },
	WandStrike = { key = "B", touch = "bar", context = "Any", owner = "MovementController" },
	TargetLock = {
		keyPref = "Key_TargetLock",
		pad = "ButtonL2",
		touch = "bar",
		context = "Any",
		owner = "TargetingController",
	},
	TargetSwitch = {
		keyPref = "Key_TargetSwitch",
		pad = "ButtonR3",
		touch = "bar",
		context = "Any",
		owner = "TargetingController",
	},
	TargetCancel = { pad = "ButtonSelect", touch = "bar", context = "Any", owner = "TargetingController" },
	UseHeal = { key = "F", touch = "bar", context = "Map", owner = "ConsumableController" },
	UseMend = { key = "G", touch = "bar", context = "Map", owner = "ConsumableController" },
	Quick1 = { keyPref = "Key_Quick1", touch = "bar", context = "Map", owner = "ConsumableController" },
	Quick2 = { keyPref = "Key_Quick2", touch = "bar", context = "Map", owner = "ConsumableController" },
	Quick3 = { keyPref = "Key_Quick3", touch = "bar", context = "Map", owner = "ConsumableController" },
	Quick4 = { keyPref = "Key_Quick4", touch = "bar", context = "Map", owner = "ConsumableController" },
	ToggleBroom = { key = "V", touch = "bar", context = "Map", owner = "BroomController" },
	BroomUp = {
		key = "Space",
		touch = "bar",
		context = "Flight",
		owner = "BroomController",
		hold = true,
		alt = "tilt the camera up while flying forward",
	},
	BroomDown = {
		key = "LeftControl",
		touch = "bar",
		context = "Flight",
		owner = "BroomController",
		hold = true,
		alt = "tilt the camera down while flying forward",
	},
	TouchMap = { touch = "bar", context = "Map", owner = "MapController" },
	Surrender = { key = "H", touch = "bar", context = "Map", owner = "LawController" },
	Bribe = { key = "Y", touch = "bar", context = "Map", owner = "LawController" },
	BountyBoard = { key = "J", touch = "bar", context = "Map", owner = "LawController" },
	StatSheet = { key = "K", touch = "bar", context = "Any", owner = "StatSheetController" },
	Guide = { key = "O", touch = "bar", context = "Any", owner = "GuideController" },
	SocialHub = { key = "U", touch = "bar", context = "Any", owner = "SocialHubController" },
	RecoveryStatus = { key = "L", touch = "bar", context = "Any", owner = "RecoveryController" },
	LockpickPress = {
		key = "Space",
		touch = "button",
		context = "Map",
		owner = "EntryController",
		alt = "a timed single press (never rapid); keys, breach charges and windows open the same doors",
	},
	Interact = {
		key = "E",
		pad = "ButtonX",
		touch = "prompt",
		context = "Any",
		owner = "ProximityPrompt",
		hold = true,
		alt = "prompt hold times are the server's; no repeated presses",
	},
	PlaceRotate = { key = "R", touch = "button", context = "Placement", owner = "PlacementMode" },
	PlaceCommit = { key = "MouseButton1", touch = "button", context = "Placement", owner = "PlacementMode" },
	PlaceNudge = {
		touch = "button",
		context = "Placement",
		owner = "PlacementMode",
		alt = "arrow buttons move the piece one grid step (no precision drag)",
	},
}

for _, action in A do
	table.freeze(action)
end

return table.freeze(A)
