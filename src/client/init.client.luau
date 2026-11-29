--!strict
-- Client entry point. Only boots controllers.
-- Loads Controllers/Common plus the folder for this place kind.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Loader = require(Shared:WaitForChild("Util"):WaitForChild("Loader"))
local PlaceInfo = require(Shared.Util:WaitForChild("PlaceInfo"))

local controllers = script:WaitForChild("Controllers")
-- Client controllers are display + intent: one failing doesn't stop the rest (Degraded).
Loader.run(
	{ controllers:WaitForChild("Common"), controllers:FindFirstChild(PlaceInfo.kind()) },
	{ critical = false, label = "Client" }
)
