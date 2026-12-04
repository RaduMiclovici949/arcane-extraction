--!strict
local Players = game:GetService("Players")
local Catalog = require(script.Parent.AuthoredCatalog)
local Build = require(script.Parent.Build)
local Prompts = require(script.Parent.Prompts)
local MovementGuard = require(script.Parent.MovementGuard)
local Text = require(game:GetService("ReplicatedStorage").Shared.Util.Text)
local Arena = {}
local summonsCredit: { [Humanoid]: ((Player) -> ())? } = {}
function Arena.killed(humanoid: Humanoid, killer: Player?)
	local credit = summonsCredit[humanoid]
	summonsCredit[humanoid] = nil
	if killer and credit then
		credit(killer)
	end
end
-- Named physical objectives per phase. Hold/cover require occupied controls;
-- lure requires the pursuing boss to reach the obstruction; match checks the displayed serial.
local function encounter(enemy: string, first: { any }, second: { any }, third: { any }): any
	return { enemy = enemy, phases = { first, second, third } }
end
local stages: { [string]: any } = {
	["H.B1"] = encounter(
		"BanditChief",
		{ "warning", "Downstream bell", 3 },
		{ "hold", "High-water marker" },
		{ "turn", "West release wheel", "East release wheel" }
	),
	["H.B2"] = encounter(
		"GuardHound",
		{ "warning", "Charge line", 1 },
		{ "lure", "Broken mobile gate" },
		{ "turn", "Anchor collar" }
	),
	["S.B1"] = encounter(
		"BanditBrute",
		{ "warning", "Quay rope", 1 },
		{ "turn", "Port weight", "Starboard weight" },
		{ "cover", "West rock post", "East rock post" }
	),
	["S.B2"] = encounter(
		"MineGolem",
		{ "warning", "Stamped seal", 1 },
		{ "match", "Treasury writ" },
		{ "hold", "Open audit window" }
	),
	["M.B1"] = encounter(
		"Warden",
		{ "warning", "Shelf citation", 3 },
		{ "sequence", "North slip", "East slip", "West slip" },
		{ "cover", "Credited shelf" }
	),
	["M.B2"] = encounter(
		"MineGolem",
		{ "warning", "Power contact", 2 },
		{ "match", "Dry relay contact" },
		{ "hold", "Return-light check" }
	),
	["A.B1"] = encounter(
		"ManorGuard",
		{ "warning", "Projected restricted lane", 1 },
		{ "sequence", "First public lectern", "Second public lectern", "Third public lectern" },
		{ "hold", "Public hearing lane" }
	),
	["A.B2"] = encounter(
		"MineGolem",
		{ "warning", "Pulling berth", 1 },
		{ "match", "Unloaded berth" },
		{ "turn", "Port counterweight", "Starboard counterweight" }
	),
	["EB.EV11.M"] = encounter(
		"MineGolem",
		{ "match", "Active citation" },
		{ "sequence", "First relic contact", "Second relic contact" },
		{ "expose" }
	),
	["EB.EV11.A"] = encounter(
		"MineGolem",
		{ "match", "Unloaded anchor" },
		{ "sequence", "West relic contact", "East relic contact", "Unloaded release" },
		{ "expose" }
	),
	["EB.EV14.H"] = encounter(
		"Warden",
		{ "clear", "Summoned bones" },
		{ "turn", "West candle seal", "East candle seal", "North candle seal" },
		{ "expose" }
	),
	["EB.EV14.M"] = encounter(
		"Warden",
		{ "divert", "Quarry ward bell" },
		{ "turn", "West snowline seal", "East snowline seal", "North snowline seal" },
		{ "expose" }
	),
}
local defs: { [string]: any } = {}
for id, profile in stages do
	local boss = Catalog.Bosses[id]
	local eventVariant
	if not boss then
		for _, event in Catalog.Events do
			for _, variant in event.variants do
				if variant.encounter and variant.encounter.id == id then
					eventVariant = variant
				end
			end
		end
	end
	local source = boss or eventVariant.encounter
	local phases = {}
	for _, phase in source.phases do
		table.insert(phases, if typeof(phase) == "table" then phase.action else phase)
	end
	defs[id] = {
		id = id,
		displayName = source.name,
		region = boss and boss.region or eventVariant.region,
		arena = source.arena,
		phases = phases,
		enemy = profile.enemy,
		healthScale = 4,
		rewardGold = 0,
		arenaRadius = 80,
		wipeSeconds = 40,
		rewardItem = boss and boss.reward or nil,
		major = true, -- 0.46 FD46-02: bosses and event bosses are major jackpot sources
		variant = eventVariant,
		stages = profile.phases,
	}
