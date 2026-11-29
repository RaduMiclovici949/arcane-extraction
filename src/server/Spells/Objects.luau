--!strict
-- Things spells leave in the world: walls, zones, decoys, traps, owls.
-- One registry so Dispel can remove them, projectiles can check barriers
-- (Sanctuary), and casting can check penalty zones (Static Field).
-- Parts live in workspace.SpellObjects.

local Objects = {}

export type Entry = {
	kind: "Wall" | "Zone" | "Summon",
	spellId: string,
	owner: Player?,
	position: Vector3,
	radius: number, -- rough size, for Dispel range checks
	blocksProjectiles: boolean?, -- Sanctuary dome (sphere of `radius`)
	castPenalty: number?, -- Static Field: damage to enemies casting inside
	destroy: () -> (),
}

local entries: { Entry } = {}
local folder: Folder? = nil

function Objects.folder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local existing = workspace:FindFirstChild("SpellObjects")
	if existing and existing:IsA("Folder") then
		folder = existing
		return existing
	end
	local new = Instance.new("Folder")
	new.Name = "SpellObjects"
	new.Parent = workspace
	folder = new
	return new
end

-- Registers an object. Returns a function that unregisters AND destroys it
-- (safe to call twice); the entry's destroy() does the same.
function Objects.add(entry: Entry): () -> ()
	local removed = false
	local originalDestroy = entry.destroy
	local function remove()
		if removed then
			return
		end
		removed = true
		local index = table.find(entries, entry)
		if index then
			table.remove(entries, index)
		end
		originalDestroy()
	end
	entry.destroy = remove
	table.insert(entries, entry)
	return remove
end

-- Every object whose area overlaps the sphere (center, radius).
function Objects.near(center: Vector3, radius: number): { Entry }
	local result: { Entry } = {}
	for _, entry in entries do
		if (entry.position - center).Magnitude <= radius + entry.radius then
			table.insert(result, entry)
		end
	end
	return result
end

-- True if the segment a -> b crosses the boundary of a projectile-blocking
-- dome (going in or out).
function Objects.crossesBarrier(a: Vector3, b: Vector3): boolean
	for _, entry in entries do
		if entry.blocksProjectiles then
			local insideA = (a - entry.position).Magnitude < entry.radius
			local insideB = (b - entry.position).Magnitude < entry.radius
			if insideA ~= insideB then
				return true
			end
		end
	end
	return false
end

-- Penalty zones (Static Field) containing this point.
function Objects.penaltyZonesAt(position: Vector3): { Entry }
	local result: { Entry } = {}
	for _, entry in entries do
		if entry.castPenalty and (position - entry.position).Magnitude <= entry.radius then
			table.insert(result, entry)
		end
	end
	return result
end

return Objects
