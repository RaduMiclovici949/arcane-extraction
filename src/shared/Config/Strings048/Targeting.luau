--!strict
-- 0.48 Targeting lane text (merged into Config/Strings; read through Shared/Util/Text).
-- Same key rules as Config/Strings: stable, namespaced, English, {name} placeholders.

return {
	-- touch buttons (TouchActions bar)
	["Ui.Targeting.Lock"] = "Lock",
	["Ui.Targeting.Release"] = "Free",
	["Ui.Targeting.Switch"] = "Next",
	["Ui.Targeting.Cancel"] = "Cancel",
	-- hotbar cast states (PX06-06), short enough for a slot
	["Ui.Targeting.State.NoMana"] = "Low mana",
	["Ui.Targeting.State.Casting"] = "Casting",
	["Ui.Targeting.State.Interrupted"] = "Stopped",
	["Ui.Targeting.State.Unavailable"] = "Not now",
} :: { [string]: string }
