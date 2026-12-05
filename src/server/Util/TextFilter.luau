--!strict
-- 0.48 WP10 PX07-37: Roblox text filtering for player-editable text. Fail
-- closed: when Roblox can't filter (error, empty result, no service), the
-- text is refused (nil), never shown unfiltered. Yields (a Roblox web call);
-- call it from a request handler, never from Init.
--   forUser(text, fromUserId, toUserId?)  text shown only to one user (the
--                                         writer by default): saved search names
--   forBroadcast(text, fromUserId)        text other players can see
-- The service is injectable for tests (TextFilter.service = fake).

local TextFilter = {}

TextFilter.service = nil :: any -- nil = game:GetService("TextService")

local function filtered(text: string, fromUserId: number): any?
	if type(text) ~= "string" or text == "" then
		return nil
	end
	local service = TextFilter.service or game:GetService("TextService")
	local ok, result = pcall(function()
		return service:FilterStringAsync(text, fromUserId, Enum.TextFilterContext.PrivateChat)
	end)
	return if ok then result else nil
end

function TextFilter.forUser(text: string, fromUserId: number, toUserId: number?): string?
	local result = filtered(text, fromUserId)
	if not result then
		return nil
	end
	local ok, out = pcall(function()
		return result:GetNonChatStringForUserAsync(toUserId or fromUserId)
	end)
	return if ok and type(out) == "string" and out ~= "" then out else nil
end

function TextFilter.forBroadcast(text: string, fromUserId: number): string?
	local result = filtered(text, fromUserId)
	if not result then
		return nil
	end
	local ok, out = pcall(function()
		return result:GetNonChatStringForBroadcastAsync()
	end)
	return if ok and type(out) == "string" and out ~= "" then out else nil
end

return TextFilter
