--!strict
-- Law rules (Update 0.3 WP5). Pure, unit-tested. Candidate numbers.
--
-- Wanted: heat from crimes -> level 0..5. Only WITNESSED crimes reveal a
--   last known district (witnesses need range + line of sight: never
--   omniscient). Heat decays while nobody sees new crimes.
-- Watch (A12, A15, A16): level 20 + training to qualify; at most 4 officers
--   (reservations count); a corrupt officer loses authority.
-- Arrest (no prison): equipment and items brought in are kept; loot taken
--   during the run (incl. the Soulbound pouch's new items) is confiscated.
-- Bounty: only for arrests (never kills); repeat officer/target pairs pay
--   nothing for RepeatPairHours (no farming).
-- Terminal outcome: one per run, whatever races (bleedout, Phoenix, arrest,
--   revive, extract): the first terminal event wins; Phoenix cancels one
--   death; a revive cancels a pending bleedout.

local LawRules = {}

LawRules.CrimeHeat = table.freeze({
	BreakIn = 1,
	SearchContainer = 1,
	PickUpItem = 1,
	SellToMerchant = 1,
	HealPlayer = 1,
	RevivePlayer = 1,
	AttackPlayer = 2,
	Kill = 3,
})
LawRules.LevelAt = table.freeze({ 1, 3, 6, 10, 15 }) -- heat for levels 1..5
LawRules.WitnessMultiplier = 2
LawRules.DecayPerMinute = 1
LawRules.WitnessRange = 80
LawRules.WatchMinLevel = 20
LawRules.WatchCap = 4
LawRules.RepeatPairHours = 24
LawRules.BountyPerLevel = 50

export type Wanted = { heat: number, district: string?, seenAt: number?, lastKnown: Vector3? }

-- 0.46 M4.6: police see a district + coarse last-known spot only while the
-- evidence is fresh (Config/Watch.MarkerSeconds); never a permanent marker.
LawRules.MarkerSeconds = 30 -- [DEFAULT] mirrors Config/Watch.MarkerSeconds
LawRules.LastKnownGrid = 40 -- studs: the last-known spot is snapped to this grid

function LawRules.coarse(position: Vector3): Vector3
	local grid = LawRules.LastKnownGrid
	return Vector3.new(math.floor(position.X / grid + 0.5) * grid, 0, math.floor(position.Z / grid + 0.5) * grid)
end

-- Fresh evidence (a witness saw them) without adding heat.
function LawRules.sighted(wanted: Wanted, district: string, now: number, position: Vector3?)
	wanted.district = district
	wanted.seenAt = now
	wanted.lastKnown = if position then LawRules.coarse(position) else wanted.lastKnown
end

function LawRules.markerActive(wanted: Wanted, now: number): boolean
	return wanted.district ~= nil and wanted.seenAt ~= nil and now - wanted.seenAt <= LawRules.MarkerSeconds
end

function LawRules.newWanted(): Wanted
	return { heat = 0 }
end

function LawRules.canWitness(distance: number, hasLineOfSight: boolean): boolean
	return hasLineOfSight and distance == distance and distance <= LawRules.WitnessRange
end

-- Adds a crime. `witnessedIn` = district name if someone saw it.
function LawRules.addCrime(wanted: Wanted, crime: string, now: number, witnessedIn: string?)
	local heat = LawRules.CrimeHeat[crime] or 1
	if witnessedIn then
		heat *= LawRules.WitnessMultiplier
		wanted.district = witnessedIn
		wanted.seenAt = now
	end
	wanted.heat += heat
end

function LawRules.decay(wanted: Wanted, minutes: number)
	if minutes > 0 then
		wanted.heat = math.max(0, wanted.heat - LawRules.DecayPerMinute * minutes)
	end
end

function LawRules.level(wanted: Wanted): number
	local level = 0
	for i, threshold in LawRules.LevelAt do
		if wanted.heat >= threshold then
			level = i
		end
	end
	return level
end

function LawRules.canQualify(wizardLevel: number, trained: boolean): boolean
	return trained and wizardLevel >= LawRules.WatchMinLevel
end

function LawRules.canJoinWatch(onDuty: number, reserved: number): boolean
	return onDuty + reserved < LawRules.WatchCap
end

export type Item = { uid: string }

-- Splits a criminal's items at arrest.
function LawRules.confiscate(carried: { Item }, broughtUids: { [string]: boolean }): ({ Item }, { Item })
	local kept, taken = {}, {}
	for _, item in carried do
		if broughtUids[item.uid] then
			table.insert(kept, item)
		else
			table.insert(taken, item)
		end
	end
	return kept, taken
end

-- Bounty for an arrest. history[pairKey] = last paid time (os.time).
function LawRules.bounty(
	officerId: number,
	targetId: number,
	wantedLevel: number,
	now: number,
	history: { [string]: number }
): number
	local key = `{officerId}:{targetId}`
	local last = history[key]
	if last and now - last < LawRules.RepeatPairHours * 3600 then
		return 0
	end
	if wantedLevel <= 0 then
		return 0
	end
	history[key] = now
	return wantedLevel * LawRules.BountyPerLevel
end

-- 0.3 FB.17 (built 0.46): the arrest bounty is 30% of what was confiscated
-- (seized coins + the merchant value of seized items, which are destroyed),
-- capped by region tier. Nothing seized = nothing paid, so a bounty can
-- never mint gold the criminal didn't lose. LawRules.bounty still decides
-- whether this pair may be paid at all (repeat pairs, non-wanted targets).
LawRules.BountyShare = 0.3
LawRules.BountyCaps = table.freeze({ 150, 400, 1000, 2500 })

function LawRules.arrestBounty(confiscatedValue: number, tier: number): number
	if confiscatedValue ~= confiscatedValue or confiscatedValue <= 0 then
		return 0
	end
	local cap = LawRules.BountyCaps[math.clamp(math.floor(tier), 1, #LawRules.BountyCaps)]
	return math.min(math.floor(confiscatedValue * LawRules.BountyShare), cap)
end

-- Keeps a bounty history bounded (0.45 AE-SEC-004): entries past the
-- repeat window can't suppress anything and are dropped; then the oldest go
-- until at most `max` remain. Returns how many were dropped.
LawRules.MaxBountyPairs = 200
function LawRules.trimBountyHistory(history: { [string]: number }, now: number, max: number?): number
	local limit = max or LawRules.MaxBountyPairs
	local window = LawRules.RepeatPairHours * 3600
	local kept: { { key: string, at: number } } = {}
	local dropped = 0
	for key, at in history do
		if now - at >= window then
			history[key] = nil
			dropped += 1
		else
			table.insert(kept, { key = key, at = at })
		end
	end
	if #kept > limit then
		table.sort(kept, function(a, b)
			return a.at < b.at
		end)
		for i = 1, #kept - limit do
			history[kept[i].key] = nil
			dropped += 1
		end
	end
	return dropped
end

export type TerminalEvent = { kind: string, at: number }

-- One outcome from racing events (sorted by time, ties keep list order).
-- kinds: "Downed", "Revived", "Bleedout", "Phoenix", "Arrested",
-- "Extracted", "Died". Returns "Extracted" | "Arrested" | "Died" | nil.
function LawRules.terminalOutcome(events: { TerminalEvent }): string?
	local ordered = table.clone(events)
	for i, e in ordered do
		(e :: any)._i = i
	end
	table.sort(ordered, function(a: any, b: any)
		if a.at ~= b.at then
			return a.at < b.at
		end
		return a._i < b._i
	end)
	local phoenix, downed = false, false
	for _, e in ordered do
		if e.kind == "Phoenix" then
			phoenix = true
		elseif e.kind == "Downed" then
			downed = true
		elseif e.kind == "Revived" then
			downed = false
		elseif e.kind == "Extracted" and not downed then
			return "Extracted"
		elseif e.kind == "Arrested" and downed then
			return "Arrested"
		elseif e.kind == "Bleedout" and downed then
			return "Died"
		elseif e.kind == "Died" then
			if phoenix then
				phoenix = false -- one lethal hit prevented
			else
				return "Died"
			end
		end
	end
	return nil
end

return LawRules
