--!strict
-- Client entry point. Only boots controllers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Loader = require(Shared:WaitForChild("Util"):WaitForChild("Loader"))
Loader.run(script:WaitForChild("Controllers"))
