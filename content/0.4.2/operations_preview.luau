--!strict
-- Offline Roblox UI preview. Data and callbacks are supplied by the caller.
local Views = require("./qol_views")

local Preview = {}
local pages = {
	"Inventory",
	"Equipment",
	"Character",
	"Spellbook",
	"Journal",
	"Map",
	"Expedition",
	"Housing",
	"Grimoire",
	"Atlas",
	"HUD",
}

export type Row = { title: string, detail: string }
export type State = {
	page: string,
	query: string,
	trackedObjective: string?,
	hud: Views.HudOptions,
	touchScale: number,
}
export type Fixture = {
	inventory: { Views.Item },
	rows: { [string]: { Row } },
}

function Preview.newState(): State
	return {
		page = "Inventory",
		query = "",
		touchScale = 1,
		hud = { compass = true, minimap = true, objectives = true },
	}
end

function Preview.rows(fixture: Fixture, state: State): { Row }
	if state.page == "Inventory" then
		local rows = {}
		for _, item in Views.inventory(fixture.inventory, { query = state.query }) do
			table.insert(rows, {
				title = item.name,
				detail = string.format("%s | Tier %d%s", item.kind, item.tier, if item.locked then " | Locked" else ""),
			})
		end
		return rows
	elseif state.page == "HUD" then
		return {
			{ title = "Visible sections", detail = table.concat(Views.hud(state.hud), ", ") },
			{ title = "Touch control scale", detail = string.format("%.2f", state.touchScale) },
		}
	end
	return fixture.rows[state.page] or {}
end

function Preview.select(state: State, page: string)
	assert(table.find(pages, page), "Unknown preview page")
	state.page = page
end

function Preview.trackObjective(state: State, objectiveId: string?)
	state.trackedObjective = objectiveId
end

function Preview.toggleHud(state: State, option: "compass" | "minimap" | "objectives")
	state.hud[option] = not state.hud[option]
end

function Preview.scaleTouch(state: State, delta: number)
	state.touchScale = math.clamp(state.touchScale + delta, 0.75, 1.5)
end

-- Pass Roblox globals (Instance and UDim2) or the corresponding Lune types.
-- The return values expose controls to a host without sending any game action.
function Preview.build(parent: Instance, engine: any, fixture: Fixture, state: State, narrow: boolean)
	local create, dim = engine.Instance.new, engine.UDim2
	local frame = create("Frame")
	frame.Name = "AetheriaOperationsPreview"
	frame.Size = dim.fromScale(1, 1)
	frame.Parent = parent
	local nav = create("ScrollingFrame")
	nav.Name = "Sections"
	nav.Size = if narrow then dim.new(1, 0, 0, 50) else dim.new(0, 170, 1, 0)
	nav.CanvasSize = if narrow then dim.fromOffset(#pages * 120, 0) else dim.fromOffset(0, #pages * 42)
	nav.Parent = frame
	local controls = {}
	for index, page in pages do
		local tab = create("TextButton")
		tab.Name = page
		tab.Text = page
		tab.TextSize = 16
		tab.Size = if narrow then dim.fromOffset(116, 44) else dim.fromOffset(160, 40)
		tab.Position = if narrow then dim.fromOffset((index - 1) * 120, 0) else dim.fromOffset(0, (index - 1) * 42)
		tab.Parent = nav
		controls[page] = tab
	end
	local body = create("ScrollingFrame")
	body.Name = "Content"
	body.Position = if narrow then dim.fromOffset(0, 50) else dim.fromOffset(170, 0)
	body.Size = if narrow then dim.new(1, 0, 1, -50) else dim.new(1, -170, 1, 0)
	body.Parent = frame
	local rows = Preview.rows(fixture, state)
	body.CanvasSize = dim.fromOffset(0, 52 * math.max(#rows, 1))
	if #rows == 0 then
		rows = { { title = "No entries", detail = "" } }
	end
	for index, row in rows do
		local label = create("TextLabel")
		label.Text = row.title .. "\n" .. row.detail
		label.TextSize = 16
		label.TextWrapped = true
		label.Size = dim.new(1, -12, 0, 48)
		label.Position = dim.fromOffset(4, (index - 1) * 52)
		label.Parent = body
	end
	return frame, controls
end

-- Roblox host supplies its authorized fixture. Activation remains local to the preview.
function Preview.mount(parent: Instance, engine: any, fixture: Fixture, state: State, narrow: boolean)
	local current: Instance?
	local function render()
		if current then
			current:Destroy()
		end
		local frame, controls = Preview.build(parent, engine, fixture, state, narrow)
		current = frame
		for page, button in controls do
			button.Activated:Connect(function()
				Preview.select(state, page)
				render()
			end)
		end
	end
	render()
	return function()
		if current then
			current:Destroy()
			current = nil
		end
	end
end

return Preview
