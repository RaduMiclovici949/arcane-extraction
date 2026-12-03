--!strict
-- Unstuck rules (0.46 WP16, FD42.41 / QOL.33-35). Pure.
--   refusal(state) -> reason or nil
--   pick(from, candidates, zones) -> the nearest safe point: a map spawn or
--     road waypoint at least MinMove away and outside every hostile zone
--     (so unstuck never drops you into a bandit camp or turns you Red).

local Config = require(game:GetService("ReplicatedStorage").Shared.Config.Unstuck)

local Unstuck = {}

export type State = {
	inRun: boolean,
	downed: boolean,
	channeling: boolean,
	now: number,
	lastDamagedAt: number,
	lastCrimeAt: number,
	cooldownUntil: number,
}

function Unstuck.refusal(state: State): string?
	if not state.inRun then
		return "Unstuck works during an expedition."
	elseif state.downed then
		return "You can't do that while downed."
	elseif state.channeling then
		return "Already getting unstuck."
	elseif state.now < state.cooldownUntil then
		return `Unstuck is ready in {math.ceil(state.cooldownUntil - state.now)} s.`
	elseif state.now - state.lastDamagedAt < Config.CombatLockSeconds then
		return "Not while you're in combat."
	elseif state.now - state.lastCrimeAt < Config.CrimeLockSeconds then
		return "Not right after a crime."
	end
	return nil
end

export type Zone = { cframe: CFrame, size: Vector3 }

local function inside(point: Vector3, zone: Zone): boolean
	local localPoint = zone.cframe:PointToObjectSpace(point)
	local half = zone.size / 2
	return math.abs(localPoint.X) <= half.X and math.abs(localPoint.Z) <= half.Z
end

function Unstuck.pick(from: Vector3, candidates: { Vector3 }, zones: { Zone }): Vector3?
	local best: Vector3? = nil
	local bestDistance = math.huge
	for _, point in candidates do
		local distance = (point - from).Magnitude
		if distance >= Config.MinMove and distance < bestDistance then
			local safe = true
			for _, zone in zones do
				if inside(point, zone) then
					safe = false
					break
				end
			end
			if safe then
				best, bestDistance = point, distance
			end
		end
	end
	return best
end

-- Did the channel break (moved too far, or hit since it started)?
function Unstuck.broken(start: Vector3, now: Vector3, startedAt: number, lastDamagedAt: number): boolean
	return (Vector3.new(now.X, start.Y, now.Z) - start).Magnitude > Config.MoveTolerance or lastDamagedAt > startedAt
end

return table.freeze(Unstuck)
