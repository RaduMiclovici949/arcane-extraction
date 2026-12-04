--!strict
-- 0.47 F housing: the six property rooms (Config/PropertyRooms047) as
-- functions of the save's existing house + facility model. Pure, no save
-- field of its own: a room is open when the house tier and its facility
-- building are there. HouseService sends `describe` in the HomeSnapshot;
-- the professions lane (wave 3) asks `cultivationSlots`, the research lane
-- `laboratoryAllows`; Lune tests pin them.
-- Founder FA-0.47-10: these are home-only services. A player without a
-- house gets only the public plot slot and tier <= 2 research.

local Rooms = require(script.Parent.Parent.Config.PropertyRooms047)
local Furniture = require(script.Parent.Parent.Config.Furniture)
local Relocation = require(script.Parent.Relocation)
local HouseBonuses = require(script.Parent.HouseBonuses)

local PropertyRooms = {}

export type State = {
	id: string,
	name: string,
	open: boolean,
	capacity: number, -- usable capacity now (0 when closed)
	maxCapacity: number, -- bible capacity
	building: string?,
	minHouseTier: number,
	rule: string,
	homeOnly: string,
}

local function houseTier(data: any): number
	return data and data.House and data.House.Tier or 0
end

-- Is this room open for this save?
function PropertyRooms.isOpen(data: any, roomId: string): boolean
	local room = Rooms.ById[roomId]
	if not room or houseTier(data) < room.minHouseTier or houseTier(data) <= 0 then
		return false
	end
	if room.building and HouseBonuses.level(data.House.Buildings, room.building) <= 0 then
		return false
	end
	return true
end

-- Greenhouse cultivation slots of the home (0 without the room): one per
-- facility tier, at most the room capacity [DEFAULT] (0.47 autonomous design).
function PropertyRooms.greenhouseSlots(data: any): number
	if not PropertyRooms.isOpen(data, "GDE.Room.Greenhouse") then
		return 0
	end
	return math.min(Rooms.ById["GDE.Room.Greenhouse"].capacity, Relocation.facilityTier(data))
end

-- Every cultivation slot this player has: the public plot (no ownership)
-- plus the home Greenhouse (FA-0.47-10). Wave 3 (professions) reads this.
function PropertyRooms.cultivationSlots(data: any): number
	return Rooms.PublicPlotSlots + PropertyRooms.greenhouseSlots(data)
end

-- Can this save run research of `tier` as a Laboratory experiment? Tier 1-2
-- research needs no Laboratory; tier 3-4 needs the open room and a facility
-- tier at least the research tier (M8.17). Why not, or nil.
function PropertyRooms.laboratoryBlocked(data: any, tier: number): string?
	if tier < Rooms.LaboratoryMinTier then
		return nil
	end
	if not PropertyRooms.isOpen(data, "GDE.Room.Laboratory") then
		return "needs the Laboratory at your home"
	end
	if Relocation.facilityTier(data) < tier then
		return `needs facility tier {tier}`
	end
	return nil
end

function PropertyRooms.laboratoryAllows(data: any, tier: number): boolean
	return PropertyRooms.laboratoryBlocked(data, tier) == nil
end

-- Placed pieces of a kind (the Library's shelves).
local function placedOfKind(data: any, kind: string): number
	local count = 0
	for _, piece in (data and data.House and data.House.Decor or {}) :: { any } do
		local def = Furniture.Placeable[piece.Id]
		if def and def.row and def.row.kind == kind then
			count += 1
		end
	end
	return count
end

-- Usable capacity of an open room now.
local function capacityOf(data: any, roomId: string): number
	local room = Rooms.ById[roomId]
	if roomId == "GDE.Room.Greenhouse" then
		return PropertyRooms.greenhouseSlots(data)
	elseif roomId == "GDE.Room.Library" then
		return math.min(room.capacity, placedOfKind(data, "reading"))
	end
	return room.capacity
end

function PropertyRooms.describe(data: any): { State }
	local out: { State } = {}
	for _, room in Rooms.List do
		local open = PropertyRooms.isOpen(data, room.id)
		table.insert(out, {
			id = room.id,
			name = room.name,
			open = open,
			capacity = if open then capacityOf(data, room.id) else 0,
			maxCapacity = room.capacity,
			building = room.building,
			minHouseTier = room.minHouseTier,
			rule = room.rule,
			homeOnly = room.homeOnly,
		})
	end
	return out
end

return PropertyRooms
