--!strict
-- 0.49 World lane text (merged into Config/Strings; read through Shared/Util/Text).
-- Same key rules as Config/Strings: stable, namespaced, English, {name} placeholders.
-- CH05 F12 (district permits), F15 (placeholder signs: short, no capitals).

return {
	["World.Sign.Inn"] = "The Crooked Inn",
	["World.Sign.NoticeBoard"] = "Notice board",
	["World.Sign.ConstablePost"] = "Constable Post",
	["World.Permit.Action"] = "Buy permit",
	["World.Permit.Object"] = "{district} blue-sealed crates · {price} gold, this expedition",
	["World.Permit.Locked"] = "Blue seal: needs a {district} permit. Buy one ({price} gold) at the permit desk by the district sign, or take a {district} commission. Then it opens legally.",
	["World.Permit.Issued"] = "{district} permit: its blue-sealed crates and gathering spots open legally for this expedition.",
}
