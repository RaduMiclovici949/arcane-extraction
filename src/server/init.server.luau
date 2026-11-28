--!strict
-- Server entry point. This file should never grow: it only boots services.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

require(Shared:WaitForChild("Net")) -- create remotes before anything else

local Loader = require(Shared.Util.Loader)
Loader.run(script:WaitForChild("Services"))
