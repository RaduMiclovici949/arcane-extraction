--!strict
-- Practice Yard trials (0.46 GC.E.4; Config/Trials, Util/TrialRules): a
-- movement / broom course and a spell trial next to the training dummies.
-- Practice only: no XP, gold, mastery, items or saved data; the server times
-- each run and keeps the session's best time per trial.
--   RequestTrial("Course" | "SpellTrial" | "Stop") near a Practice Yard
--     dummy stand (needs a Practice Yard, like the practice loadout)
--   -> TrialState({ kind, goal, progress, endsAt, best, result? }) to that player
-- Course rings are passed when the server sees your character inside the next
-- ring. Spell trial targets are hit by your own spells (CombatService); they
-- never die (no kill credit) and only the owner's hits count.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Trials = require(Shared.Config.Trials)
local Text = require(Shared.Util.Text)
local DisplayNames = require(Shared.Util.DisplayNames)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Build = require(Util.Build)
local RateLimit = require(Util.RateLimit)
local TrialRules = require(Util.TrialRules)

local TrialService = {}

local BuildingService: any
local CombatService: any

local Notify = Net.get("Notify")
local State = Net.get("TrialState")
local canRequest = RateLimit.new(1)

type Active = { run: TrialRules.Run, folder: Folder, targets: { [Model]: boolean }?, rings: { BasePart }? }
local active: { [Player]: Active } = {}
local best: { [Player]: { [string]: number } } = {}

local function rootOf(player: Player): BasePart?
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function standNear(player: Player): BasePart?
	local root = rootOf(player)
	if not root then
		return nil
	end
	for _, stand in CollectionService:GetTagged(MapTags.PracticeDummy) do
		if stand:IsA("BasePart") and (stand.Position - root.Position).Magnitude <= Trials.StartRange then
			return stand
		end
	end
	return nil
end

local function send(player: Player, result: string?, time: number?)
	local entry = active[player]
	local run = entry and entry.run
	State:FireClient(player, {
		kind = run and run.kind,
		goal = run and run.goal,
		progress = run and run.progress,
		endsAt = run and (workspace:GetServerTimeNow() + (run.limit - (os.clock() - run.startedAt))),
		best = best[player] or {},
		result = result,
		time = time,
	})
end

local function stop(player: Player, result: string?, time: number?)
	local entry = active[player]
	if not entry then
		return
	end
	active[player] = nil
	entry.folder:Destroy()
	if result == "finished" and time then
		local bests = best[player] or {}
		best[player] = bests
		bests[entry.run.kind] = TrialRules.best(bests[entry.run.kind], math.floor(time * 100) / 100)
		Notify:FireClient(
			player,
			Text.format(
				"Language.Trial.Time",
				{ trial = DisplayNames.trial(entry.run.kind), seconds = string.format("%.2f", time) }
			),
			"good"
		)
	elseif result == "failed" then
		Notify:FireClient(player, Text.get("Trial.OutOfTimeTry"), "info")
	end
	send(player, result, time)
end

local function buildCourse(player: Player, stand: BasePart, folder: Folder): { BasePart }
	local cfg = Trials.Course
	local rings: { BasePart } = {}
	for i = 1, cfg.Rings do
		local angle = (i / cfg.Rings) * math.pi * 2
		local center = stand.Position
			+ Vector3.new(math.cos(angle) * cfg.Radius, cfg.Heights[i] or 8, math.sin(angle) * cfg.Radius)
		local ring = Build.part(
			folder,
			`Ring{i}`,
			Vector3.new(1, cfg.RingSize, cfg.RingSize),
			CFrame.new(center) * CFrame.Angles(0, -angle, 0),
			if i == 1 then Color3.fromRGB(120, 230, 140) else Color3.fromRGB(240, 200, 90),
			Enum.Material.Neon
		)
		ring.Shape = Enum.PartType.Cylinder
		ring.CanCollide = false
		ring.CanQuery = false
		ring.Transparency = 0.45
		ring:SetAttribute("TrialOwner", player.UserId)
		table.insert(rings, ring)
	end
	return rings
end

