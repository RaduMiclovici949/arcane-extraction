--!strict
-- Free furniture placement (0.46 WP11: M8.7, FD42.56.a/b/c/e). Pure: the
-- server (DecorService) decides with it, the placement preview on the
-- client snaps and colors its ghost with the same rules, Lune tests pin it.
--
-- Coordinates are plot-local studs (X right, Z toward the street), the
-- house is HouseService's fixed architecture for the house tier:
--   Interior : inside the house walls
--   Garden   : the lot around the house, minus the front strip (building
--              markers + sign), the house itself, the trophy wall and shelf
-- A placement is valid when the piece exists and fits that zone, the
-- transform is finite, snapped (Grid, RotationStep) and inside the zone,
-- it overlaps nothing (blocked areas and other pieces in the zone; touching
-- is fine) and the limits hold (pieces per house tier, copies per piece).

local Furniture = require(script.Parent.Parent.Config.Furniture)

export type Rect = { minX: number, maxX: number, minZ: number, maxZ: number }
export type Piece = { Id: string, Zone: string, X: number, Z: number, R: number }
export type Zone = { rect: Rect, blocked: { Rect } }

local Placement = {}

local RULES = Furniture.Placement
local WALL = 1 -- house wall thickness
local FRONT_STRIP = 12 -- studs at the street side kept for building markers and the sign
local BOUND = 500 -- no transform beyond this (a sane plot is far smaller)

local function rect(cx: number, cz: number, sx: number, sz: number): Rect
	return { minX = cx - sx / 2, maxX = cx + sx / 2, minZ = cz - sz / 2, maxZ = cz + sz / 2 }
end

-- House size and center for a tier (HouseService draws exactly this).
function Placement.houseSize(tier: number): (Vector3, number)
	local t = math.max(1, tier)
	return Vector3.new(14 + t * 4, 8 + t * 4, 12 + t * 3), -4 -- size, center Z
end

function Placement.houseRect(tier: number): Rect
	local size, cz = Placement.houseSize(tier)
	return rect(0, cz, size.X, size.Z)
end

-- The four legacy furniture spots stand along the inside of the back wall.
function Placement.spotRect(tier: number, index: number): Rect
	local house = Placement.houseRect(tier)
	return rect(-6 + (index - 1) * 4, house.minZ + WALL + 1.5, 4, 3)
end

-- Zones of a plot for this house tier. plotX / plotZ = the plot's size.
function Placement.zones(tier: number, plotX: number, plotZ: number): { [string]: Zone }
	local house = Placement.houseRect(tier)
	local interiorBlocked: { Rect } = {}
	for index in Furniture.Spots do
		table.insert(interiorBlocked, Placement.spotRect(tier, index))
	end
	local halfX, halfZ = plotX / 2, plotZ / 2
	return {
		Interior = {
			rect = {
				minX = house.minX + WALL,
				maxX = house.maxX - WALL,
				minZ = house.minZ + WALL,
				maxZ = house.maxZ - WALL,
			},
			blocked = interiorBlocked,
		},
		Garden = {
			rect = { minX = -halfX + 1, maxX = halfX - 1, minZ = -halfZ + 1, maxZ = halfZ - FRONT_STRIP },
			blocked = {
				{ minX = house.minX - 1, maxX = house.maxX + 1, minZ = house.minZ - 1, maxZ = house.maxZ + 1 },
				rect(halfX - 7, -halfZ + 3, 10, 1.6), -- trophy wall
				rect(-halfX + 4, -halfZ + 3, 4, 2.5), -- lore shelf
			},
		},
	}
end

-- Snaps a wanted transform to the grid and the rotation step (0..359).
function Placement.snap(x: number, z: number, r: number): (number, number, number)
	local grid, step = RULES.Grid, RULES.RotationStep
	return math.floor(x / grid + 0.5) * grid,
		math.floor(z / grid + 0.5) * grid,
		(math.floor(r / step + 0.5) * step) % 360
end

