--!strict
-- Refuses to boot with invalid configuration (Update 0.3 WP1).
-- Init runs Util/ConfigCheck; any problem fails Init, which fails the server
-- boot (Shared/Util/Loader critical mode): nothing Starts, no profile loads,
-- players are kicked by Util/BootGuard. Every problem is in the error text.

local ConfigCheck = require(script.Parent.Parent.Parent.Util.ConfigCheck)

local ConfigCheckService = {}

function ConfigCheckService:Init(_registry)
	local problems = ConfigCheck.run(ConfigCheck.sources())
	if #problems > 0 then
		error(`Invalid configuration ({#problems} problems):\n  {table.concat(problems, "\n  ")}`)
	end
end

function ConfigCheckService:Start() end

return ConfigCheckService
