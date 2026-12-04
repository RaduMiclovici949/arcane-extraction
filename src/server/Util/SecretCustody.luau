--!strict
-- 0.47 E closure OB-E-21: a secret's artifact is never permanently
-- unreachable (founder FA-0.47-05). Pure rules; SecretCustodyService
-- (Common) and ExplorationService (Map) apply them.
--
-- A secret is solved ONCE per account (receipt discovery:<id> + durable
-- Quests.ItemClaims["CLAIM.<id>"]; the Atlas credit is never repeated). Its
-- items (SpecialLoot047.secretGrants: the reward + bound relics) are physical
-- expedition loot. When one of them is LOST (the run ends in death or arrest
-- with it in the bag, or it was left lying as an owner-reserved drop) and the
-- account holds no copy anywhere, the account is OWED that one item:
--   Quests.ItemClaims["RELOST.<itemId>"] = true
-- (the existing durable claim map, survives Ascension; no new save field).
-- Re-completing the secret's last step re-yields exactly the owed items the
-- account still does not hold, under the receipt reclaim:<secretId>:<runId>
-- (one re-yield per secret per run), and clears their owed marks in the same
-- step. So: one artifact per loss, never a duplicate while one is held, no
-- farming (a sale, trade, gift or salvage is not a loss: nothing is owed).
-- An owed mark is also cleared whenever the account holds the item again
-- (Sigil restoration, a trade in, a pickup). Extraction stays the way to keep it.
--
-- 0.47 E closure OB-E-24: a puzzle cache relic (SpecialLoot047 path
-- PuzzleCache) follows the same custody. It is found once per account at its
-- socket after its secret is solved (receipt acq:<source> + durable claim
-- CLAIM.<source>); a loss after that claim marks it owed, and the same
-- socket gives it back once per loss (receipt reclaim:<socket>:<runId>).
-- OB-E-25: drops still lying when their owner leaves the server are marked
-- before the final save (SecretCustodyService), since the 90 s release that
-- follows has no profile to mark.

local Shared = game:GetService("ReplicatedStorage").Shared
local Exploration = require(Shared.Config.Exploration047)
local ExploreRules = require(Shared.Util.ExploreRules)
local AcquisitionKeys = require(Shared.Util.AcquisitionKeys)
local SpecialLoot = require(script.Parent.SpecialLoot047)

local SecretCustody = {}

SecretCustody.OwedPrefix = "RELOST."
SecretCustody.ReceiptKind = "SecretReclaim"

local secretOfItem: { [string]: string } = {}
for secretId, secret in Exploration.SecretById do
	for _, itemId in SpecialLoot.secretGrants(secretId, secret.reward) do
		if not secretOfItem[itemId] then
			secretOfItem[itemId] = secretId
		end
	end
end
-- puzzle cache relic -> its entry (owed only after its own claim)
local puzzleOfItem: { [string]: SpecialLoot.PuzzleEntry } = {}
for _, entry in SpecialLoot.puzzleCaches() do
	assert(not secretOfItem[entry.id], `SecretCustody: {entry.id} has two custody sources`)
	secretOfItem[entry.id] = entry.requires
	puzzleOfItem[entry.id] = entry
end

-- Everything the secret yields (reward first, then its relics).
function SecretCustody.itemsOf(secretId: string): { string }
	local secret = Exploration.SecretById[secretId]
	return if secret then SpecialLoot.secretGrants(secretId, secret.reward) else {}
end

-- The secret an item comes from, or nil.
function SecretCustody.secretOf(itemId: string): string?
	return secretOfItem[itemId]
end

function SecretCustody.owedKey(itemId: string): string
	return SecretCustody.OwedPrefix .. itemId
end

function SecretCustody.reclaimKey(secretId: string, runId: string): string
	return `reclaim:{secretId}:{runId}`
end

local function claims(data: any, create: boolean): { [string]: any }?
	if type(data) ~= "table" or type(data.Quests) ~= "table" then
		return nil
	end
	if type(data.Quests.ItemClaims) ~= "table" then
		if not create then
			return nil
		end
		data.Quests.ItemClaims = {}
	end
	return data.Quests.ItemClaims
end

function SecretCustody.isOwed(data: any, itemId: string): boolean
	local map = claims(data, false)
	return map ~= nil and map[SecretCustody.owedKey(itemId)] == true
