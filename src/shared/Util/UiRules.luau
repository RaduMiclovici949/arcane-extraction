--!strict
-- 0.48 WP08 unified UI rules (Ui048; Bible §23; docs/audits/0.48/UI.md).
-- Pure: client controllers and Util/Modal / Util/Foreground drive these and
-- tests/Ui048 pins them. Presentation only: nothing here grants, confirms
-- or authorizes anything; every action still goes through its owner's
-- remote, which the server validates.
--   * menu groups  : Config/MenuGroups048 -> visible groups / entries (PX06-21)
--   * navigation   : Back stack, last tab per group, scroll restore (PX06-23/24)
--   * modals       : one modal at a time (PX06-25)
--   * interruption : which surfaces close on death / teleport / run end /
--                    state change (PX06-29)
--   * foreground   : one teaching / hint card at a time (tutorial panel,
--                    discovery card, goal banner, Adventure Guide card)
--   * HUD          : minimal default vs opt-in detailed HUD, context layer,
--                    run HUD + session line placement (PX02-67/68/74/75)
--   * identity     : who you are before the numbers (PX04-41/42)
--   * crafting     : fewer clicks, the same server calls (PX05-44)

local MenuGroups048 = require(script.Parent.Parent.Config.MenuGroups048)
local IdentityLore047 = require(script.Parent.Parent.Config.IdentityLore047)
local Lineages = require(script.Parent.Parent.Config.Lineages)

local UiRules = {}

---------------------------------------------------------------------------
-- Menu groups (PX06-21, PX02-71)
---------------------------------------------------------------------------

export type GroupView = { id: string, entries: { string } }

-- The group a tab / action belongs to (nil = not in the menu).
function UiRules.groupOf(entry: string): string?
	for _, group in MenuGroups048.Groups do
		if table.find(group.tabs, entry) or table.find(group.actions, entry) then
			return group.id
		end
	end
	return nil
end

-- 0.48 redesign: the inherited pages a section is drawn from, in order
-- (Config/MenuGroups048.Parts; default: the page of the same name).
function UiRules.parts(section: string): { string }
	return (MenuGroups048.Parts :: any)[section] or { section }
end

function UiRules.isAction(entry: string): boolean
	for _, group in MenuGroups048.Groups do
		if table.find(group.actions, entry) then
			return true
		end
	end
	return false
end

-- The groups with at least one live entry, in the fixed order; tabs first,
-- then actions. `available[entry] = true` for every live tab / action.
-- Settings is always live (it never needs a snapshot).
function UiRules.groups(available: { [string]: boolean }): { GroupView }
	local out: { GroupView } = {}
	for _, group in MenuGroups048.Groups do
		local entries: { string } = {}
		for _, tab in group.tabs do
			if available[tab] or tab == "Settings" then
				table.insert(entries, tab)
			end
		end
		for _, action in group.actions do
			if available[action] then
				table.insert(entries, action)
			end
		end
		if #entries > 0 then
			table.insert(out, { id = group.id, entries = entries })
		end
	end
	return out
end

-- The hub-only tabs of a group (shown as unavailable with a reason on an
-- expedition, PX06-27).
function UiRules.hubOnlyIn(groupId: string): { string }
	local out: { string } = {}
	for _, group in MenuGroups048.Groups do
		if group.id == groupId then
			for _, tab in group.tabs do
				if MenuGroups048.HubOnly[tab] then
					table.insert(out, tab)
				end
			end
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Navigation: Back / Close and context restore (PX06-23, PX06-24)
---------------------------------------------------------------------------

UiRules.MAX_BACK = 10 -- [DEFAULT] (0.48 autonomous design) Back history depth

export type Nav = {
	current: string?,
	stack: { string }, -- tabs visited before `current` (Back pops)
	last: { [string]: string }, -- group -> last tab shown there
	scroll: { [string]: number }, -- tab -> last scroll offset (px)
}

function UiRules.newNav(): Nav
	return { current = nil, stack = {}, last = {}, scroll = {} }
end

-- Shows `tab`: the previous tab goes on the Back stack (no repeats).
function UiRules.go(nav: Nav, tab: string)
	if nav.current == tab then
		return
	end
	if nav.current then
		table.insert(nav.stack, nav.current)
		while #nav.stack > UiRules.MAX_BACK do
			table.remove(nav.stack, 1)
		end
	end
	nav.current = tab
	local group = UiRules.groupOf(tab)
	if group then
		nav.last[group] = tab
	end
