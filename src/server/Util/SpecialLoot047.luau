--!strict
-- 0.47 E closure: special loot rules (founder FA-0.47-05, OB-C-01). Pure.
-- Data: Config/SpecialLoot047 (generated, one row per special item);
-- templates: Config/Items/Special047. Callers own delivery and receipts:
--   BossJackpot.bonus     jackpotOutcome: a share of a participant's jackpot
--                         outcome of the item's rarity becomes the boss's own
--                         item (Perfect Echo; the Wyrm's Skull for GDE.Boss.07
--                         challengers). The draw itself is untouched: the same
--                         Config/Jackpots "major" rates, the same one draw per
--                         eligible participant, so the aggregate Mythical /
--                         Divine rate of a boss never rises.
--   ExplorationService    secretGrants: the secret's own reward, then every
--                         relic bound to it (once per account, its receipt).
--   LootService           cacheRelic: one exceptional roll per refill at the
--                         relic's socket for the first searcher.
--   PuzzleCacheService    puzzleCache: the concealed find at a socket for a
--                         searcher who solved its secret (0.47 E closure
--                         OB-E-24; once per account, receipts and custody
--                         there).
--   Events (EV1, M.D05)   eventRelics: one exceptional roll per eligible
--                         contributor of a successful event.
-- An exceptional roll uses the FD46-02 rate (Config/Jackpots) of the item's
-- rarity at the row's `rate` source: never a new rate table. 0.47 H OB-G-24:
-- a Rare / Epic / Legendary relic (no jackpot rate for its rarity) rolls its
-- row's `chance`, the bible candidate chance of its B02 source.

local Shared = game:GetService("ReplicatedStorage").Shared
local SpecialLoot = require(Shared.Config.SpecialLoot047)
local Jackpots = require(Shared.Config.Jackpots)
local Items = require(Shared.Config.Items)

local Rules = {}

export type JackpotEntry = { id: string, rarity: string, share: number, challenge: boolean }
export type RollEntry = { id: string, rarity: string, rate: string, requires: string?, chance: number? }
-- socket = the planning socket (Exploration047 / B02), container = the live
-- SocketId the searched container carries (the same unless a retained
-- legacy container stands in for it)
export type PuzzleEntry = { id: string, socket: string, container: string, requires: string, acquisition: string }

local jackpotByBoss: { [string]: { JackpotEntry } } = {}
local bySecret: { [string]: { string } } = {}
local cacheBySocket: { [string]: RollEntry } = {}
local puzzleByContainer: { [string]: PuzzleEntry } = {}
local puzzleList: { PuzzleEntry } = {}
local byEvent: { [string]: { RollEntry } } = {}
local secretRewards: { [string]: string } = {}

for _, row in SpecialLoot.List do
	local template = Items[row.id]
	assert(template, `SpecialLoot047: no template for {row.id}`)
	local rarity = template.rarity or "Common"
	if row.path == "Jackpot" then
		local list = jackpotByBoss[row.source] or {}
		jackpotByBoss[row.source] = list
		table.insert(list, { id = row.id, rarity = rarity, share = row.share or 0, challenge = row.challenge == true })
	elseif row.path == "Secret" then
		if row.group == "SecretReward" then
			secretRewards[row.source] = row.id
		else
			local list = bySecret[row.source] or {}
			bySecret[row.source] = list
			table.insert(list, row.id)
		end
	elseif row.path == "Cache" then
		assert(not cacheBySocket[row.source], `SpecialLoot047: two relics at {row.source}`)
		cacheBySocket[row.source] =
			{ id = row.id, rarity = rarity, rate = row.rate or "legal", requires = row.requires, chance = row.chance }
	elseif row.path == "PuzzleCache" then
		assert(row.requires and row.acquisition, `SpecialLoot047: {row.id} needs requires + acquisition`)
		local container = row.container or row.source
		assert(not puzzleByContainer[container], `SpecialLoot047: two puzzle caches at {container}`)
		local entry = table.freeze({
			id = row.id,
			socket = row.source,
			container = container,
			requires = row.requires :: string,
			acquisition = row.acquisition :: string,
		})
		puzzleByContainer[container] = entry
		table.insert(puzzleList, entry)
	elseif row.path == "Event" then
		local list = byEvent[row.source] or {}
		byEvent[row.source] = list
		table.insert(list, { id = row.id, rarity = rarity, rate = row.rate or "legal", chance = row.chance })
	end
