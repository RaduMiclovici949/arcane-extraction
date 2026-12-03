--!strict
-- Pure rules for 0.47A noncombat utility fixtures (Config/Fixtures). No
-- Instances: FixtureService reads attributes, asks these, then acts. Shared
-- so the client can tell a fixture spell apart (a Ghost may cast those).

local Fixtures = require(script.Parent.Parent.Config.Fixtures)
local SpellTypes = require(script.Parent.Parent.Config.Spells.Types)

local FixtureRules = {}

-- A noncombat fixture spell: legal for a Ghost, never a crime or a PvP effect.
function FixtureRules.isFixtureSpell(spell: SpellTypes.SpellDef?): boolean
	return spell ~= nil and spell.kind == "Utility" and spell.mode == "Fixture"
end

function FixtureRules.isKind(kind: unknown): boolean
	return type(kind) == "string" and Fixtures.Kinds[kind] ~= nil
end

-- Distance from `point` (in the part's own space) to the nearest point of a
-- box of `size` centered on the origin. 0 when inside.
function FixtureRules.distanceToBox(localPoint: Vector3, size: Vector3): number
	local half = size / 2
	local dx = math.max(math.abs(localPoint.X) - half.X, 0)
	local dy = math.max(math.abs(localPoint.Y) - half.Y, 0)
	local dz = math.max(math.abs(localPoint.Z) - half.Z, 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Close enough to cast on it (bible range + server tolerance).
function FixtureRules.inReach(distance: number, range: number?): boolean
	return distance == distance and distance <= (range or Fixtures.Range) + Fixtures.Tolerance
end

-- Who may use it: public fixtures always; private ones only when the caster
-- may already loot there (Red) and its building stands open. Never a crime.
function FixtureRules.access(access: unknown, canLoot: boolean, buildingOpen: boolean): (boolean, string?)
	if access == nil or access == "public" then
		return true, nil
	end
	if access == "private" and canLoot and buildingOpen then
		return true, nil
	end
	return false, "Fixture.Private"
end

-- "A, B ,C" -> { "A", "B", "C" } (empty names dropped).
function FixtureRules.parseSockets(list: unknown): { string }
	local out: { string } = {}
	if type(list) ~= "string" then
		return out
	end
	for _, name in string.split(list, ",") do
		local trimmed = string.match(name, "^%s*(.-)%s*$") or ""
		if trimmed ~= "" then
			table.insert(out, trimmed)
		end
	end
	return out
end

-- Lift Fixture: the socket after `current` (1-based, wraps). Returns the new
-- index and socket name, or nil when there is nowhere to go.
function FixtureRules.nextSocket(sockets: { string }, current: unknown): (number?, string?)
	local count = #sockets
	if count < 2 then
		return nil, nil
	end
	local index = if type(current) == "number" and current == current then math.floor(current) else 1
	if index < 1 or index > count then
		index = 1
	end
	local nextIndex = index % count + 1
	return nextIndex, sockets[nextIndex]
end

-- Mend Fixture: one repair step. Returns the new count (nil when it was
-- already whole), whether it is now whole, and the steps needed.
function FixtureRules.repair(repaired: unknown, needed: unknown): (number?, boolean, number)
	local need = if type(needed) == "number" and needed >= 1 then math.floor(needed) else Fixtures.DefaultRepairSteps
	local done = if type(repaired) == "number" and repaired >= 0 then math.floor(repaired) else 0
	if done >= need then
		return nil, true, need
	end
	done += 1
	return done, done >= need, need
end

-- Ground Conduit: one control step on a charged conductor. Returns the new
-- count (nil when it isn't charged), whether it is settled, and the steps.
function FixtureRules.ground(charged: unknown, grounded: unknown, steps: unknown): (number?, boolean, number)
	local need = if type(steps) == "number" and steps >= 1 then math.floor(steps) else Fixtures.DefaultGroundSteps
	if charged ~= true then
		return nil, false, need
	end
	local done = (if type(grounded) == "number" and grounded >= 0 then math.floor(grounded) else 0) + 1
	return done, done >= need, need
end

-- Seconds until a settled conductor charges again, from a 0..1 roll.
function FixtureRules.nextChargeIn(roll: number): number
	local charge = Fixtures.Charge
	local r = math.clamp(if roll == roll then roll else 0, 0, 1)
	return charge.minEvery + (charge.maxEvery - charge.minEvery) * r
end

-- Kindle Lantern: when the light goes out (re-casting refreshes, never shortens).
function FixtureRules.litUntil(now: number, current: unknown): number
	local fresh = now + Fixtures.LightSeconds
	if type(current) == "number" and current > fresh then
		return current
	end
	return fresh
end

return FixtureRules
