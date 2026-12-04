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

local Shared = game:GetService("ReplicatedStorage").Shared
local Exploration = require(Shared.Config.Exploration047)
local ExploreRules = require(Shared.Util.ExploreRules)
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

-- Records the loss of `itemIds` (any ids; only secret items of a solved
-- secret the account no longer holds count). Returns the ids marked.
function SecretCustody.markLost(data: any, itemIds: { string }, holds: (string) -> boolean): { string }
	local marked: { string } = {}
	for _, itemId in itemIds do
		local secretId = secretOfItem[itemId]
		if secretId and ExploreRules.solved(data, secretId) and not holds(itemId) then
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
