--!strict
-- 0.48 player-experience redesign: the one way to send the player to a place
-- in the menu book from anywhere on the client (Guide, ambitions, notices,
-- HUD dock, station hints) without a registry dependency on MenuController.
--   Nav.open("Journal", "Goals")   -- destination, optional section
-- Destinations and sections: Config/MenuGroups048 (ids). MenuController
-- installs the handler at Start; before that, a request is remembered and
-- replayed once. An unknown destination opens the book's landing page.

local Nav = {}

local handler: ((destination: string, section: string?) -> ())? = nil
local queued: { destination: string, section: string? }? = nil

function Nav.setHandler(fn: (destination: string, section: string?) -> ())
	handler = fn
	if queued then
		local request = queued
		queued = nil
		fn(request.destination, request.section)
	end
end

function Nav.open(destination: string, section: string?)
	if handler then
		handler(destination, section)
	else
		queued = { destination = destination, section = section }
	end
end

-- Close the book (e.g. "Show me the way" from a page: the beam is in the world).
local closer: (() -> ())? = nil
function Nav.setCloser(fn: () -> ())
	closer = fn
end
function Nav.close()
	if closer then
		closer()
	end
end

return Nav
