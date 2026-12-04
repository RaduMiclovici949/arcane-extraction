--!strict
-- 0.47 H02 unranked cups (Config/Social047.Cups). Pure, unit-tested.
-- A cup match is a series of DuelService 1v1 bouts between two consenting
-- wizards: first to ceil(bestOf / 2) knockouts wins. Only an authoritative
-- knockout (DuelService "defeated") decides a bout; a timeout or a duelist
-- leaving voids the match (no contest: nothing is recorded or granted).
-- Nothing is wagered and nothing is ever taken: the rules return facts only.
-- Recognition (the cup's title, once ever) needs `distinctWins` knockout
-- match wins against different accounts, never on a private server: a pair
-- that keeps meeting can't farm it (anti-collusion).

local Shared = game:GetService("ReplicatedStorage").Shared
local Maps = require(Shared.Config.Maps)
local Social = require(Shared.Config.Social047)

local TournamentRules = {}

export type Match = {
	cupId: string,
	a: number,
	b: number,
	wins: { [number]: number },
	bouts: number,
	state: "Live" | "Won" | "Void",
	winner: number?,
}

function TournamentRules.new(cupId: string, a: number, b: number): Match
	return { cupId = cupId, a = a, b = b, wins = { [a] = 0, [b] = 0 }, bouts = 0, state = "Live" }
end

function TournamentRules.needed(cup: Social.Cup): number
	return math.ceil(cup.bestOf / 2)
end

-- Records one finished bout. `winner` must be a side of the match and
-- `reason` "defeated" (a server knockout); anything else voids the match.
function TournamentRules.recordBout(match: Match, cup: Social.Cup, winner: number?, reason: string): Match
	if match.state ~= "Live" then
		return match
	end
	match.bouts += 1
	if reason ~= "defeated" or winner == nil or match.wins[winner] == nil then
		match.state = "Void"
		return match
	end
	match.wins[winner] += 1
	if match.wins[winner] >= TournamentRules.needed(cup) then
		match.state = "Won"
		match.winner = winner
	elseif match.bouts >= cup.bestOf then
		match.state = "Void" -- cannot happen with an odd bestOf; kept closed
	end
	return match
end

-- The Config/Maps gear-score bracket both scores fit in (the map board's
-- admission check), or nil.
function TournamentRules.bracketOf(scoreA: number, scoreB: number): string?
	if scoreA ~= scoreA or scoreB ~= scoreB then
		return nil
	end
	for _, mapId in Maps.Order do
		local band = Maps.ById[mapId].gearScore
		if scoreA >= band.min and scoreA <= band.max and scoreB >= band.min and scoreB <= band.max then
			return mapId
		end
	end
	return nil
end

-- Why two wizards may not enter this cup together (nil = they may).
export type Entry = { scoreA: number, scoreB: number }
function TournamentRules.entryProblem(cup: Social.Cup, entry: Entry): string?
	if cup.bracket and TournamentRules.bracketOf(entry.scoreA, entry.scoreB) == nil then
		return "Tournament.NotSameBracket"
	end
	return nil
end

-- Receipt keys (ReceiptService, kind Social.Tournament.ReceiptKind).
function TournamentRules.winKey(cupId: string, opponent: number): string
	return `cupwin:{cupId}:{math.floor(opponent)}`
end
function TournamentRules.titleKey(cupId: string): string
	return `cup:{cupId}`
end

-- Distinct opponents already beaten in this cup (from the save's receipts).
function TournamentRules.distinctWins(receipts: { [string]: any }, cupId: string): number
	local prefix = `cupwin:{cupId}:`
	local n = 0
	for key in receipts do
		if string.sub(key, 1, #prefix) == prefix then
			n += 1
		end
	end
	return n
end

-- What a won match earns the winner. `privateServer` = a private / reserved
-- server (never counts). `counted` = this opponent was already beaten in
-- this cup (a repeated pair adds nothing).
export type Credit = { countWin: boolean, title: boolean }
function TournamentRules.credit(
	match: Match,
	cup: Social.Cup,
	receipts: { [string]: any },
	privateServer: boolean,
	titleOwned: boolean
): Credit
	if match.state ~= "Won" or match.winner == nil or privateServer then
		return { countWin = false, title = false }
	end
	local winner = match.winner :: number
	local opponent = if winner == match.a then match.b else match.a
	if opponent == winner then
		return { countWin = false, title = false }
	end
	local already = receipts[TournamentRules.winKey(cup.id, opponent)] ~= nil
	local wins = TournamentRules.distinctWins(receipts, cup.id) + (if already then 0 else 1)
	return { countWin = not already, title = not titleOwned and wins >= cup.distinctWins }
end

return table.freeze(TournamentRules)
