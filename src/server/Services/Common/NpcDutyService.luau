--!strict
-- Runs the gameplay duties of the investigator, the gate guard and the duel
-- instructor (founder FD46-06, 0.46; rules and design notes: Util/NpcDuties).
-- AuthoredNpcServices.bind hands each of those NPCs here with its prompt
-- helper (work hours, loaded profile, not police).
--   investigator : case per expedition -> 3 owner-only clues -> fee + XP
--   gate guard   : nearest open Waygate; Red players near him raise the alarm
--   duel instructor : sparring list -> Dueling Grounds practice duel
-- Nothing here is saved: a case lives as long as its expedition.

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Regions = require(Shared.Config.Regions)
local Maps = require(Shared.Config.Maps)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local NpcDuties = require(Util.NpcDuties)
local Prompts = require(Util.Prompts)
local Build = require(Util.Build)
local MovementGuard = require(Util.MovementGuard)

local NpcDutyService = {}
NpcDutyService.OptionalDependencies = { "ConstableService", "DuelService" }

type Action = (verb: string, object: string, fn: (Player) -> ()) -> ProximityPrompt
type Case = {
	run: string,
	case: NpcDuties.Case,
	parts: { BasePart },
	found: { boolean },
	done: boolean,
}

local Notify = Net.get("Notify")
local DataService: any
local RaidService: any
local ProgressionService: any
local ConstableService: any
local DuelService: any
local rng = Random.new()
local cases: { [Player]: Case } = {}
local gateAlarmAt: { [Player]: number } = {}
local sparring: { number } = {}
local folder: Folder? = nil

local function rootOf(player: Player): BasePart?
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function runIdOf(player: Player): string?
	local data = DataService:GetData(player)
	return if data and data.Run and type(data.Run.Id) == "string" then data.Run.Id else nil
end

local function regionTier(): number
	local region = Regions.ByMapId[PlaceInfo.mapId() or Maps.Order[1]]
	return region and region.tier or 1
end

local function clueFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local made = Instance.new("Folder")
	made.Name = "CaseClues"
	made.Parent = workspace
	folder = made
	return made
end

local function clearCase(player: Player)
	local case = cases[player]
	cases[player] = nil
	if case then
		for _, part in case.parts do
			part:Destroy()
		end
	end
end

---------------------------------------------------------------------------
-- Investigator
---------------------------------------------------------------------------

local function ground(at: Vector3): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { clueFolder() }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	local hit = workspace:Raycast(at + Vector3.new(0, 30, 0), Vector3.new(0, -80, 0), params)
	return if hit then hit.Position + Vector3.new(0, 0.8, 0) else nil
end

-- Outdoor public places every map has: Waygates and townsfolk.
local function candidates(): { Vector3 }
	local out: { Vector3 } = {}
	local function near(position: Vector3)
		local angle = rng:NextNumber() * math.pi * 2
		local spot = ground(position + Vector3.new(math.cos(angle) * 7, 0, math.sin(angle) * 7))
		if spot then
			table.insert(out, spot)
		end
	end
	for _, part in CollectionService:GetTagged(MapTags.Channel) do
		if part:IsA("BasePart") then
			near(part.Position)
		end
	end
	for _, model in CollectionService:GetTagged(MapTags.Npc) do
		local root = model:IsA("Model") and not model:GetAttribute("Prop") and model.PrimaryPart
		if root then
			near(root.Position)
		end
	end
	return out
end

local function examine(player: Player, owner: Player, index: number)
	local case = cases[owner]
	if player ~= owner or not case then
		Notify:FireClient(
			player,
			"A clue for someone else's case. Constable Vale would not approve of meddling.",
			"info"
		)
		return
	end
	if case.found[index] then
		return
	end
	case.found[index] = true
	case.parts[index]:Destroy()
	local count = 0
	for _, found in case.found do
		if found then
			count += 1
		end
	end
	local done = if count >= #case.parts then " That's all of them: report to Constable Vale." else ""
	Notify:FireClient(player, `Clue {count}/{#case.parts}: {case.case.clues[index]}{done}`, "info")
