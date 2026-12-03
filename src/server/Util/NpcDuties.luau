--!strict
-- Gameplay duties of three authored NPCs that had only dialogue (founder
-- FD46-06, 0.46; design: Claude 0.46 under the delegated creative
-- authority). Pure rules; NpcDutyService runs them.
--
--   investigator (H.N18 Constable Iris Vale): a case per expedition. She
--     names a small mystery, three clues appear around town (only the case
--     holder can examine them), and reporting back with all three pays a
--     legal fee in expedition gold (banked only on extraction) plus XP.
--     The fee is the approved legal courier base payout for the region's
--     tier (FINAL_BALANCE §3: 40 / 100 / 220 / 400 gold).
--   gate guard (H.N19 Constable Dorian Pike): directions to the nearest open
--     Waygate, and he actually guards his gate: a wanted (Red) player who
--     comes close or asks him for anything sets off the Watch alarm.
--   duel instructor (T.N9 Rowan Flint): keeps the Tavern sparring list.
--     Two wizards on it are placed on the Dueling Grounds marks and start a
--     practice duel (DuelService rules: no rewards, nothing at stake).

local NpcDuties = {}

NpcDuties.Roles = table.freeze({
	investigator = "Investigation",
	["gate guard"] = "Gate",
	["duel instructor"] = "Sparring",
})

-- FINAL_BALANCE §3 legal courier base payout per tier; XP is Claude 0.46.
NpcDuties.CaseFee = table.freeze({ 40, 100, 220, 400 })
NpcDuties.CaseXp = table.freeze({ 40, 80, 140, 220 })
NpcDuties.CluesPerCase = 3
NpcDuties.ClueSpacing = 30 -- studs between clues (and from the investigator)
NpcDuties.GateWatchRadius = 14
NpcDuties.GateAlarmCooldown = 60

export type Case = { id: string, title: string, intro: string, clues: { string }, verdict: string }

NpcDuties.Cases = table.freeze({
	table.freeze({
		id = "MissingLedger",
		title = "The Missing Ledger",
		intro = "The mayor's ledger walked off by itself. Ledgers do not do that. Usually.",
		clues = table.freeze({
			"Ink smudges on a fence post, in the shape of a very small hoof.",
			"A torn page: 'Carrots owed: 214'.",
			"Hay, chewed in a suspiciously businesslike manner.",
		}),
		verdict = "The miller's goat has been keeping the books. Honestly, better than the mayor.",
	}),
	table.freeze({
		id = "PieThief",
		title = "The Vanishing Pies",
		intro = "Three pies cooled on a sill. Now there are none, and the baker is inconsolable.",
		clues = table.freeze({
			"Crumbs leading in a perfect spiral. Someone was showing off.",
			"A broom bristle, singed: a low, fast flight.",
			"A note: 'Sorry. They smelled magical. - an apprentice'.",
		}),
		verdict = "An apprentice with a broom and no self-control. I'll have them bake the next batch.",
	}),
	table.freeze({
		id = "HowlingWell",
		title = "The Howling Well",
		intro = "The old well howls at night. The villagers want it exorcised. I want facts.",
		clues = table.freeze({
			"A draught of cold air from a crack in the cobbles.",
			"Scratch marks: claws, but polite ones.",
			"A pile of socks. Many socks. Nobody's socks.",
		}),
		verdict = "A lost wind spirit collecting socks. Harmless. I've asked it to howl more quietly.",
	}),
	table.freeze({
		id = "BorrowedBroom",
		title = "The Borrowed Broom",
		intro = "A constable's broom was 'borrowed'. Constable Pike is very upset. Please don't tell him I laughed.",
		clues = table.freeze({
			"Hoof... no, boot prints. Size small, stride proud.",
			"A ribbon tied to a lamppost, like a racing marker.",
			"A chalk scoreboard: 'Pike 0 - Kids 3'.",
		}),
		verdict = "The village children were racing it. I've returned it. The scoreboard stays.",
	}),
} :: { Case })

function NpcDuties.fee(regionTier: number): number
	return NpcDuties.CaseFee[math.clamp(math.floor(regionTier), 1, 4)]
end

function NpcDuties.xp(regionTier: number): number
	return NpcDuties.CaseXp[math.clamp(math.floor(regionTier), 1, 4)]
end

-- Picks `count` clue spots from candidate positions: each at least
-- `spacing` from the others and from `origin`. Fewer when the map has fewer.
function NpcDuties.pickSpots(
	candidates: { Vector3 },
	origin: Vector3,
	rng: { NextNumber: (any) -> number },
	count: number?,
	spacing: number?
): { Vector3 }
	local want = count or NpcDuties.CluesPerCase
	local gap = spacing or NpcDuties.ClueSpacing
	local pool = table.clone(candidates)
	local picked: { Vector3 } = {}
	while #picked < want and #pool > 0 do
		local index = math.floor(rng:NextNumber() * #pool) + 1
		local spot = table.remove(pool, index) :: Vector3
		local ok = (spot - origin).Magnitude >= gap
		for _, other in picked do
			if (spot - other).Magnitude < gap then
				ok = false
			end
		end
		if ok then
			table.insert(picked, spot)
		end
	end
	return picked
end

local COMPASS = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" }

-- Direction from `from` to `to` in words (north = -Z, east = +X).
function NpcDuties.compass(from: Vector3, to: Vector3): string
	local d = to - from
	local angle = math.deg(math.atan2(d.X, -d.Z)) % 360
	return COMPASS[math.floor((angle + 22.5) / 45) % 8 + 1]
end

-- Sparring list: adding a player who is already on it takes them off.
-- Returns the partner when a pair is complete (both leave the list).
function NpcDuties.sparring(list: { number }, userId: number): (number?, boolean)
	local at = table.find(list, userId)
	if at then
		table.remove(list, at)
		return nil, false
	end
	if #list > 0 then
		return table.remove(list, 1), true
	end
	table.insert(list, userId)
	return nil, true
end

return table.freeze(NpcDuties)
