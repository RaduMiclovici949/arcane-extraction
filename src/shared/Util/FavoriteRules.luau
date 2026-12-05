--!strict
-- 0.48 WP06 personal favorites (PX04-35 / 48 / 51; C-OWN `Experience.Favorites`).
-- Pure: FavoriteService decides with it, the client shows the same marks.
--
-- A favorite is a MARK, nothing else:
--   * an item uid the player holds anywhere (stash, equipped, bag, vault,
--     pouch, chests, recovery inbox), or
--   * "Feat:<achievementId>" for an earned collection achievement.
-- It never protects an item from loss: death, arrest and settlement ignore it
-- (PX04-51); it only adds a confirmation before a voluntary sale, salvage,
-- study or trade (ItemCard.warnings) and keeps the item out of bulk sales
-- (ItemCard.bulkProtected). A uid that is no longer held is pruned on load.

local FavoriteRules = {}

FavoriteRules.Max = 200 -- [DEFAULT] (0.48 autonomous design) marks per profile
FavoriteRules.FeatPrefix = "Feat:"

export type Reason = "Malformed" | "NotHeld" | "Limit"

-- A key the remote may carry (types + range only; ownership is checked later).
function FavoriteRules.wellFormed(key: any): boolean
	return type(key) == "string" and #key >= 1 and #key <= 80 and string.find(key, "^[%w%-%._:]+$") ~= nil
end

local function count(favorites: { [string]: boolean }): number
	local n = 0
	for _ in favorites do
		n += 1
	end
	return n
end
FavoriteRules.count = count

-- Is `key` something this player may mark right now?
--   held  = uids held anywhere; earned = achievement ids earned
function FavoriteRules.eligible(key: string, held: { [string]: boolean }, earned: { [string]: boolean }): boolean
	if string.sub(key, 1, #FavoriteRules.FeatPrefix) == FavoriteRules.FeatPrefix then
		return earned[string.sub(key, #FavoriteRules.FeatPrefix + 1)] == true
	end
	return held[key] == true
end

-- Sets or clears one mark. Clearing never needs eligibility (a stale mark can
-- always be removed). Returns ok + reason when refused.
function FavoriteRules.set(
	favorites: { [string]: boolean },
	key: any,
	on: boolean,
	held: { [string]: boolean },
	earned: { [string]: boolean }
): (boolean, Reason?)
	if not FavoriteRules.wellFormed(key) then
		return false, "Malformed"
	end
	if not on then
		favorites[key] = nil
		return true, nil
	end
	if not FavoriteRules.eligible(key, held, earned) then
		return false, "NotHeld"
	end
	if not favorites[key] and count(favorites) >= FavoriteRules.Max then
		return false, "Limit"
	end
	favorites[key] = true
	return true, nil
end

-- Removes every mark whose item / achievement the player no longer has.
-- Returns how many were removed.
function FavoriteRules.prune(
	favorites: { [string]: boolean },
	held: { [string]: boolean },
	earned: { [string]: boolean }
): number
	local stale: { string } = {}
	for key, value in favorites do
		if value ~= true or not FavoriteRules.wellFormed(key) or not FavoriteRules.eligible(key, held, earned) then
			table.insert(stale, key)
		end
	end
	for _, key in stale do
		favorites[key] = nil
	end
	return #stale
end

-- Sorted list for the client snapshot.
function FavoriteRules.list(favorites: { [string]: boolean }): { string }
	local out: { string } = {}
	for key, value in favorites do
		if value == true then
			table.insert(out, key)
		end
	end
	table.sort(out)
	return out
end

return table.freeze(FavoriteRules)
