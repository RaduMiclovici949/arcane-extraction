--!strict
-- Wanted levels in a map (Update 0.3 WP5). Inert while the CrimePolicy flag
-- is off. Rules: Util/LawRules (heat -> level 0..5, witnesses need range +
-- line of sight, decay). Sources today: turning Red (the reason's crime) and
-- killing while Red. Witnesses are the map's townsfolk and guards
-- (MapTags.Npc / MapTags.Guard) with a clear line of sight.
-- Replicates the Player attributes "Wanted" (0-5) and "WantedDistrict"
-- (last place a witness saw a crime; never the exact position).

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local LawRules = require(script.Parent.Parent.Parent.Util.LawRules)

local WantedService = {}

local StateService: any
local CombatService: any
local wanted: { [Player]: LawRules.Wanted } = {}

local function root(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Coarse district name for a position (quadrant of the map; never exact).
local function districtOf(position: Vector3): string
	local ns = if position.Z < 0 then "North" else "South"
	local ew = if position.X < 0 then "West" else "East"
	return `{ns}{ew}`
end

-- Did any townsfolk / guard see this position?
local function witnessed(position: Vector3, ignore: Instance?): boolean
	for _, tag in { MapTags.Npc, MapTags.Guard } do
		for _, npc in CollectionService:GetTagged(tag) do
			if npc:GetAttribute("Prop") then
				continue -- 0.46 destructible props and trial targets see nothing
			end
			local npcRoot = if npc:IsA("Model") then npc.PrimaryPart or npc:FindFirstChild("HumanoidRootPart") else npc
			if npcRoot and npcRoot:IsA("BasePart") then
				local offset = position - npcRoot.Position
				local distance = offset.Magnitude
				if distance <= LawRules.WitnessRange then
					local params = RaycastParams.new()
					params.FilterType = Enum.RaycastFilterType.Exclude
					params.FilterDescendantsInstances = { npc, ignore :: Instance }
					local hit = workspace:Raycast(npcRoot.Position, offset, params)
					if LawRules.canWitness(distance, hit == nil) then
						return true
					end
				end
			end
		end
	end
	return false
end

local function replicate(player: Player)
	local state = wanted[player]
	player:SetAttribute("Wanted", if state then LawRules.level(state) else 0)
	player:SetAttribute("WantedDistrict", if state then state.district else nil)
end

function WantedService:Report(player: Player, crime: string)
	if not FeatureFlags.isEnabled("CrimePolicy") then
		return
	end
	local state = wanted[player] or LawRules.newWanted()
	wanted[player] = state
	local position = root(player)
	local seenIn = if position and witnessed(position.Position, player.Character)
		then districtOf(position.Position)
		else nil
	LawRules.addCrime(state, crime, os.time(), seenIn)
	replicate(player)
end

function WantedService:GetLevel(player: Player): number
	local state = wanted[player]
	return if state then LawRules.level(state) else 0
end

function WantedService:Init(registry)
	StateService = registry.StateService
	CombatService = registry.CombatService
end

function WantedService:Start()
	if not FeatureFlags.isEnabled("CrimePolicy") then
		return
	end
	StateService:OnTurnedRed(function(player: Player, reason: string)
		local crime = if string.find(string.lower(reason), "sell") then "SellToMerchant" else "BreakIn"
		WantedService:Report(player, crime)
	end)
	CombatService:OnKilled(function(_humanoid, killer: Player?)
		if killer and StateService:IsRed(killer) then
			WantedService:Report(killer, "Kill")
		end
	end)
	task.spawn(function()
		while true do
			task.wait(60)
			for player, state in wanted do
				LawRules.decay(state, 1)
				replicate(player)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		wanted[player] = nil
	end)
end

return WantedService
