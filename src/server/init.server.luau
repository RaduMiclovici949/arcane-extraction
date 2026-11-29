--!strict
-- Server entry point. This file should never grow: it only boots services.
-- Loads Services/Common plus the folder for this place kind (Tavern, Map, Neighborhood).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

require(Shared:WaitForChild("Net")) -- create remotes before anything else

local Loader = require(Shared.Util.Loader)
local PlaceInfo = require(Shared.Util.PlaceInfo)

local services = script:WaitForChild("Services")
print(`[Server] Booting as {PlaceInfo.kind()}`)
require(script:WaitForChild("Util"):WaitForChild("BootGuard")).install() -- failed boot = no gameplay
local _, report = Loader.run(
	{ services:WaitForChild("Common"), services:FindFirstChild(PlaceInfo.kind()) },
	{ critical = true, label = "Server" }
)
print(`[Server] {report.state} ({#report.order} services)`)