end

-- OB-E-24: the durable claim and the receipt of a puzzle cache's first find.
function SecretCustody.puzzleClaimKey(entry: SpecialLoot.PuzzleEntry): string
	return ExploreRules.claimKey(entry.acquisition)
end

function SecretCustody.puzzleReceipt(entry: SpecialLoot.PuzzleEntry): (string, string)
	local key, kind = AcquisitionKeys.forSource(entry.acquisition, 1)
	return key :: string, kind :: string
end

function SecretCustody.puzzleClaimed(data: any, entry: SpecialLoot.PuzzleEntry): boolean
	local map = claims(data, false)
	local receipts = type(data) == "table" and data.Receipts
	return (map ~= nil and map[SecretCustody.puzzleClaimKey(entry)] == true)
		or (type(receipts) == "table" and receipts[(SecretCustody.puzzleReceipt(entry))] ~= nil)
end

-- What a puzzle cache owes this searcher now: "first" (secret solved, never
-- claimed), "again" (claimed, then lost and held nowhere: one per loss) or
-- nil (nothing: the compartment stays an ordinary container for them).
function SecretCustody.puzzleDue(data: any, entry: SpecialLoot.PuzzleEntry, holds: (string) -> boolean): string?
	if not ExploreRules.solved(data, entry.requires) then
		return nil
	elseif not SecretCustody.puzzleClaimed(data, entry) then
		return "first"
	elseif SecretCustody.isOwed(data, entry.id) and not holds(entry.id) then
		return "again"
	end
	return nil
end

-- Inside the first find's claim: the durable once-per-account record.
function SecretCustody.recordPuzzleClaim(data: any, entry: SpecialLoot.PuzzleEntry)
	local map = claims(data, true)
	if map then
		map[SecretCustody.puzzleClaimKey(entry)] = true
		map[SecretCustody.owedKey(entry.id)] = nil
	end
end

-- Records the loss of `itemIds` (any ids; only secret items of a solved
-- secret the account no longer holds count). Returns the ids marked.
function SecretCustody.markLost(data: any, itemIds: { string }, holds: (string) -> boolean): { string }
	local marked: { string } = {}
	for _, itemId in itemIds do
		local secretId = secretOfItem[itemId]
		local puzzle = puzzleOfItem[itemId]
		if
			secretId
			and ExploreRules.solved(data, secretId)
			and (not puzzle or SecretCustody.puzzleClaimed(data, puzzle))
			and not holds(itemId)
		then
			local map = claims(data, true)
			if map and map[SecretCustody.owedKey(itemId)] ~= true then
				map[SecretCustody.owedKey(itemId)] = true
				table.insert(marked, itemId)
			end
		end
	end
	return marked
end

-- Clears the owed mark of every item the account holds again. Returns the
-- number cleared.
function SecretCustody.clearHeld(data: any, holds: (string) -> boolean): number
	local map = claims(data, false)
	if not map then
		return 0
	end
	local cleared = 0
	for key, value in table.clone(map) do
		if value == true and string.sub(key, 1, #SecretCustody.OwedPrefix) == SecretCustody.OwedPrefix then
			if holds(string.sub(key, #SecretCustody.OwedPrefix + 1)) then
				map[key] = nil
				cleared += 1
			end
		end
	end
	return cleared
end

-- The items of a solved secret the account may get again now: owed and
-- not held (`holds` covers every item location plus this run's reserved
-- drops). Empty for an unsolved secret (the first solve grants normally).
function SecretCustody.reclaimable(data: any, secretId: string, holds: (string) -> boolean): { string }
	local out: { string } = {}
	if not ExploreRules.solved(data, secretId) then
		return out
	end
	for _, itemId in SecretCustody.itemsOf(secretId) do
		if SecretCustody.isOwed(data, itemId) and not holds(itemId) then
			table.insert(out, itemId)
		end
	end
	return out
end

-- Inside the re-yield claim: the owed marks of what is given back go away.
function SecretCustody.settleOwed(data: any, itemIds: { string })
	local map = claims(data, false)
	if map then
		for _, itemId in itemIds do
			map[SecretCustody.owedKey(itemId)] = nil
		end
	end
end

return table.freeze(SecretCustody)