end
for _, list in bySecret do
	table.sort(list)
end
for container in puzzleByContainer do
	assert(not cacheBySocket[container], `SpecialLoot047: {container} is both a roll and a puzzle cache`)
end

-- Probability (0..1) of an exceptional roll of `rarity` at a Config/Jackpots source.
function Rules.chance(rarity: string, rate: string): number
	local rates = (Jackpots.Rates :: any)[rate]
	return if rates and rates[rarity] then rates[rarity] / 100 else 0
end

-- The probability of one exceptional roll of `entry` (its own bible chance
-- when its row has one, else the jackpot rate of its rarity).
function Rules.entryChance(entry: RollEntry): number
	if type(entry.chance) == "number" and entry.chance >= 0 and entry.chance <= 1 then
		return entry.chance
	end
	return Rules.chance(entry.rarity, entry.rate)
end

-- The boss's special entries (Perfect Echo, Wyrm's Skull), or an empty list.
function Rules.jackpotEntries(bossId: string): { JackpotEntry }
	return jackpotByBoss[bossId] or {}
end

-- What a participant's jackpot outcome `won` becomes at boss `bossId`. Only an
-- outcome of the special item's rarity is ever touched (one extra rng draw
-- then); nil stays nil, so the draw's hit rate is exactly the old one.
function Rules.jackpotOutcome(bossId: string, won: string?, challenger: boolean, rng: Random): string?
	if not won then
		return nil
	end
	local template = Items[won]
	local rarity = template and template.rarity
	for _, entry in Rules.jackpotEntries(bossId) do
		if entry.rarity == rarity and (challenger or not entry.challenge) then
			return if rng:NextNumber() < entry.share then entry.id else won
		end
	end
	return won
end

-- The relics bound to a secret (sorted), without its reward.
function Rules.secretRelics(secretId: string): { string }
	return bySecret[secretId] or {}
end

-- The secret's own authored reward (nil if the secret has none here).
function Rules.secretReward(secretId: string): string?
	return secretRewards[secretId]
end

-- Everything a solved secret grants, once per account: its reward first,
-- then its relics. `reward` = the secret's configured reward item.
function Rules.secretGrants(secretId: string, reward: string): { string }
	local out = { reward }
	for _, id in Rules.secretRelics(secretId) do
		table.insert(out, id)
	end
	return out
end

-- The relic of a cache socket, or nil.
function Rules.cacheEntry(socketId: string): RollEntry?
	return cacheBySocket[socketId]
end

-- One exceptional roll at a socket: the relic, or nil. `solved(secretId)`
-- answers whether the searcher solved a secret (the Mirror's condition).
function Rules.cacheRelic(socketId: string, rng: Random, solved: (string) -> boolean): string?
	local entry = cacheBySocket[socketId]
	if not entry or (entry.requires and not solved(entry.requires)) then
		return nil
	end
	return if rng:NextNumber() < Rules.entryChance(entry) then entry.id else nil
end

-- 0.47 E closure OB-E-24: the puzzle cache of a searched container (its
-- SocketId attribute), or nil.
function Rules.puzzleCache(containerSocketId: string): PuzzleEntry?
	return puzzleByContainer[containerSocketId]
end

-- Every puzzle cache (tests, custody).
function Rules.puzzleCaches(): { PuzzleEntry }
	return puzzleList
end

-- The relics an event source can give.
function Rules.eventEntries(source: string): { RollEntry }
	return byEvent[source] or {}
end

-- userId (string) -> relic for the winners among a successful event's
-- eligible contributors (duplicates rolled once).
function Rules.eventRelics(source: string, eligible: { number }, rng: Random): { [string]: string }
	local out: { [string]: string } = {}
	local entries = byEvent[source]
	if not entries then
		return out
	end
	local seen: { [number]: boolean } = {}
	for _, userId in eligible do
		if not seen[userId] then
			seen[userId] = true
			for _, entry in entries do
				if rng:NextNumber() < Rules.entryChance(entry) then
					out[tostring(userId)] = entry.id
					break
				end
			end
		end
	end
	return out
end

return table.freeze(Rules)