end

-- Back: the most recent tab that is still available (snapshots can go away,
-- e.g. a feature turned off). nil = nothing to go back to: close the menu.
function UiRules.back(nav: Nav, available: { [string]: boolean }): string?
	while #nav.stack > 0 do
		local tab = table.remove(nav.stack) :: string
		if (available[tab] or tab == "Settings") and tab ~= nav.current then
			nav.current = tab
			local group = UiRules.groupOf(tab)
			if group then
				nav.last[group] = tab
			end
			return tab
		end
	end
	return nil
end

-- The tab a group opens on: the last one shown there if still available,
-- else its first entry that is a tab.
function UiRules.entryFor(nav: Nav, view: GroupView): string?
	local last = nav.last[view.id]
	if last and table.find(view.entries, last) then
		return last
	end
	for _, entry in view.entries do
		if not UiRules.isAction(entry) then
			return entry
		end
	end
	return view.entries[1]
end

-- Where a re-rendered or re-opened list scrolls back to: the saved offset,
-- clamped to the list's current content (a shorter list never shows blank).
function UiRules.restoreScroll(saved: number?, contentHeight: number, windowHeight: number): number
	if type(saved) ~= "number" or saved ~= saved or saved <= 0 then
		return 0
	end
	return math.clamp(saved, 0, math.max(0, contentHeight - windowHeight))
end

---------------------------------------------------------------------------
-- Modal discipline (PX06-25): one modal surface at a time
---------------------------------------------------------------------------

export type ModalKind = "menu" | "station" | "sheet"
export type Modals = { open: { name: string, kind: ModalKind, transactional: boolean }? }

function UiRules.newModals(): Modals
	return { open = nil }
end

-- Opens `name`; returns the modal that must close first (or nil).
function UiRules.openModal(m: Modals, name: string, kind: ModalKind, transactional: boolean): string?
	local previous = m.open
	m.open = { name = name, kind = kind, transactional = transactional }
	if previous and previous.name ~= name then
		return previous.name
	end
	return nil
end

function UiRules.closeModal(m: Modals, name: string)
	if m.open and m.open.name == name then
		m.open = nil
	end
end

---------------------------------------------------------------------------
-- Interruption (PX06-29): close before a stale action can commit
---------------------------------------------------------------------------

export type Interrupt = "Death" | "Teleport" | "RunEnd" | "StateChange"

-- Death, teleport and the end of a run close every modal surface. A state
-- change (Ghost -> Red, arrest, joining the Watch) closes only surfaces
-- that move items, gold or identity, so nothing commits on stale facts;
-- reading surfaces (settings, journal, Grimoire) stay open.
function UiRules.closesOn(event: Interrupt, kind: ModalKind, transactional: boolean): boolean
	if event == "Death" or event == "Teleport" or event == "RunEnd" then
		return true
	end
	if event == "StateChange" then
		return transactional or kind == "station"
	end
	return false
end

function UiRules.transactionalTab(tab: string?): boolean
	return tab ~= nil and MenuGroups048.Transactional[tab] == true
end

---------------------------------------------------------------------------
-- Foreground layers: one teaching / hint surface at a time
---------------------------------------------------------------------------

-- Higher wins. Safety first-use cards (restricted area, selling as a Ghost)
-- beat everything; the tutorial step beats an open menu; an open menu hides
-- ordinary hints, the next-goal banner and the Adventure Guide card until it
-- closes. [DEFAULT] (0.48 autonomous design) order.
UiRules.LAYERS = table.freeze({
	-- 0.49 D49-20: a running timed action (8 s extraction, unstuck) is never
	-- covered by a teaching card; the card comes back when the bar ends
	Action = 7,
	Safety = 6,
	Tutorial = 5,
	Modal = 4,
	Hint = 3,
	Goal = 2,
	Guide = 1,
}) :: { [string]: number }

-- The single layer allowed on screen, from the layers that want to show.
function UiRules.foreground(wants: { [string]: boolean }): string?
	local best: string? = nil
	local rank = 0
	for layer, on in wants do
		local r = UiRules.LAYERS[layer]
		if on and r and r > rank then
			best, rank = layer, r
		end
	end
	return best
