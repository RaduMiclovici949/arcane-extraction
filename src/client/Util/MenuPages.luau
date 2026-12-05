--!strict
-- 0.48 founder amendment: book pages supplied by other controllers (inventory,
-- spells, handbook, home, ...) without editing MenuController. A controller
-- registers a page for a section or part id of Config/MenuGroups048 in its
-- Start(); MenuController draws a registered page in place of its own and
-- redraws it when the provider calls MenuPages.changed(id) while it is shown.
--   MenuPages.register("Inventory", { draw = function(kit) ... end, ready = function() return true end })
--   MenuPages.changed("Inventory")
-- `ready` (optional, default always) says whether the page can draw now; a
-- section with no ready page is hidden, like an inherited page without its
-- snapshot.

local MenuKit = require(script.Parent.MenuKit)

export type Page = {
	draw: (kit: MenuKit.Kit) -> (),
	ready: (() -> boolean)?,
}

local MenuPages = {}

local pages: { [string]: Page } = {}
local listener: ((id: string) -> ())? = nil

function MenuPages.register(id: string, page: Page)
	pages[id] = page
	if listener then
		listener(id)
	end
end

function MenuPages.get(id: string): Page?
	return pages[id]
end

function MenuPages.ready(id: string): boolean
	local page = pages[id]
	return page ~= nil and (page.ready == nil or page.ready())
end

-- the provider's data changed: MenuController redraws if `id` is on screen
function MenuPages.changed(id: string)
	if listener then
		listener(id)
	end
end

-- MenuController only
function MenuPages.setListener(fn: (id: string) -> ())
	listener = fn
end

return MenuPages