end

local function openCase(player: Player, origin: Vector3, run: string)
	local case = NpcDuties.Cases[rng:NextInteger(1, #NpcDuties.Cases)]
	local spots = NpcDuties.pickSpots(candidates(), origin, rng :: any)
	if #spots == 0 then
		Notify:FireClient(player, 'Vale: "Quiet day. No cases worth your time."', "info")
		return
	end
	local record: Case = { run = run, case = case, parts = {}, found = {}, done = false }
	cases[player] = record
	for index, spot in spots do
		local part = Build.part(
			clueFolder(),
			"Clue",
			Vector3.new(1.2, 0.4, 1.2),
			CFrame.new(spot),
			Color3.fromRGB(120, 200, 255),
			Enum.Material.Neon
		)
		part.CanCollide = false
		part:SetAttribute("CaseOwner", player.UserId)
		local prompt = Prompts.create(part, {
			actionText = "Examine",
			objectText = `Clue ({player.DisplayName}'s case)`,
			maxDistance = 10,
			holdDuration = 1,
		})
		Prompts.onTriggered(prompt, function(by: Player)
			examine(by, player, index)
		end)
		record.parts[index] = part
		record.found[index] = false
	end
	local hint = NpcDuties.compass(origin, spots[1])
	Notify:FireClient(
		player,
		`Vale: "{case.title}. {case.intro} Find the {#spots} clues (glowing blue). Try {hint} of here first."`,
		"info"
	)
end

local function investigator(player: Player, origin: Vector3)
	local run = runIdOf(player)
	if not run or not RaidService:IsInRun(player) then
		Notify:FireClient(
			player,
			'Vale: "Cases are for wizards on an expedition. Come back with your boots on."',
			"info"
		)
		return
	end
	if cases[player] and cases[player].run ~= run then
		clearCase(player)
	end
	local case = cases[player]
	if not case then
		openCase(player, origin, run)
		return
	end
	if case.done then
		Notify:FireClient(player, 'Vale: "One case per expedition. Even detectives need sleep."', "info")
		return
	end
	local missing: Vector3? = nil
	local found = 0
	for index, ok in case.found do
		if ok then
			found += 1
		elseif not missing then
			missing = case.parts[index].Position
		end
	end
	if missing then
		Notify:FireClient(
			player,
			`Vale: "{found}/{#case.found} clues. The next one is {NpcDuties.compass(origin, missing)} of here."`,
			"info"
		)
		return
	end
	local tier = regionTier()
	if not RaidService:AddCarriedGold(player, NpcDuties.fee(tier)) then
		return
	end
	case.done = true
	ProgressionService:AddXP(player, NpcDuties.xp(tier), "Investigation")
	Notify:FireClient(
		player,
		`Vale: "{case.case.verdict}" Case closed: +{NpcDuties.fee(tier)} gold (extract to keep it).`,
		"good"
	)
end

---------------------------------------------------------------------------
-- Gate guard
---------------------------------------------------------------------------

local function alarm(player: Player, at: Vector3): boolean
	local now = os.clock()
	if not ConstableService or now - (gateAlarmAt[player] or -math.huge) < NpcDuties.GateAlarmCooldown then
		return false
	end
	gateAlarmAt[player] = now
	ConstableService:Alarm(at, player, "GateGuard")
	Notify:FireClient(player, 'Pike: "Halt! Wanted wizard at the gate!" He blows his whistle.', "bad")
	return true
end

local function directions(player: Player, origin: Vector3)
	if player:GetAttribute("RunState") == "Red" then
		alarm(player, origin)
		return
	end
	local root = rootOf(player)
	local from = if root then root.Position else origin
	local best: BasePart? = nil
	for _, part in CollectionService:GetTagged(MapTags.Channel) do
		if part:IsA("BasePart") and part:GetAttribute("Open") ~= false then
			if not best or (part.Position - from).Magnitude < (best.Position - from).Magnitude then
				best = part
			end
		end
	end
	if not best then
		Notify:FireClient(player, 'Pike: "Every Waygate is shut right now. Wait for one to open."', "info")
		return
	end
	local name = best:GetAttribute("ChannelName")
	local distance = math.floor((best.Position - from).Magnitude / 10 + 0.5) * 10
	Notify:FireClient(
		player,
		`Pike: "Nearest open Waygate: {if typeof(name) == "string" then name else "the Waygate"}, about {distance} studs {NpcDuties.compass(
			from,
			best.Position
		)}. Keep your hands where I can see them."`,
		"info"
	)
end

local function watchGate(model: Model)
	task.spawn(function()
		while model.Parent do
			task.wait(1)
			local root = model.PrimaryPart
			if root and model:GetAttribute("Activity") == "work" then
				for _, player in Players:GetPlayers() do
					local body = rootOf(player)
					if
						body
						and player:GetAttribute("RunState") == "Red"
						and (body.Position - root.Position).Magnitude <= NpcDuties.GateWatchRadius
					then
						alarm(player, root.Position)
					end
				end
			end
		end
	end)
end

---------------------------------------------------------------------------
-- Duel instructor
---------------------------------------------------------------------------

local function place(player: Player, at: Vector3, facing: Vector3)
	local root = rootOf(player)
	if root then
		MovementGuard.teleported(player, at)
		root.CFrame = CFrame.lookAt(at, Vector3.new(facing.X, at.Y, facing.Z))
	end
end

local function spar(player: Player, model: Model)
	if not DuelService or not DuelService:IsEnabled() then
		Notify:FireClient(player, 'Flint: "The Dueling Grounds are closed today. Practice your footwork."', "info")
		return
	end
	local partnerId, listed = NpcDuties.sparring(sparring, player.UserId)
	if not listed then
		Notify:FireClient(player, 'Flint: "Off the list. Come back when your wand stops shaking."', "info")
		return
	end
	local partner = partnerId and Players:GetPlayerByUserId(partnerId)
	if not partner then
		if partnerId then
			table.insert(sparring, player.UserId) -- they left: wait for the next one
		end
		Notify:FireClient(
			player,
			'Flint: "You\'re on the sparring list. The next wizard who signs up faces you. No prizes, no grudges."',
			"info"
		)
		return
	end
	local root = model.PrimaryPart :: BasePart
	local a = (root.CFrame * CFrame.new(-10, 0, -8)).Position
	local b = (root.CFrame * CFrame.new(10, 0, -8)).Position
	place(partner, a, b)
	place(player, b, a)
	if not DuelService:Begin(partner, player) then
		Notify:FireClient(player, 'Flint: "Not now: one of you is busy."', "bad")
		Notify:FireClient(partner, 'Flint: "Not now: one of you is busy."', "bad")
	end
end

---------------------------------------------------------------------------
-- Binding
---------------------------------------------------------------------------

-- Called by AuthoredNpcServices.bind for the three roles in NpcDuties.Roles.
function NpcDutyService:Bind(model: Model, role: string, action: Action)
	local duty = NpcDuties.Roles[role]
	local root = model.PrimaryPart
	if not duty or not root then
		return
	end
	model:SetAttribute("NpcDuty", duty)
	if duty == "Investigation" then
		action("Ask about a case", "Investigator", function(player)
			investigator(player, root.Position)
		end)
	elseif duty == "Gate" then
		action("Ask for directions", "Gate guard", function(player)
			directions(player, root.Position)
		end)
		watchGate(model)
	elseif duty == "Sparring" then
		action("Sparring list", "Duel instructor", function(player)
			spar(player, model)
		end)
	end
end

function NpcDutyService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
	ProgressionService = registry.ProgressionService
	ConstableService = registry.ConstableService
	DuelService = registry.DuelService
end

function NpcDutyService:Start()
	RaidService:OnRunEnded(function(player: Player)
		clearCase(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		clearCase(player)
		gateAlarmAt[player] = nil
		local at = table.find(sparring, player.UserId)
		if at then
			table.remove(sparring, at)
		end
	end)
end

return NpcDutyService