end

---------------------------------------------------------------------------
-- HUD (PX02-67, 68, 74, 75, 76)
---------------------------------------------------------------------------

UiRules.HUD_MODES = table.freeze({ "Minimal", "Detailed" })

export type HudContext = {
	inRun: boolean,
	extracting: boolean,
	red: boolean,
	event: boolean, -- a world event the player is near / part of
	expanded: boolean?, -- the player opened the bag list this run (minimal)
}

-- Which HUD parts show. The minimal default: health, mana, the spell bar,
-- essential navigation and one objective; the context layer adds only the
-- run state (criminal status), extraction progress and a nearby event while
-- they matter. Detailed (opt-in) adds the level / XP line, the full bag list
-- and the event details. Individual HUD toggles (Hud_*) still apply on top.
function UiRules.hud(mode: string?, ctx: HudContext): { [string]: boolean }
	local detailed = mode == "Detailed"
	return {
		Vitals = true,
		Hotbar = true,
		Navigation = true,
		Objective = true,
		RunState = ctx.inRun,
		Wanted = ctx.inRun and ctx.red,
		Extraction = ctx.extracting,
		Event = ctx.inRun and ctx.event,
		Level = detailed,
		BagList = ctx.inRun and (detailed or ctx.expanded == true),
		EventDetail = detailed and ctx.inRun and ctx.event,
	}
end

-- The run HUD's left column (offsets in px from the top of the safe area).
-- Panel at y = 60; the district line under it; the Recovery session line
-- under that. On a short screen the session line moves to the right of the
-- panel instead of running into the thumbstick zone. [DEFAULT] (0.48
-- autonomous design) sizes; real-device check is 0.6.
UiRules.RUN_PANEL = table.freeze({ x = 12, y = 60, width = 240, full = 230, compact = 120 })
UiRules.SHORT_SCREEN = 520 -- px of safe-area height
UiRules.THUMB_ZONE = 200 -- px kept clear at the bottom on short touch screens

export type RunLayout = {
	panelHeight: number,
	districtY: number,
	session: { x: number, y: number, width: number },
}

function UiRules.runLayout(showBag: boolean, viewportHeight: number, touch: boolean): RunLayout
	local p = UiRules.RUN_PANEL
	local height = if showBag then p.full else p.compact
	local districtY = p.y + height + 2
	local sessionY = districtY + 52
	local session = { x = p.x, y = sessionY, width = 300 }
	local limit = viewportHeight - (if touch then UiRules.THUMB_ZONE else 60)
	if viewportHeight < UiRules.SHORT_SCREEN and sessionY + 40 > limit then
		session = { x = p.x + p.width + 8, y = p.y, width = 200 }
	end
	return { panelHeight = height, districtY = districtY, session = session }
end

---------------------------------------------------------------------------
-- Readability (PX02-73): WCAG contrast ratio of two 0..255 RGB colours
---------------------------------------------------------------------------

