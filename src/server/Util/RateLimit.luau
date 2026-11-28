--!strict
-- Per-player request cooldown, the "rate limit" step of every remote handler
-- (CLAUDE.md rule 5). One limiter per remote:
--
--   local canRequest = RateLimit.new(0.3)
--   ...
--   if not canRequest(player) then return end
--
-- Entries are cleaned up when players leave.

local Players = game:GetService("Players")

local RateLimit = {}

function RateLimit.new(cooldown: number): (Player) -> boolean
	local last: { [Player]: number } = {}
	Players.PlayerRemoving:Connect(function(player)
		last[player] = nil
	end)
	return function(player: Player): boolean
		local now = os.clock()
		if now - (last[player] or 0) < cooldown then
			return false
		end
		last[player] = now
		return true
	end
end

return RateLimit
