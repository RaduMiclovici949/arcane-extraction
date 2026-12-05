--!strict
-- 0.48 WP10 PX07-36 housing privacy (Social048; docs/audits/0.48/SOCIAL.md).
-- Owns nothing. The visit mode stays PropertyService's (Property.Visits) and
-- the one visit rule stays EstateRules.visitPreview; this service makes the
-- current answer hold over time:
--   * a Roblox block (either way, CommsService:Blocks) refuses a visit
--     (PropertyService:SetVisitGate);
--   * revocation: every SweepSeconds, a visitor standing on a lot whose owner
--     no longer lets them in (mode made stricter, a block, an unfriend) is
--     walked back to the square, kindly told why; the owner hears once.
-- Visitors never store, take or move anything (EstateRules; unchanged).
-- Off (Social048 false) = no gate and no sweep: the 0.47 behaviour.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local EstateRules = require(Shared.Util.EstateRules)
local Util = script.Parent.Parent.Parent.Util
local MovementGuard = require(Util.MovementGuard)

local HomeVisitGuardService = {}
HomeVisitGuardService.OptionalDependencies = { "CommsService" }

HomeVisitGuardService.SweepSeconds = 2 -- [DEFAULT] (0.48 autonomous design)

local DataService: any
local HouseService: any
local EstateService: any
local PropertyService: any
local CommsService: any
local Notify = Net.get("Notify")

local function enabled(): boolean
	return FeatureFlags.isEnabled("Social048")
end

local function blocked(a: Player, b: Player): boolean
	return CommsService ~= nil and CommsService:Blocks(a.UserId, b.UserId)
end

-- May `visitor` be on `owner`'s lot now? (exposed for tests)
function HomeVisitGuardService:Allowed(visitor: Player, owner: Player): boolean
	if visitor == owner then
		return true
	end
	if blocked(visitor, owner) then
		return false
	end
	local data = DataService:GetData(owner)
	local property = data and data.Property
	local mode = if property and EstateRules.validMode(property.Visits) then property.Visits else "Private"
	return EstateRules.visitPreview(mode, EstateService.RelationOf(visitor, owner), true).canEnter
end

local function onLot(plot: BasePart, position: Vector3): boolean
	local localPos = plot.CFrame:PointToObjectSpace(position)
	return math.abs(localPos.X) <= plot.Size.X / 2 and math.abs(localPos.Z) <= plot.Size.Z / 2
end

local function square(): Vector3
	local spawn = workspace:FindFirstChild("NeighborhoodSpawn", true)
	if spawn and spawn:IsA("BasePart") then
		return spawn.Position + Vector3.new(0, 4, 0)
	end
	return Vector3.new(0, 6, 0)
end

-- One pass over every owner's lot; returns how many visitors were moved.
function HomeVisitGuardService:Sweep(): number
	if not enabled() then
		return 0
	end
	local moved = 0
	for _, owner in Players:GetPlayers() do
		local plot = HouseService:GetPlot(owner)
		if plot then
			for _, visitor in Players:GetPlayers() do
				local root = visitor.Character and visitor.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if
					visitor ~= owner
					and root
					and onLot(plot, root.Position)
					and not HomeVisitGuardService:Allowed(visitor, owner)
				then
					local destination = square()
					MovementGuard.teleported(visitor, destination)
					root.CFrame = CFrame.new(destination)
					moved += 1
					Notify:FireClient(
						visitor,
						Text.format("Social.Home.Revoked", { DisplayName = owner.DisplayName }),
						"info",
						{ priority = "action", key = "social:home" }
					)
					Notify:FireClient(
						owner,
						Text.get("Social.Home.VisitorLeft"),
						"info",
						{ priority = "info", key = "social:home:owner" }
					)
				end
			end
		end
	end
	return moved
end

function HomeVisitGuardService:Init(registry)
	DataService = registry.DataService
	HouseService = registry.HouseService
	EstateService = registry.EstateService
	PropertyService = registry.PropertyService
	CommsService = registry.CommsService
end

function HomeVisitGuardService:Start()
	PropertyService:SetVisitGate(function(visitor: Player, owner: Player): string?
		if enabled() and blocked(visitor, owner) then
			return Text.get("Social.Home.Blocked")
		end
		return nil
	end)
	task.spawn(function()
		while true do
			task.wait(HomeVisitGuardService.SweepSeconds)
			HomeVisitGuardService:Sweep()
		end
	end)
end

return HomeVisitGuardService
