--!strict
-- Cached Roblox friendship checks for privacy rules (0.46 FD42.55). The
-- Roblox call yields and can fail; a failure counts as "not friends" (the
-- stricter answer), and results are cached for a few minutes.

local Friends = {}

Friends.CacheSeconds = 300

local cache: { [string]: { at: number, value: boolean } } = {}

function Friends.are(player: Player, otherUserId: number): boolean
	if player.UserId == otherUserId then
		return true
	end
	local low, high = math.min(player.UserId, otherUserId), math.max(player.UserId, otherUserId)
	local key = `{low}:{high}`
	local hit = cache[key]
	if hit and os.clock() - hit.at < Friends.CacheSeconds then
		return hit.value
	end
	local ok, value = pcall(function()
		return player:IsFriendsWith(otherUserId)
	end)
	local result = ok and value == true
	cache[key] = { at = os.clock(), value = result }
	return result
end

return Friends
