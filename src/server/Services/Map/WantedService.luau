--!strict
-- Wanted levels in a map (Update 0.3 WP5). Inert while the CrimePolicy flag
-- is off. Rules: Util/LawRules (heat -> level 0..5, witnesses need range +
-- line of sight, decay). Sources today: turning Red (the reason's crime) and
-- killing while Red. Witnesses are the map's townsfolk and guards
-- (MapTags.Npc / MapTags.Guard) with a clear line of sight.
-- Replicates the Player attributes "Wanted" (0-5) and "WantedDistrict"
-- (last place a witness saw a crime; never the exact position).
-- 0.46 M4.6: witnesses re-check Red wizards every few seconds (fresh
-- evidence); "WantedDistrict" + "WantedLastKnown" (grid-snapped) clear once
-- the evidence is older than LawRules.MarkerSeconds.

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local LawRules = require(script.Parent.Parent.Parent.Util.LawRules)
local Watch = require(Shared.Config.Watch)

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
	local fresh = state ~= nil and LawRules.markerActive(state, os.time())
	player:SetAttribute("Wanted", if state then LawRules.level(state) else 0)
	player:SetAttribute("WantedDistrict", if state and fresh then state.district else nil)
	player:SetAttribute("WantedLastKnown", if state and fresh then state.lastKnown else nil)
end

-- 0.46 GC.B.18: the posted bounty board: one row per district with a fresh
-- sighting (count + highest level). Never names or exact positions.
type BoardRow = { district: string, count: number, level: number }
function WantedService:Board(): { BoardRow }
	local rows: { [string]: BoardRow } = {}
	local now = os.time()
	for player, state in wanted do
		local level = LawRules.level(state)
		if level > 0 and state.district and LawRules.markerActive(state, now) and StateService:IsRed(player) then
			local district = state.district :: string
			local row: BoardRow = rows[district] or { district = district, count = 0, level = 0 }
			rows[district] = row
			row.count += 1
			row.level = math.max(row.level, level)
		end
	end
	local list: { BoardRow } = {}
	for _, row in rows do
		table.insert(list, row)
	end
	table.sort(list, function(a, b)
		return a.district < b.district
	end)
	return list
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
	if seenIn and position then
		LawRules.sighted(state, seenIn, os.time(), position.Position)
	end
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
		-- 0.46 M4.6: fresh sightings of Red wizards; stale markers fade
		while true do
			task.wait(Watch.SightingInterval)
			for player, state in wanted do
				local position = root(player)
				if position and StateService:IsRed(player) and witnessed(position.Position, player.Character) then
					LawRules.sighted(state, districtOf(position.Position), os.time(), position.Position)
				end
				replicate(player)
			end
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
