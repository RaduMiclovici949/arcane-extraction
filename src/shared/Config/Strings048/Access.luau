--!strict
-- 0.48 Access lane text (merged into Config/Strings; read through Shared/Util/Text).
-- Same key rules as Config/Strings: stable, namespaced, English, {name} placeholders.
-- Plain, action-first words (PX06-51); one term per mechanic (PX06-52,
-- Config/Access.Glossary).

return {
	-- Control names (layout editor proxies, input hints): Config/TouchLayout,
	-- Config/InputActions. Short: they also fit on a touch button.
	["Access.Control.Cast"] = "Cast",
	["Access.Control.Swap"] = "Swap",
	["Access.Control.Bar"] = "Action bar",
	["Access.Control.Dodge"] = "Dodge",
	["Access.Control.Sprint"] = "Sprint",
	["Access.Control.WandStrike"] = "Strike",
	["Access.Control.Crouch"] = "Crouch",
	["Access.Control.TargetLock"] = "Lock target",
	["Access.Control.TargetSwitch"] = "Next target",
	["Access.Control.TargetCancel"] = "Cancel aim",
	["Access.Control.UseHeal"] = "Heal",
	["Access.Control.UseMend"] = "Mend",
	["Access.Control.Quick1"] = "Quick slot 1",
	["Access.Control.Quick2"] = "Quick slot 2",
	["Access.Control.Quick3"] = "Quick slot 3",
	["Access.Control.Quick4"] = "Quick slot 4",
	["Access.Control.ToggleBroom"] = "Broom",
	["Access.Control.BroomUp"] = "Climb",
	["Access.Control.BroomDown"] = "Descend",
	["Access.Control.TouchMap"] = "Map",
	["Access.Control.Move"] = "the movement stick",
	["Access.Control.Jump"] = "Jump",
	["Access.Control.Camera"] = "drag to look around",
	["Access.Control.SelectSlot"] = "a spell on the hotbar",
	["Access.Control.Menu"] = "Menu",
	["Access.Control.MapToggle"] = "Map",
	["Access.Control.Surrender"] = "Surrender",
	["Access.Control.Bribe"] = "Bribe",
	["Access.Control.BountyBoard"] = "Bounties",
	["Access.Control.StatSheet"] = "Stats",
	["Access.Control.Guide"] = "Guide",
	["Access.Control.SocialHub"] = "Social",
	["Access.Control.RecoveryStatus"] = "Status",
	["Access.Control.LockpickPress"] = "Pick",
	["Access.Control.Interact"] = "the prompt",
	["Access.Control.PlaceRotate"] = "Rotate",
	["Access.Control.PlaceCommit"] = "Place",
	["Access.Control.PlaceNudge"] = "the arrows",

	-- Input hints (AccessController:Hint)
	["Access.Hint.Key"] = "Press {key}",
	["Access.Hint.Pad"] = "Press {key} on the controller",
	["Access.Hint.Touch"] = "Tap {name}",

	-- Touch layout editor (TouchLayoutController)
	["Access.Editor.Title"] = "Touch layout",
	["Access.Editor.Help"] = "Drag a control, or pick one with Previous / Next and move it with the arrows. Nothing changes until you save.",
	["Access.Editor.Selected"] = "Selected: {name} ({where})",
	["Access.Editor.Size"] = "size {percent}%",
	["Access.Editor.InBar"] = "in the action bar",
	["Access.Editor.MovedToFit"] = "moved to the nearest free spot",
	["Access.Editor.NoRoom"] = "no free spot on this screen: try a smaller size",
	["Access.Editor.Unsaved"] = "Not saved yet.",
	["Access.Editor.CloseConfirm"] = "You have changes that are not saved. Tap Close again to leave without saving.",
	["Access.Editor.Previous"] = "Previous",
	["Access.Editor.Next"] = "Next",
	["Access.Editor.Smaller"] = "Smaller",
	["Access.Editor.Larger"] = "Larger",
	["Access.Editor.Left"] = "Left",
	["Access.Editor.Up"] = "Up",
	["Access.Editor.Down"] = "Down",
	["Access.Editor.Right"] = "Right",
	["Access.Editor.ToBar"] = "Back to bar",
	["Access.Editor.ToDefault"] = "Default spot",
	["Access.Editor.Hand"] = "Hand",
	["Access.Editor.HandRight"] = "Right hand",
	["Access.Editor.HandLeft"] = "Left hand",
	["Access.Editor.Reset"] = "Reset all",
	["Access.Editor.Save"] = "Save",
	["Access.Editor.Close"] = "Close",

	-- Save acknowledgement (Shared/Util/TxAck states)
	["Access.Ack.Pending"] = "Saving...",
	["Access.Ack.Success"] = "Saved.",
	["Access.Ack.Rejected"] = "Not saved. Your previous layout is still in place.",
	["Access.Ack.Unknown"] = "Not confirmed yet. Your layout is safe; you can save again.",

	-- Settings menu rows (MenuTabs)
	["Access.Menu.EditLayout"] = "Move and resize every touch control",
	["Access.Menu.Edit"] = "Edit",
	["Access.Menu.ResetLayout"] = "Put every touch control back where it started",
	["Access.Menu.ResetConfirm"] = "Tap Reset again to restore the starting layout",
	["Access.Menu.Reset"] = "Reset",
	["Access.Menu.InputTouch"] = "You are using: touch",
	["Access.Menu.InputGamepad"] = "You are using: a controller",
	["Access.Menu.InputKeyboardMouse"] = "You are using: keyboard and mouse",
	["Access.Menu.Gamepad"] = "Controller: R2 cast · R1 / L1 next / previous spell · D-pad spell slots 1-4 · Y menu · L3 map",

	-- Item quick slots (ConsumableController)
	["Access.Quick.Label"] = "{name} {count}",
	["Access.Quick.Line"] = "{key}: {label}",
	["Access.Quick.Heal"] = "Heal",
	["Access.Quick.Plate"] = "Mend",
	["Access.Quick.Mana"] = "Mana",
	["Access.Quick.Haste"] = "Haste",
	["Access.Quick.NaturalCleanse"] = "Cleanse",

	-- Consequential taps (RunHudController)
	["Access.Drop.Confirm"] = "Tap again to drop",

	-- Furniture placement alternatives (PlacementMode)
	["Access.Place.Hold"] = "Hold spot",
	["Access.Place.Release"] = "Follow aim",
} :: { [string]: string }