end
local enemyTypes = require(script.Parent.AuthoredWorld).enemyTypes
for id, quest in Catalog.QuestEncounters do
	local enemy = Catalog.Enemies[quest.base]
	defs[id] = {
		id = id,
		displayName = quest.name,
		region = enemy.region,
		arena = quest.at,
		quest = string.sub(id, 4),
		enemy = enemyTypes[enemy.mechanic],
		healthScale = 1,
		rewardGold = 0,
		arenaRadius = 70,
		wipeSeconds = 30,
		phases = { quest.name },
	}
end
Arena.defs = defs

-- 0.47 E OB-E-31: a new permanent boss's bible exit (its built exit room).
-- direction = unit XZ vector from the arena center toward that room.
export type Exit = { direction: Vector3, exit: string, siteName: string }

-- 0.46 CAT.boss.1: every boss arena has a marked public recovery lane from
-- the fight to an always-open gate just outside the arena radius (never
-- inside it, never sealed). Returns the folder (destroyed with the arena).
-- The inherited bosses' bible exit is exactly that ("use the marked public
-- recovery lane"), on the arena's +X side; a new boss passes its bible exit
-- (OB-E-31) and the lane + gate face that exit room, the gate naming it.
function Arena.fixtures(center: Vector3, radius: number, name: string, exit: Exit?): Folder
	local folder = Instance.new("Folder")
	folder.Name = name .. " recovery"
	local outward = if exit then exit.direction else Vector3.new(1, 0, 0)
	local side = Vector3.new(-outward.Z, 0, outward.X) -- across the lane
	local gateAt = center + outward * (radius + 6)
	local laneLength = radius + 6 - 12
	local laneMid = center + outward * (12 + laneLength / 2)
	local lane = Build.part(
		folder,
		"RecoveryLane",
		Vector3.new(6, 0.2, laneLength),
		CFrame.lookAt(laneMid, laneMid + outward) + Vector3.new(0, 0.15, 0),
		Color3.fromRGB(120, 200, 255),
		Enum.Material.Neon
	)
	lane.CanCollide = false
	lane.Transparency = 0.55
	lane:SetAttribute("RecoveryLane", true)
	Build.sign(lane, Text.get("Encounter.RecoveryLane"), Color3.fromRGB(170, 225, 255))
	for _, s in { -1, 1 } do
		Build.part(
			folder,
			"GatePillar",
			Vector3.new(2, 12, 2),
			CFrame.new(gateAt + side * (s * 5) + Vector3.new(0, 6, 0)),
			Color3.fromRGB(140, 140, 150),
			Enum.Material.Slate
		)
	end
	local archAt = gateAt + Vector3.new(0, 13, 0)
	local arch = Build.part(
		folder,
		"PermanentGate",
		Vector3.new(12, 2, 2),
		CFrame.lookAt(archAt, archAt + outward),
		Color3.fromRGB(140, 140, 150),
		Enum.Material.Slate
	)
	arch:SetAttribute("PermanentGate", true)
	if exit then
		arch:SetAttribute("ExitAnchor", exit.exit)
		lane:SetAttribute("ExitAnchor", exit.exit)
		Build.sign(arch, Text.format("Encounter.ArenaExitTo", { site = exit.siteName }), Color3.fromRGB(255, 255, 255))
	else
		Build.sign(arch, Text.get("Encounter.ArenaExit"), Color3.fromRGB(255, 255, 255))
	end
	folder.Parent = workspace
	return folder
end

