--!strict
-- 0.47 E03 natural hazards: pure rules (no engine calls), unit-tested in
-- tests/Caravans047.spec.luau. NaturalHazardService owns the live patches.
--   * Pulses: warning (marker only) -> active (hurts) -> calm, repeating
--     until the event instance ends (Config/NaturalHazards047).
--   * Exposure: each player takes at most maxExposure seconds of effect per
--     hazard instance; damage contracts tick every tickSeconds, debuff
--     contracts every DebuffInterval.
--   * Only players the environment may hurt (Red, Watch) are eligible:
--     Ghosts never take a tick and never use up exposure.
--   * Placement: never within radius + ExitClearance of an exit (Waygate
--     channel) or a spawn.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Hazards = require(ReplicatedStorage.Shared.Config.NaturalHazards047)
local FieldKit = require(ReplicatedStorage.Shared.Config.FieldKit047)

local HazardRules = {}

export type Exposure = { [number]: { seconds: number, lastAt: number, cleansed: boolean? } } -- userId ->
export type Effect = { damage: number, speed: number? } -- speed = Slow magnitude

-- Seconds between two effects of a contract.
function HazardRules.interval(contract: Hazards.Contract): number
	return contract.tickSeconds or Hazards.DebuffInterval
end

-- "Warning" | "Active" | "Calm" | "Ended" at `now` for an instance that
-- started at `startedAt` and ends at `endsAt`.
function HazardRules.phase(contract: Hazards.Contract, startedAt: number, endsAt: number, now: number): string
	if now >= endsAt then
		return "Ended"
	end
	local cycle = contract.warning + contract.duration + Hazards.CalmSeconds
	local into = math.max(0, now - startedAt) % cycle
	if into < contract.warning then
		return "Warning"
	elseif into < contract.warning + contract.duration then
		return "Active"
	end
	return "Calm"
end

-- The effect a player at the patch takes at `now`, if any, and the
-- exposure it uses. `eligible` = in the patch during an Active phase and a
-- player the environment may hurt (never a Ghost).
function HazardRules.step(
	contract: Hazards.Contract,
	exposure: Exposure,
	userId: number,
	now: number,
	eligible: boolean
): Effect?
	if not eligible then
		return nil
	end
	local interval = HazardRules.interval(contract)
	local record = exposure[userId]
	if record and now - record.lastAt < interval - 1e-6 then
		return nil
	end
	local used = if record then record.seconds else 0
	if used + interval > contract.maxExposure + 1e-6 then
		return nil -- capped for this instance
	end
	exposure[userId] = { seconds = used + interval, lastAt = now }
	return {
		damage = contract.damagePerTick,
		speed = if contract.speedPct ~= 0 then 1 + contract.speedPct / 100 else nil,
	}
end

-- Most damage one player can take from one instance.
function HazardRules.maxDamage(contract: Hazards.Contract): number
	return contract.damagePerTick * math.floor(contract.maxExposure / HazardRules.interval(contract) + 1e-6)
end

-- Flat distance (XZ) between two points.
local function flat(a: Vector3, b: Vector3): number
	return math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
end

-- May a patch of `radius` stand at `point` given the exits and spawns?
function HazardRules.placementOk(point: Vector3, radius: number, forbidden: { Vector3 }): boolean
	for _, at in forbidden do
		if flat(point, at) < radius + Hazards.ExitClearance then
			return false
		end
	end
	return true
end

-- Candidate spots on a ring around `anchor` (stable order).
function HazardRules.candidates(anchor: Vector3): { Vector3 }
	local out: { Vector3 } = {}
	for i = 0, Hazards.RingPoints - 1 do
		local angle = i / Hazards.RingPoints * math.pi * 2
		table.insert(
			out,
			anchor + Vector3.new(math.cos(angle) * Hazards.RingDistance, 0, math.sin(angle) * Hazards.RingDistance)
		)
	end
	return out
end

-- The first candidate that passes placementOk and `extra` (the service's
-- building check); nil = blocked (the hazard is refused and reported).
function HazardRules.choose(
	anchor: Vector3,
	radius: number,
	forbidden: { Vector3 },
	extra: ((Vector3) -> boolean)?
): Vector3?
	for _, point in HazardRules.candidates(anchor) do
		if HazardRules.placementOk(point, radius, forbidden) and (extra == nil or extra(point)) then
			return point
		end
	end
	return nil
end

-- The anchor ids to look for, best first: the site's quest frame, then
-- outside its door. Only the authored site (FA-0.47-02, OB-E-01): no
-- district substitute, so a site that is not built fails closed.
function HazardRules.anchorIds(contract: Hazards.Contract): { string }
	return { contract.site, contract.site .. ".entry" }
end

-- 0.47 E closure (OB-E-15): the field kit against natural hazards
-- (Config/FieldKit047). Wards cut damage; cleanses end a debuff.

-- Does the contract belong to this hazard class ("cold", "weather", "dust",
-- "environment")?
function HazardRules.inClass(contract: Hazards.Contract, class: string): boolean
	return table.find(FieldKit.HazardClasses[contract.id] or {}, class) ~= nil
end

-- The ward percent that applies to `contract`: the strongest active ward
-- (class -> percent) whose class the contract has, capped at MaxWardPct.
function HazardRules.wardPct(contract: Hazards.Contract, wards: { [string]: number }): number
	local best = 0
	for class, pct in wards do
		if HazardRules.inClass(contract, class) and pct > best then
			best = pct
		end
	end
	return math.clamp(best, 0, FieldKit.MaxWardPct)
end

-- Damage of one tick after a ward of `pct` percent.
function HazardRules.warded(damage: number, pct: number): number
	return damage * (1 - math.clamp(pct, 0, 100) / 100)
end

-- Is this player still irritated by this debuff instance (took its effect
-- within the last interval + CleanseGrace seconds and is not cleansed)?
function HazardRules.irritated(contract: Hazards.Contract, exposure: Exposure, userId: number, now: number): boolean
	local record = exposure[userId]
	return contract.kind == "debuff"
		and record ~= nil
		and record.seconds < contract.maxExposure + 1e-6
		and now - record.lastAt <= HazardRules.interval(contract) + FieldKit.CleanseGrace
		and not record.cleansed
end

-- Cleanses one irritation: the instance never affects this player again
-- (exposure spent). False when there was nothing to cleanse.
function HazardRules.cleanse(contract: Hazards.Contract, exposure: Exposure, userId: number, now: number): boolean
	if not HazardRules.irritated(contract, exposure, userId, now) then
		return false
	end
	local record = exposure[userId]
	exposure[userId] = { seconds = contract.maxExposure, lastAt = record.lastAt, cleansed = true }
	return true
end

return HazardRules
