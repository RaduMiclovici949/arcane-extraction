--!strict
local Engine = require("@lune/roblox")
local Preview = require("./operations_preview")

local root = Engine.Instance.new("ScreenGui")
local state = Preview.newState()
local fixture = {
	inventory = {
		{
			uid = "wand",
			name = "Practice wand",
			kind = "gear",
			rarityRank = 1,
			tier = 1,
			value = 0,
			acquiredAt = 0,
			favorite = false,
			locked = true,
		},
	},
	rows = { Journal = { { title = "Synthetic objective", detail = "0 / 1" } } },
}
local wide, buttons = Preview.build(root, Engine, fixture, state, false)
assert(#wide.Sections:GetChildren() == 11 and buttons.Housing.Text == "Housing")
assert(#wide.Content:GetChildren() == 1)
Preview.select(state, "Journal")
Preview.trackObjective(state, "fixture")
assert(state.trackedObjective == "fixture")
local narrow = Preview.build(root, Engine, fixture, state, true)
assert(narrow.Content.Position.Y.Offset == 50 and #narrow.Content:GetChildren() == 1)
Preview.toggleHud(state, "minimap")
Preview.scaleTouch(state, 5)
Preview.select(state, "HUD")
assert(state.touchScale == 1.5 and not state.hud.minimap and #Preview.rows(fixture, state) == 2)
Preview.select(state, "Inventory")
state.query = "missing"
assert(#Preview.rows(fixture, state) == 0)
print("Eleven Roblox preview tabs, responsive layout and offline view actions passed")