-- The piece's area on the ground (quarter turns swap its X and Z).
function Placement.rectOf(id: string, x: number, z: number, r: number): Rect?
	local def = Furniture.Placeable[id]
	if not def then
		return nil
	end
	local turned = (r // 90) % 2 == 1
	local sx = if turned then def.size.Z else def.size.X
	local sz = if turned then def.size.X else def.size.Z
	return rect(x, z, sx, sz)
end

function Placement.overlaps(a: Rect, b: Rect): boolean
	return a.minX < b.maxX and b.minX < a.maxX and a.minZ < b.maxZ and b.minZ < a.maxZ
end

local function inside(inner: Rect, outer: Rect): boolean
	return inner.minX >= outer.minX
		and inner.maxX <= outer.maxX
		and inner.minZ >= outer.minZ
		and inner.maxZ <= outer.maxZ
end

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v > -BOUND and v < BOUND
end

export type Check = {
	pieces: { Piece }, -- what's placed now
	candidate: Piece, -- the placement to check (already snapped)
	ignore: number?, -- index of the piece being moved (not counted, not collided)
	tier: number, -- house tier (zones, piece limit)
	plotX: number,
	plotZ: number,
	owned: boolean, -- the player owns this furniture
	allowance: number?, -- 0.47: copies this player may place (default Placement.MaxCopies)
}

-- Why this placement is refused (nil = valid).
function Placement.check(input: Check): string?
	local c = input.candidate
	local def = Furniture.Placeable[c.Id]
	if not def then
		return "unknown furniture"
	end
	if not input.owned then
		return "you don't own that piece"
	end
	if input.tier <= 0 then
		return "buy a house first"
	end
	if not table.find(def.zones, c.Zone) then
		return `that piece doesn't go in the {c.Zone}`
	end
	if not finite(c.X) or not finite(c.Z) or not finite(c.R) then
		return "bad position"
	end
	local sx, sz, sr = Placement.snap(c.X, c.Z, c.R)
	if sx ~= c.X or sz ~= c.Z or sr ~= c.R then
		return "position is not snapped"
	end
	local zone = Placement.zones(input.tier, input.plotX, input.plotZ)[c.Zone]
	local area = Placement.rectOf(c.Id, c.X, c.Z, c.R) :: Rect
	if not zone or not inside(area, zone.rect) then
		return "outside the placement area"
	end
	for _, blocked in zone.blocked do
		if Placement.overlaps(area, blocked) then
			return "something is already there"
		end
	end
	local count, copies, displays = 0, 0, 0
	for index, piece in input.pieces do
		if index ~= input.ignore then
			count += 1
			if piece.Id == c.Id then
				copies += 1
			end
			local placed = Furniture.Placeable[piece.Id]
			if placed and placed.display then
				displays += 1
			end
			if piece.Zone == c.Zone then
				local other = Placement.rectOf(piece.Id, piece.X, piece.Z, piece.R)
				if other and Placement.overlaps(area, other) then
					return "it would overlap other furniture"
				end
			end
		end
	end
	local limit = RULES.MaxPieces[math.clamp(input.tier, 1, #RULES.MaxPieces)]
	if count >= limit then
		return `your house holds {limit} placed pieces`
	end
	if copies >= RULES.MaxCopies then
		return `at most {RULES.MaxCopies} of one piece`
	end
	if input.allowance and copies >= input.allowance then
		return `you own {input.allowance} of that piece`
	end
	if def.display and displays >= Furniture.Gallery.Capacity then
		return `your Trophy Gallery holds {Furniture.Gallery.Capacity} displays`
	end
	return nil
end

-- Pieces that no longer fit after the house changed tier: indices, highest first.
function Placement.misfits(pieces: { Piece }, tier: number, plotX: number, plotZ: number): { number }
	local out: { number } = {}
	local kept: { Piece } = {}
	for index, piece in pieces do
		local why = Placement.check({
			pieces = kept,
			candidate = piece,
			tier = tier,
			plotX = plotX,
			plotZ = plotZ,
			owned = true,
		})
		if why then
			table.insert(out, 1, index)
		else
			table.insert(kept, piece)
		end
	end
	return out
end

return Placement
