--!strict
-- Keeps a server whose boot failed out of play (0.25 WP2). Installed by
-- init.server before the Loader runs.
--   * Publishes the boot state as ReplicatedStorage attribute "ServerLifecycle".
--   * On failure: logs every failure, destroys every remote (no handler can
--     serve a request any more), kicks everyone in the server and
--     everyone who joins later. DataService never loads profiles on a failed
--     server (it waits for Lifecycle.whenReady), so no save is touched.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Lifecycle = require(ReplicatedStorage.Shared.Util.Lifecycle)

local BootGuard = {}

local KICK_MESSAGE = "This server failed to start. Please rejoin to get a new server. Your progress is safe."

function BootGuard.install()
	ReplicatedStorage:SetAttribute("ServerLifecycle", "Booting")
	Lifecycle.whenReady(function()
		ReplicatedStorage:SetAttribute("ServerLifecycle", Lifecycle.state())
	end)
	Lifecycle.onFailed(function(failures)
		ReplicatedStorage:SetAttribute("ServerLifecycle", "Failed")
		for _, failure in failures do
			warn(`[BootGuard] boot failure: {failure.module}:{failure.phase}: {failure.message}`)
		end
		-- Isolation (0.25 corrective M02 round 2): handlers that a failed or
		-- late Start already connected can't serve anything once every remote is
		-- destroyed (Destroy disconnects all connections).
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		if remotes then
			for _, remote in remotes:GetChildren() do
				remote:Destroy()
			end
		end
		Players.PlayerAdded:Connect(function(player)
			player:Kick(KICK_MESSAGE)
		end)
		for _, player in Players:GetPlayers() do
			player:Kick(KICK_MESSAGE)
		end
	end)
end

return BootGuard