local function luminance(r: number, g: number, b: number): number
	local function channel(c: number): number
		local v = c / 255
		return if v <= 0.03928 then v / 12.92 else ((v + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
end

UiRules.MIN_CONTRAST = 4.5 -- WCAG AA for body text

function UiRules.contrast(a: { number }, b: { number }): number
	local la, lb = luminance(a[1], a[2], a[3]), luminance(b[1], b[2], b[3])
	local hi, lo = math.max(la, lb), math.min(la, lb)
	return (hi + 0.05) / (lo + 0.05)
end

---------------------------------------------------------------------------
-- Identity before stats (PX04-41 / PX04-42; Config/IdentityLore047)
---------------------------------------------------------------------------

local function trim(text: string): string
	return (string.gsub(text, "^%s*(.-)%s*$", "%1"))
end

-- A player-facing look line from the generated art cue: the bible's design
-- qualifiers ("no ash", "not Seraphim wings", "distinct from ...") are
-- production notes, not identity, so they are left out.
function UiRules.appearance(art: string?): string?
	if type(art) ~= "string" or art == "" then
		return nil
	end
	local kept: { string } = {}
	local commas = string.gsub(art, ";", ",")
	for clause in string.gmatch(commas, "[^,]+") do
		local c = trim((string.gsub(clause, "%.$", "")))
		local lower = string.lower(c)
		local note = string.sub(lower, 1, 3) == "no "
			or string.sub(lower, 1, 4) == "not "
			or string.find(lower, "distinct from", 1, true) ~= nil
		if c ~= "" and not note then
			table.insert(kept, c)
		end
	end
	if #kept == 0 then
		return nil
	end
	return table.concat(kept, ", ") .. "."
end

-- The Path's playstyle in a sentence: the first clause of its `use` (the
-- rest of the generated text is a playtest checklist, not player copy).
function UiRules.playstyle(use: string?): string?
	if type(use) ~= "string" or use == "" then
		return nil
	end
	local first = trim(string.match(use, "^[^;]+") or use)
	first = (string.gsub(first, "%.$", ""))
	return if first == "" then nil else first .. "."
end

export type Line = { key: string, args: { [string]: any } }

-- The identity lines shown BEFORE any number: lineage name, family and
-- rarity, its look, its lore; then the Path and how it plays, and its lore.
-- Text keys live in Config/Strings048/Ui. Unknown ids give no line.
function UiRules.identityLines(lineageId: string?, pathId: string?): { Line }
	local out: { Line } = {}
	local lineage = if type(lineageId) == "string" then Lineages.ById[lineageId] else nil
	if lineage then
		local lore = IdentityLore047.Lineages[lineage.id]
		table.insert(out, {
			key = "Ui.Identity048.Lineage",
			args = {
				name = lineage.displayName,
				family = if lore then lore.family else lineage.family,
				rarity = lineage.rarity,
			},
		})
		local look = UiRules.appearance(lore and lore.art)
		if look then
			table.insert(out, { key = "Ui.Identity048.Look", args = { text = look } })
		end
		if lore then
			table.insert(out, { key = "Ui.Identity048.Lore", args = { text = lore.lore } })
		end
	end
	local pathLore = if type(pathId) == "string" and pathId ~= "" then IdentityLore047.Paths[pathId] else nil
	if pathLore then
		table.insert(out, {
			key = "Ui.Identity048.Path",
			args = { path = pathId, style = UiRules.playstyle(pathLore.use) or "" },
		})
		table.insert(out, { key = "Ui.Identity048.PathLore", args = { text = pathLore.lore } })
	elseif lineage then
		table.insert(out, { key = "Ui.Identity048.NoPath", args = {} })
	end
	return out
end

---------------------------------------------------------------------------
-- Crafting (PX05-44): fewer steps, identical server calls
---------------------------------------------------------------------------

export type Call = { remote: string, args: { any } }
export type CraftAction = { id: string, calls: { Call } }

-- The job panel's actions at a facility. A finished job offers Claim and,
-- when its recipe is made here, "Claim + start again": one click that sends
-- exactly the two requests the player would otherwise send with two clicks
-- (claim, then find the recipe and start it). The server checks both as it
-- always does (materials, gold, station, workshop level, research); nothing
-- is skipped or merged server-side.
function UiRules.craftActions(facility: string?, job: any?, now: number, liveRecipes: { string }): { CraftAction }
	if not facility or type(job) ~= "table" or type(job.endsAt) ~= "number" or now < job.endsAt then
		return {}
	end
	local out: { CraftAction } = {
		{ id = "Claim", calls = { { remote = "RequestCraftClaim", args = { facility } } } },
	}
	if type(job.recipe) == "string" and table.find(liveRecipes, job.recipe) then
		table.insert(out, {
			id = "ClaimAgain",
			calls = {
				{ remote = "RequestCraftClaim", args = { facility } },
				{ remote = "RequestCraft", args = { job.recipe } },
			},
		})
	end
	return out
end

-- Why a recipe can't start yet (PX06-27): the facility is busy, or the first
-- missing ingredient / gold. nil = nothing known against it (the server
-- still decides). `status` is Shared/Util/RecipeIndex.status.
function UiRules.craftReason(status: any?, busy: boolean): Line?
	if busy then
		return { key = "Ui.Craft048.Busy", args = {} }
	end
	if type(status) ~= "table" or status.ready then
		return nil
	end
	for _, need in status.needs or {} do
		if need.have < need.need then
			return {
				key = "Ui.Craft048.Missing",
				args = { name = need.name, have = need.have, need = need.need },
			}
		end
	end
	return nil
end

return UiRules