-- 0.47 E seams (OB-E-11): optional challenge hooks. mechanic(player, phase) =
-- that player's own verified action of the phase (a control operated, a
-- summon defeated / diverted; a warning phase: present in the arena for every
-- marked lane and never hit); hit(player) = a marked arena hazard hit.
export type ChallengeHooks = {
	mechanic: (Player, number) -> (),
	hit: (Player) -> (),
}

function Arena.begin(entry: any, services: any, credit: (Player) -> (), signal: (boolean) -> (), hooks: ChallengeHooks?)
	local generation = 0
	local scenery = Instance.new("Folder")
	scenery.Name = entry.def.displayName .. " arena"
	scenery.Parent = workspace
	local recovery = Arena.fixtures(entry.center, entry.def.arenaRadius, entry.def.displayName)
	local function setup(phase: number)
		generation += 1
		local token = generation
		scenery:ClearAllChildren()
		entry.phase = phase
		entry.model:SetAttribute("EncounterPhase", phase)
		entry.model:SetAttribute("EncounterProtected", true)
		local rule = entry.def.stages[phase]
		local alive = function()
			return generation == token and scenery.Parent ~= nil and entry.model.Parent ~= nil
		end
		services.announce(entry.def.displayName .. " - " .. entry.def.phases[phase], "info")
		local function expose()
			entry.model:SetAttribute("EncounterProtected", false)
			services.announce(entry.def.displayName .. " is exposed!", "info")
			if entry.def.variant then
				task.delay(30, function()
					if alive() and entry.humanoid.Health > 0 then
						signal(false)
						entry.controller.phase(2)
					end
				end)
			end
		end
		local function advance()
			if not alive() then
				return
			end
			if entry.def.variant then
				local threshold = if string.find(entry.def.id, "EV14", 1, true) then 1 else 2
				if phase == threshold then
					signal(true)
				end
			end
			if phase == 3 then
				expose()
			else
				entry.controller.phase(phase + 1)
			end
		end
		local function pad(name: string, index: number): BasePart
			local angle = (index - 1) * math.pi * 2 / 3
			return Build.part(
				scenery,
				name,
				Vector3.new(4, 1, 4),
				CFrame.new(entry.center + Vector3.new(math.cos(angle) * 15, 0.6, math.sin(angle) * 15)),
				Color3.fromRGB(100, 164, 168)
			)
		end
		local function button(part: BasePart, action: string, seconds: number, fn: (Player) -> ())
			local prompt = Prompts.create(
				part,
				{ actionText = action, objectText = part.Name, maxDistance = 6, holdDuration = seconds }
			)
			Prompts.onTriggered(prompt, function(player)
				if
					alive()
					and services.raid:IsInRun(player)
					and MovementGuard.withinRange(player, entry.center, entry.def.arenaRadius)
				then
					fn(player)
				end
			end)
		end
		local kind = rule[1]
		if kind == "expose" then
			expose()
			return
		end
		if kind == "warning" then
			task.spawn(function()
				local present: { [Player]: number } = {} -- marked lanes this player stood in the arena for
				local struck: { [Player]: boolean } = {}
				for n = 1, rule[3] do
					if not alive() then
						return
					end
					local lane = Build.part(
						scenery,
						rule[2],
						Vector3.new(8, 0.3, 36),
						CFrame.new(entry.center + Vector3.new((n - 2) * 9, 0.4, 0)),
						Color3.fromRGB(218, 129, 73),
						Enum.Material.Neon
					)
					lane.CanCollide = false
					Build.sign(lane, rule[2], Color3.new(1, 1, 1))
					task.wait(2)
					if not alive() then
						return
					end
					for _, player in Players:GetPlayers() do
						local char = player.Character
						local root = char and char:FindFirstChild("HumanoidRootPart")
						local h = char and char:FindFirstChildOfClass("Humanoid")
						if root and root:IsA("BasePart") and h then
							local p = lane.CFrame:PointToObjectSpace(root.Position)
							local inArena = h.Health > 0
								and services.raid:IsInRun(player)
								and (root.Position - entry.center).Magnitude <= entry.def.arenaRadius
							if inArena then
								present[player] = (present[player] or 0) + 1
							end
							if math.abs(p.X) < 4 and math.abs(p.Z) < 18 and math.abs(p.Y) < 10 then
								services.combat:ApplyDamage(h, { amount = 12, cause = "an arena hazard" })
								if inArena then
									struck[player] = true
									if hooks then
										hooks.hit(player)
									end
								end
							end
						end
					end
					lane:Destroy()
				end
				-- the warning phase's receipt: present for every marked lane, never hit
				if hooks and alive() then
					for player, count in present do
						if count >= rule[3] and not struck[player] and player.Parent then
							hooks.mechanic(player, phase)
						end
					end
				end
				advance()
			end)
			return
		end
		if kind == "clear" or kind == "divert" then
			local summons: { Model } = {}
			for n = 1, 2 do
				local mob = services.ai:Spawn("RestlessBones", entry.center + Vector3.new(n * 5, 0, -12))
				if not mob then
					return
				end
				mob.Parent = scenery
				local h = mob:FindFirstChildOfClass("Humanoid")
				if h then
					summonsCredit[h] = function(player)
						if
							alive()
							and services.raid:IsInRun(player)
							and MovementGuard.withinRange(player, entry.center, entry.def.arenaRadius)
						then
							credit(player)
							if hooks then
								hooks.mechanic(player, phase)
							end
						end
					end
					mob.Destroying:Connect(function()
						summonsCredit[h] = nil
					end)
				end
				table.insert(summons, mob)
			end
			if kind == "divert" then
				local bell = pad(rule[2], 1)
				button(bell, "Ring ward bell", 1.5, function(player)
					local dest = entry.center + Vector3.new(24, 0, -20)
					for _, mob in summons do
						services.ai:Divert(mob, dest, 10)
					end
					task.spawn(function()
						for _ = 1, 30 do
							if not alive() then
								return
							end
							local clear = true
							for _, mob in summons do
								if mob.Parent and (mob:GetPivot().Position - dest).Magnitude > 9 then
									clear = false
								end
							end
							if clear then
								credit(player)
								if hooks then
									hooks.mechanic(player, phase)
								end
								advance()
								return
							end
							task.wait(0.25)
						end
					end)
				end)
			else
				task.spawn(function()
					while alive() do
						local living = false
						for _, mob in summons do
							local h = mob:FindFirstChildOfClass("Humanoid")
							if h and h.Health > 0 then
								living = true
							end
						end
						if not living then
							advance()
							return
						end
						task.wait(0.5)
					end
				end)
			end
			return
		end
		local match = if kind == "match" then math.random(1, 3) else 0
		local total = if match > 0 then 3 else #rule - 1
		local solved: { [number]: boolean } = {}
		local count = 0
		if match > 0 then
			services.announce(rule[2] .. " Â· active mark " .. match, "info")
		end
		for i = 1, total do
			local name = if match > 0 then rule[2] .. " " .. i else rule[i + 1]
			local part = pad(name, i)
			if kind == "cover" then
				Build.part(
					scenery,
					name .. " cover",
					Vector3.new(6, 7, 2),
					part.CFrame * CFrame.new(0, 3, -3),
					Color3.fromRGB(109, 117, 129)
				)
			end
			button(
				part,
				if kind == "hold" or kind == "cover"
					then "Hold position"
					elseif kind == "lure" then "Lure charge"
					else "Operate",
				if kind == "hold" or kind == "cover" then 3 else 1,
				function(player)
					if solved[i] or (match > 0 and i ~= match) or (kind == "sequence" and i ~= count + 1) then
						return
					end
					if kind == "lure" and (entry.model:GetPivot().Position - part.Position).Magnitude > 11 then
						return
					end
					solved[i] = true
					count += 1
					part.Color = Color3.fromRGB(69, 151, 87)
					credit(player)
					if hooks then
						hooks.mechanic(player, phase)
					end
					if match > 0 or count == total then
						advance()
					end
				end
			)
		end
	end
	local controller = {
		phase = setup,
		destroy = function()
			generation += 1
			signal(false)
			scenery:Destroy()
			recovery:Destroy()
		end,
	}
	entry.controller = controller
	setup(1)
	return controller
end
return table.freeze(Arena)
