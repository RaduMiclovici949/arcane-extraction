--!strict
-- Waygate camping (0.46 GC.A.16; Config/Camping, Util/CampingRules). Inert
-- while the LivingNpcs flag is off. A player in a run who lingers by a
-- Waygate without extracting, or stands still farming near one, draws an NPC
-- investigation: nearby guards come to look (a noise, never a sighting) and
-- the camper gets a legal prompt. Only a Red camper gets law pressure (the
-- constables are called). Nobody is forced to extract, and guards still only
-- chase Red players, so neutrals are never hurt.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Camping = require(Shared.Config.Camping)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local CampingRules = require(script.Parent.Parent.Parent.Util.CampingRules)

local WaygateWatchService = {}
WaygateWatchService.OptionalDependencies = { "ConstableService" }

local RaidService: any
local StateService: any
local ExtractionService: any
local AIService: any
local ConstableService: any
local Notify = Net.get("Notify")
local trackers: { [Player]: CampingRules.Tracker } = {}

local function nearestGate(position: Vector3): (number, Vector3?)
	local best, at = math.huge, nil
	for _, part in CollectionService:GetTagged(MapTags.Channel) do
		if part:IsA("BasePart") then
			local d = (part.Position - position).Magnitude
			if d < best then
				best, at = d, part.Position
			end
		end
	end
	return best, at
end

-- The response (exposed for tests through the service).
function WaygateWatchService:Respond(player: Player, gate: Vector3)
	AIService:Hear(gate, Camping.HearRadius, nil)
	Notify:FireClient(player, Text.get("WaygateWatch.AWaygateWardenAsks"), "info")
	if StateService:IsRed(player) and ConstableService then
		ConstableService:Alarm(gate, player, "a thief lurking by a Waygate")
	end
end

function WaygateWatchService:Init(registry)
	RaidService = registry.RaidService
	StateService = registry.StateService
	ExtractionService = registry.ExtractionService
	AIService = registry.AIService
	ConstableService = registry.ConstableService
end

function WaygateWatchService:Start()
	Players.PlayerRemoving:Connect(function(player)
		trackers[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(Camping.TickSeconds)
			if FeatureFlags.isEnabled("LivingNpcs") then
				local now = os.clock()
				for _, player in Players:GetPlayers() do
					local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if root and RaidService:IsInRun(player) and not StateService:IsPolice(player) then
						local tracker = trackers[player] or CampingRules.new()
						trackers[player] = tracker
						local distance, gate = nearestGate(root.Position)
						if
							gate
							and CampingRules.step(
								tracker,
								Camping,
								Camping.TickSeconds,
								distance,
								root.Position.X,
								root.Position.Z,
								now,
								ExtractionService:IsChanneling(player)
							)
						then
							WaygateWatchService:Respond(player, gate)
						end
					else
						trackers[player] = nil
					end
				end
			end
		end
	end)
end

return WaygateWatchService
