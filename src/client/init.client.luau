--!strict
-- Client entry point. Only boots controllers.
-- Loads Controllers/Common plus the folder for this place kind.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Loader = require(Shared:WaitForChild("Util"):WaitForChild("Loader"))
local PlaceInfo = require(Shared.Util:WaitForChild("PlaceInfo"))

local controllers = script:WaitForChild("Controllers")
Loader.run({ controllers:WaitForChild("Common"), controllers:FindFirstChild(PlaceInfo.kind()) })