local function buildTargets(player: Player, stand: BasePart, folder: Folder): { [Model]: boolean }
	local cfg = Trials.SpellTrial
	local targets: { [Model]: boolean } = {}
	for i = 1, cfg.Targets do
		local angle = (i / cfg.Targets) * math.pi * 2
		local position = stand.Position + Vector3.new(math.cos(angle) * cfg.Radius, 4, math.sin(angle) * cfg.Radius)
		local model = Instance.new("Model")
		model.Name = "Trial Target"
		local root = Build.part(
			model,
			"HumanoidRootPart",
			Vector3.new(3, 3, 3),
			CFrame.new(position),
			Color3.fromRGB(220, 90, 90),
			Enum.Material.Neon
		)
		root.Shape = Enum.PartType.Ball
		local humanoid = Instance.new("Humanoid")
		humanoid.MaxHealth = 1000 -- never dies: a hit removes it (no kill credit)
		humanoid.Health = 1000
		humanoid.DisplayName = "Target"
		humanoid.Parent = model
		model.PrimaryPart = root
		model:SetAttribute("TrialOwner", player.UserId)
		model:SetAttribute("LegalHunt", true)
		model:SetAttribute("Prop", true)
		model.Parent = folder
		CollectionService:AddTag(model, MapTags.Npc)
		targets[model] = true
	end
	return targets
end

local function onRequest(player: Player, kind: unknown)
	if (kind ~= "Course" and kind ~= "SpellTrial" and kind ~= "Stop") or not canRequest(player) then
		return
	end
	if kind == "Stop" then
		stop(player, "stopped")
		return
	end
	if BuildingService:GetLevel(player, "PracticeYard") <= 0 then
		Notify:FireClient(player, Text.get("Trial.BuildAPracticeYard"), "bad")
		return
	end
	local stand = standNear(player)
	if not stand then
		Notify:FireClient(player, Text.get("Trial.StandByATraining"), "bad")
		return
	end
	stop(player)
	local folder = Instance.new("Folder")
	folder.Name = `Trial_{player.UserId}`
	folder.Parent = workspace
	local now = os.clock()
	if kind == "Course" then
		local rings = buildCourse(player, stand, folder)
		active[player] = {
			run = TrialRules.start("Course", #rings, Trials.Course.TimeLimit, now),
			folder = folder,
			rings = rings,
		}
		Notify:FireClient(player, Text.get("Trial.CourseFlyOrRun"), "info")
	else
		local targets = buildTargets(player, stand, folder)
		active[player] = {
			run = TrialRules.start("SpellTrial", Trials.SpellTrial.Targets, Trials.SpellTrial.TimeLimit, now),
			folder = folder,
			targets = targets,
		}
		Notify:FireClient(player, Text.get("Trial.SpellTrialHitEvery"), "info")
	end
	send(player)
end

function TrialService:Init(registry)
	BuildingService = registry.BuildingService
	CombatService = registry.CombatService
end

function TrialService:Start()
	Net.get("RequestTrial").OnServerEvent:Connect(onRequest)
	CombatService:OnDamaged(function(humanoid: Humanoid, info: any)
		local model = humanoid.Parent
		local owner = model and model:GetAttribute("TrialOwner")
		if not model or typeof(owner) ~= "number" then
			return
		end
		humanoid.Health = humanoid.MaxHealth
		local source = info.source
		local entry = source and active[source]
		if not entry or source.UserId ~= owner or not entry.targets or not entry.targets[model :: Model] then
			return
		end
		entry.targets[model :: Model] = nil
		model:Destroy()
		TrialRules.hitTarget(entry.run)
		send(source)
	end)
	task.spawn(function()
		while true do
			task.wait(0.1)
			local now = os.clock()
			for player, entry in table.clone(active) do
				local run = entry.run
				if entry.rings then
					local root = rootOf(player)
					local ring = entry.rings[run.progress + 1]
					if root and ring and (root.Position - ring.Position).Magnitude <= ring.Size.Y / 2 + 2 then
						TrialRules.passRing(run, run.progress + 1)
						ring.Color = Color3.fromRGB(120, 230, 140)
						ring.Transparency = 0.85
						local nextRing = entry.rings[run.progress + 1]
						if nextRing then
							nextRing.Color = Color3.fromRGB(120, 230, 140)
						end
						send(player)
					end
				end
				local result, time = TrialRules.status(run, now)
				if result then
					stop(player, result, time)
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		stop(player)
		best[player] = nil
	end)
end

return TrialService
