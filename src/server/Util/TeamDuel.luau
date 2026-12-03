--!strict
-- Team duels at the Dueling Grounds (0.46 M11.3). Pure, unit-tested.
-- Two sides of equal size (1, 2 or 3 user ids, no one on both). A duelist
-- whose health would drop to 0 is knocked out (kept at 1 HP, can't be hit or
-- hit back); when every member of one side is out, the other side wins.
-- Practice only: the service grants nothing.

local TeamDuel = {}

export type Match = {
	sides: { { number } },
	sideOf: { [number]: number },
	out: { [number]: boolean },
}

function TeamDuel.valid(a: { number }, b: { number }, sizes: { number }): (boolean, string?)
	if #a ~= #b then
		return false, "both sides need the same number of wizards"
	end
	if #a ~= 1 and not table.find(sizes, #a) then
		return false, "only 1v1, 2v2 or 3v3"
	end
	local seen: { [number]: boolean } = {}
	for _, list in { a, b } do
		for _, userId in list do
			if seen[userId] then
				return false, "a wizard can't be on both sides"
			end
			seen[userId] = true
		end
	end
	return true, nil
end

function TeamDuel.new(a: { number }, b: { number }): Match
	local match: Match = { sides = { table.clone(a), table.clone(b) }, sideOf = {}, out = {} }
	for side, list in match.sides do
		for _, userId in list do
			match.sideOf[userId] = side
		end
	end
	return match
end

-- May `source` hurt `victim` in this match?
function TeamDuel.opponents(match: Match, source: number, victim: number): boolean
	local a, b = match.sideOf[source], match.sideOf[victim]
	return a ~= nil and b ~= nil and a ~= b and not match.out[source] and not match.out[victim]
end

-- Knocks `userId` out. Returns the winning side once a side is all out.
function TeamDuel.knockOut(match: Match, userId: number): number?
	local side = match.sideOf[userId]
	if not side then
		return nil
	end
	match.out[userId] = true
	for _, member in match.sides[side] do
		if not match.out[member] then
			return nil
		end
	end
	return if side == 1 then 2 else 1
end

-- Removes a player who left: their side loses if nobody is left standing.
function TeamDuel.leave(match: Match, userId: number): number?
	return TeamDuel.knockOut(match, userId)
end

return table.freeze(TeamDuel)
