--!strict
-- 0.47 E02: the physical phases of the eight new permanent bosses
-- (Config/Bosses047; rules in Util/BossRules047). EncounterService owns the
-- encounter (spawn, contribution, wipe, settlement); this module only builds
-- each phase's marked hazards and counter mechanic in the arena and reports:
--   hooks.mechanic(player, phase)  a verified phase-specific mechanic action
--                                  (challenge receipt + contribution)
--   hooks.hit(player)              a marked phase hazard hit the player
-- The boss is protected (EncounterProtected) until the phase's mechanic is
-- solved, then exposed for Bosses047.ExposeSeconds; health thresholds
-- (controller.damaged) move to the next phase and clear the old hazards.
-- The inherited arenas (Util/AuthoredArena) are untouched; the public
-- recovery lane and permanent gate are AuthoredArena.fixtures, facing the
-- boss's bible exit room (0.47 E OB-E-31, Arena.exitFor).

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Bosses047 = require(Shared.Config.Bosses047)
local Encounters = require(Shared.Config.Encounters)
local MapTags = require(Shared.Util.MapTags)
local Text = require(Shared.Util.Text)
local Build = require(script.Parent.Build)
local Prompts = require(script.Parent.Prompts)
local MovementGuard = require(script.Parent.MovementGuard)
local Rules = require(script.Parent.BossRules047)
local AuthoredArena = require(script.Parent.AuthoredArena)
local AuthoredWorld = require(script.Parent.AuthoredWorld)
local Exploration047 = require(Shared.Config.Exploration047)
local FeatureFlags = require(Shared.Util.FeatureFlags)

local Arena = {}

-- id -> encounter def (the Config/Encounters binding + its Bosses047 boss)
local defs: { [string]: any } = {}
for _, boss in Bosses047.List do
	local binding = Encounters.ById[boss.id]
	assert(binding and binding.bosses047, `Bosses047: {boss.id} needs its Config/Encounters binding`)
	local phases: { string } = {}
	for _, phase in boss.phases do
		table.insert(phases, phase.telegraph)
	end
	defs[boss.id] = table.freeze({
		id = boss.id,
		displayName = boss.name,
		region = boss.region,
		arena = boss.habitat,
		phases = table.freeze(phases),
		enemy = boss.enemy,
		healthScale = 1,
		rewardGold = 0,
		arenaRadius = binding.arenaRadius,
		wipeSeconds = binding.wipeSeconds,
		major = true, -- FD46-02: a boss is a major jackpot source
		boss = boss,
		bosses047 = true,
	})
end
Arena.defs = table.freeze(defs)

-- Where a new boss's arena is in its authored habitat site's layout: in
-- front of the site's door (Config/Exploration047). nil = no such site; never
-- a district substitute (FA-0.47-02, OB-E-09). Pure.
-- [DEFAULT] (0.47 autonomous design) gap: Bosses047.SiteGap.
function Arena.habitatPosition(boss: Bosses047.Boss): Vector3?
	local site = Exploration047.SiteById[boss.habitat]
	if not site then
		return nil
	end
	local out = site.size.Z / 2 + Bosses047.SiteGap
	return site.at + Vector3.new(0, 0, if site.facing == "N" then -out else out)
end

-- 0.47 E OB-E-31: the arena's bible exit (its built exit room), as the
-- fixtures' exit. nil + reason when the exit site is not built: fail closed
-- (no arena marker, Start_ refuses), logged once per boss and listed in
-- Arena.exitFailures (test-visible); never a default direction. The sites
-- stand only with Exploration047 (Util/ExploreWorld): flag off = unbuilt.
local exitWarned: { [string]: boolean } = {}
Arena.exitFailures = {} :: { [string]: string } -- boss id -> reason (this server)

function Arena.exitFor(boss: Bosses047.Boss, center: Vector3): (AuthoredArena.Exit?, string?)
	local room, site = Rules.exitRoom(boss, Exploration047.SiteById)
	if not FeatureFlags.isEnabled("Exploration047") then
		room, site = nil, `{boss.id}: exit site not built (Exploration047 off)`
	end
	local direction = room and Rules.flatDirection(center, room)
	if not room or not direction then
		local reason = if room then `{boss.id}: exit room is at the arena center` else site
		Arena.exitFailures[boss.id] = reason
		if not exitWarned[boss.id] then
			exitWarned[boss.id] = true
			warn(`[BossArena047] OB-E-31 fail closed: {reason}`)
		end
		return nil, reason
	end
	Arena.exitFailures[boss.id] = nil
	return { direction = direction, exit = boss.exit, siteName = site.name }, nil
end

-- The arena in this place: only where the habitat sites are built
-- (Exploration047 with the authored region) and its bible exit site is
-- built too (OB-E-31), else nil (not placed).
function Arena.arenaPosition(boss: Bosses047.Boss): Vector3?
	if not FeatureFlags.isEnabled("Exploration047") then
		return nil
	end
	local position = Arena.habitatPosition(boss)
	if position and not Arena.exitFor(boss, position) then
		return nil
	end
	return position
end

-- A wandering variant's stop in a route district.
function Arena.routePosition(districtId: string): Vector3?
	local center = AuthoredWorld.districtCenter(districtId)
	return center and center + Bosses047.WanderOffset
end

local COLORS = {
	marked = Color3.fromRGB(226, 112, 58),
	safe = Color3.fromRGB(96, 214, 128),
	control = Color3.fromRGB(100, 164, 168),
	charged = Color3.fromRGB(255, 226, 90),
	done = Color3.fromRGB(69, 151, 87),
	water = Color3.fromRGB(70, 130, 200),
	weak = Color3.fromRGB(190, 120, 255),
}
local SHAPES = { "Crown", "Hook", "Spiral", "Eye", "Arrow", "Key" }

-- weak point humanoid -> damage handler (EncounterService routes OnDamaged)
local weakPoints: { [Humanoid]: (Player, number) -> () } = {}

function Arena.damaged(humanoid: Humanoid, info: any)
	local handler = weakPoints[humanoid]
	if handler and info.source and (info.effective or 0) > 0 then
		handler(info.source, info.effective)
	end
end

function Arena.isWeakPoint(humanoid: Humanoid): boolean
	return weakPoints[humanoid] ~= nil
end

local function flatCFrame(center: Vector3, offset: Vector3, height: number): CFrame
	return CFrame.new(center + Vector3.new(offset.X, height, offset.Z))
end

local function around(index: number, total: number, radius: number, start: number?): Vector3
	local angle = (start or 0) + (index - 1) * math.pi * 2 / math.max(total, 1)
	return Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

function Arena.begin(entry: any, services: any, hooks: any): any
	local boss: Bosses047.Boss = entry.def.boss
	local radius: number = entry.def.arenaRadius
	local rng = Random.new()
	local generation = 0
	local exposed = false
	local scenery = Instance.new("Folder")
	scenery.Name = entry.def.displayName .. " arena"
	scenery.Parent = workspace
	-- OB-E-31: the lane + gate face the bible exit room (EncounterService
	-- refuses to start a new boss whose exit is unresolved)
	local exit = Arena.exitFor(boss, entry.center)
	assert(exit, `{boss.id}: arena exit unresolved (OB-E-31)`)
	local recovery = AuthoredArena.fixtures(entry.center, radius, entry.def.displayName, exit)
	local controller: any = {}
	local ownWeak: { Humanoid } = {} -- this arena's weak points (cleared on every rebuild)
	local function clearWeak()
		for _, h in ownWeak do
			weakPoints[h] = nil
		end
		table.clear(ownWeak)
	end

	local function playersInArena(): { { player: Player, humanoid: Humanoid, offset: Vector3 } }
		local out = {}
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
				local offset = root.Position - entry.center
				if offset.Magnitude <= radius then
					table.insert(out, { player = player, humanoid = humanoid, offset = offset })
				end
			end
		end
		return out
	end

	-- draws one zone (marked or safe), returns its parts
	local function drawZone(zone: Rules.Zone, color: Color3, label: string?): { BasePart }
		local parts: { BasePart } = {}
		local function slab(size: Vector3, offset: Vector3)
			local part =
				Build.part(scenery, "Zone", size, flatCFrame(entry.center, offset, 0.35), color, Enum.Material.Neon)
			part.CanCollide = false
			part.CanQuery = false
			part.Transparency = 0.35
			table.insert(parts, part)
			return part
		end
		if zone.kind == "lane" then
			slab(
				Vector3.new(Rules.LaneWidth - 0.5, 0.3, Rules.LaneLength),
				Vector3.new(Rules.laneX(zone.index :: number, zone.count :: number), 0, 0)
			)
		elseif zone.kind == "cell" then
			slab(Vector3.new(Rules.CellSize - 0.5, 0.3, Rules.CellSize - 0.5), Rules.cellCenter(zone.index :: number))
		elseif zone.kind == "wedge" then
			local count = zone.count :: number
			local mid = (zone.index :: number - 0.5) * 2 * math.pi / count
			for _, r in { 7, 14, 21, 28 } do
				slab(Vector3.new(4, 0.3, 4), Vector3.new(math.cos(mid) * r, 0, math.sin(mid) * r))
			end
		elseif zone.kind == "ring" then
			local mid = ((zone.inner :: number) + (zone.outer :: number)) / 2
			local width = math.max(2, (zone.outer :: number) - (zone.inner :: number))
			for i = 1, 16 do
				slab(Vector3.new(width, 0.3, width), around(i, 16, mid))
			end
		elseif zone.kind == "disc" then
			local d = (zone.outer :: number) * 2
			slab(Vector3.new(d, 0.3, d), zone.center or Vector3.zero)
		elseif zone.kind == "flood" then
			local water = slab(Vector3.new(Rules.FloodRadius * 2, 0.4, Rules.FloodRadius * 2), Vector3.zero)
			water.Color = COLORS.water
			local island = Build.part(
				scenery,
				"Raised platform",
				Vector3.new(1.5, (zone.inner :: number) * 2, (zone.inner :: number) * 2),
				flatCFrame(entry.center, Rules.IslandAt, 0.75) * CFrame.Angles(0, 0, math.pi / 2),
				COLORS.safe
			)
			island.Shape = Enum.PartType.Cylinder
			table.insert(parts, island)
			Build.sign(island, Text.get("Encounter.Boss047.SafePlatform"), Color3.new(1, 1, 1))
		end
		if label and parts[1] then
			Build.sign(parts[1], label, Color3.new(1, 1, 1))
		end
		return parts
	end

	local function setup(phase: number)
		generation += 1
		local token = generation
		clearWeak()
		scenery:ClearAllChildren()
		exposed = false
		entry.phase = phase
		entry.model:SetAttribute("EncounterPhase", phase)
		entry.model:SetAttribute("EncounterProtected", true)
		local def = boss.phases[phase]
		local mechanic = def.mechanic
		local function alive(): boolean
			return generation == token and scenery.Parent ~= nil and entry.model.Parent ~= nil
		end
		services.announce(
			Text.format(
				"Encounter.Boss047.Phase",
				{ displayName = entry.def.displayName, telegraph = def.telegraph, counter = def.counter }
			),
			"info"
		)

		local function credit(player: Player)
			if
				alive()
				and services.raid:IsInRun(player)
				and MovementGuard.withinRange(player, entry.center, radius)
			then
				hooks.mechanic(player, phase)
			end
		end

		local function hit(target: any)
			services.combat:ApplyDamage(target.humanoid, { amount = boss.stats.damage, cause = "an arena hazard" })
			hooks.hit(target.player)
		end

		local function expose()
			if not alive() or exposed then
				return
			end
			exposed = true
			entry.model:SetAttribute("EncounterProtected", false)
			services.announce(Text.format("Encounter.Boss047.Exposed", { displayName = entry.def.displayName }), "info")
			task.delay(Bosses047.ExposeSeconds, function()
				if alive() and entry.humanoid.Health > 0 then
					-- the mechanic re-arms; this phase's receipts are kept
					setup(phase)
				end
			end)
		end

		local function pad(name: string, offset: Vector3, color: Color3?): BasePart
			local part = Build.part(
				scenery,
				name,
				Vector3.new(4, 1, 4),
				flatCFrame(entry.center, offset, 0.6),
				color or COLORS.control
			)
			Build.sign(part, name, Color3.new(1, 1, 1))
			return part
		end

		local function button(part: BasePart, actionKey: string, seconds: number, fn: (Player) -> ())
			local prompt = Prompts.create(part, {
				actionText = Text.get(actionKey),
				objectText = part.Name,
				maxDistance = 6,
				holdDuration = seconds,
			})
			Prompts.onTriggered(prompt, function(player)
				if
					alive()
					and services.raid:IsInRun(player)
					and MovementGuard.withinRange(player, entry.center, radius)
				then
					fn(player)
				end
			end)
		end

		-- the phase's separate marked hazard: telegraph, then fire, while the
		-- boss is protected (the exposed window is calm)
		local hazard = def.hazard
		if hazard then
			task.spawn(function()
				while alive() do
					task.wait(math.max(0.5, boss.stats.cooldownSeconds - boss.stats.telegraphSeconds))
					if not alive() then
						return
					end
					if not exposed then
						local zones = Rules.hazardZones(hazard, rng)
						local parts: { BasePart } = {}
						for _, zone in zones do
							for _, part in drawZone(zone, COLORS.marked, nil) do
								table.insert(parts, part)
							end
						end
						task.wait(boss.stats.telegraphSeconds)
						if not alive() then
							return
						end
						for _, target in playersInArena() do
							if Rules.inAny(zones, target.offset) then
								hit(target)
							end
						end
						for _, part in parts do
							part:Destroy()
						end
					end
				end
			end)
		end

		local verb = mechanic.verb
		if verb == "ground" or verb == "turn" then
			local names: { string } = mechanic.parts or {}
			local solved: { [number]: boolean } = {}
			local count = 0
			local parts: { BasePart } = {}
			for i, name in names do
				parts[i] = pad(name, around(i, #names, 15, math.pi / 4))
				button(
					parts[i],
					if verb == "ground" then "Encounter.Boss047.Ground" else "Encounter.Boss047.Operate",
					if verb == "ground" then 1.5 else 1,
					function(player)
						if solved[i] or (verb == "ground" and parts[i]:GetAttribute("Charged") ~= true) then
							return
						end
						solved[i] = true
						count += 1
						parts[i]:SetAttribute("Charged", false)
						parts[i].Color = COLORS.done
						credit(player)
						if count == #names then
							expose()
						end
					end
				)
			end
			if verb == "ground" then
				-- one visibly charged part at a time; it can be grounded only then
				task.spawn(function()
					local index = 0
					while alive() and count < #names do
						index = index % #names + 1
						if not solved[index] then
							parts[index]:SetAttribute("Charged", true)
							parts[index].Color = COLORS.charged
							parts[index].Material = Enum.Material.Neon
							task.wait(Bosses047.ChargeOnSeconds)
							if not alive() then
								return
							end
							if not solved[index] then
								parts[index]:SetAttribute("Charged", false)
								parts[index].Color = COLORS.control
								parts[index].Material = Enum.Material.SmoothPlastic
							end
							task.wait(Bosses047.ChargeOffSeconds)
						end
					end
				end)
			end
		elseif verb == "path" then
			task.spawn(function()
				local credited = false
				local round = 0
				while alive() do
					round += 1
					local safe, marked = Rules.pathRound(mechanic, rng)
					for _, zone in safe do
						drawZone(zone, COLORS.safe, Text.get("Encounter.Boss047.LitPath"))
					end
					for _, zone in marked do
						drawZone(zone, COLORS.marked, nil)
					end
					-- a path round gives twice the telegraph to reach the lit zone
					task.wait(boss.stats.telegraphSeconds * 2)
					if not alive() then
						return
					end
					for _, target in playersInArena() do
						if Rules.inAny(marked, target.offset) then
							hit(target)
						elseif Rules.inAny(safe, target.offset) then
							credited = true
							credit(target.player)
						end
					end
					scenery:ClearAllChildren()
					if round >= (mechanic.rounds or 2) and credited then
						expose()
						return
					end
					task.wait(1)
				end
			end)
		elseif verb == "fit" then
			local pieces: { string } = mechanic.parts or {}
			local sockets: { string } = mechanic.sockets or {}
			local carrying: { [Player]: number } = {}
			local fitted: { [number]: boolean } = {}
			local count = 0
			for i, name in pieces do
				local piece = pad(name, around(i, #pieces, 14))
				button(piece, "Encounter.Boss047.Lift", 0.5, function(player)
					if not fitted[i] then
						carrying[player] = i
					end
				end)
			end
			for i, name in sockets do
				local socket = pad(name, around(i, #sockets, 24, math.pi / 2), COLORS.marked)
				button(socket, "Encounter.Boss047.Fit", 1, function(player)
					if fitted[i] or carrying[player] ~= i then
						return
					end
					carrying[player] = nil
					fitted[i] = true
					count += 1
					socket.Color = COLORS.done
					credit(player)
					if count == #sockets then
						expose()
					end
				end)
			end
		elseif verb == "align" then
			local total = mechanic.count or 4
			local trueShape = SHAPES[rng:NextInteger(1, #SHAPES)]
			local others: { string } = {}
			for _, shape in SHAPES do
				if shape ~= trueShape then
					table.insert(others, shape)
				end
			end
			local trueCount = math.max(1, math.floor(total / 2))
			local isTrue: { [number]: boolean } = {}
			local order: { number } = {}
			for i = 1, total do
				table.insert(order, i)
			end
			for _ = 1, trueCount do
				isTrue[table.remove(order, rng:NextInteger(1, #order)) :: number] = true
			end
			local hint = pad(Text.format("Encounter.Boss047.TrueStars", { shape = trueShape }), Vector3.zero)
			hint.CanCollide = false
			local solved: { [number]: boolean } = {}
			local count = 0
			for i = 1, total do
				local shape = if isTrue[i] then trueShape else others[rng:NextInteger(1, #others)]
				local marker = pad(`{shape} {i}`, around(i, total, 16, math.pi / 4))
				button(marker, "Encounter.Boss047.Align", 1, function(player)
					if solved[i] then
						return
					end
					if not isTrue[i] then
						-- a false star is a marked trap: it bursts on whoever touches it
						local character = player.Character
						local humanoid = character and character:FindFirstChildOfClass("Humanoid")
						if humanoid then
							hit({ player = player, humanoid = humanoid })
						end
						return
					end
					solved[i] = true
					count += 1
					marker.Color = COLORS.done
					credit(player)
					if count == trueCount then
						expose()
					end
				end)
			end
		elseif verb == "abort" then
			local cycles = mechanic.count or 2
			local lever = pad(Text.get("Encounter.Boss047.AbortLever"), around(1, 1, 14))
			local cycle = 1
			local deadline = os.clock() + Bosses047.AbortSeconds
			local label = Text.format("Encounter.Boss047.Cycle", { cycle = cycle, cycles = cycles })
			Build.sign(lever, label, COLORS.charged)
			local function sign()
				local gui = lever:FindFirstChildOfClass("BillboardGui")
				local text = gui and gui:FindFirstChildOfClass("TextLabel")
				if text then
					text.Text = Text.format("Encounter.Boss047.CycleLeft", {
						cycle = cycle,
						cycles = cycles,
						seconds = math.max(0, math.ceil(deadline - os.clock())),
					})
				end
			end
			button(lever, "Encounter.Boss047.Abort", 1, function(player)
				if cycle > cycles then
					return
				end
				credit(player)
				cycle += 1
				deadline = os.clock() + Bosses047.AbortSeconds
				if cycle > cycles then
					lever.Color = COLORS.done
					expose()
				end
			end)
			task.spawn(function()
				while alive() and cycle <= cycles do
					sign()
					if os.clock() >= deadline then
						-- the reserve empties: the whole marked arena drains, the cycle restarts
						for _, target in playersInArena() do
							hit(target)
						end
						deadline = os.clock() + Bosses047.AbortSeconds
					end
					task.wait(0.5)
				end
			end)
		elseif verb == "strike" then
			local name = (mechanic.parts or { "Weak point" })[1]
			local base = entry.model:GetAttribute("BaseMaxHealth")
			local needed = Bosses047.StrikeHealth * (if typeof(base) == "number" then base else boss.stats.hp)
			local model = Instance.new("Model")
			model.Name = name
			local root = Build.part(
				model,
				"HumanoidRootPart",
				Vector3.new(4, 4, 4),
				flatCFrame(entry.center, Vector3.new(0, 0, -12), 3),
				COLORS.weak,
				Enum.Material.Neon
			)
			root.CanCollide = false
			local humanoid = Instance.new("Humanoid")
			humanoid.MaxHealth = 1e6
			humanoid.Health = 1e6
			humanoid.DisplayName = name
			humanoid.Parent = model
			model.PrimaryPart = root
			model:SetAttribute("LegalHunt", true)
			model:SetAttribute("Prop", true)
			model:SetAttribute("EncounterProtected", mechanic.window == true)
			model.Parent = scenery
			CollectionService:AddTag(model, MapTags.Npc)
			Build.sign(root, name, Color3.new(1, 1, 1))
			local dealt = 0
			weakPoints[humanoid] = function(player: Player, amount: number)
				humanoid.Health = humanoid.MaxHealth -- never dies (no kill facts)
				if not alive() or model:GetAttribute("EncounterProtected") then
					return
				end
				if not services.raid:IsInRun(player) or not MovementGuard.withinRange(player, entry.center, radius) then
					return
				end
				dealt += amount
				credit(player)
				if dealt >= needed then
					weakPoints[humanoid] = nil
					model:Destroy()
					expose()
				end
			end
			table.insert(ownWeak, humanoid)
			if mechanic.window then
				task.spawn(function()
					while alive() and model.Parent do
						task.wait(Bosses047.WindowClosedSeconds)
						if not alive() or not model.Parent then
							return
						end
						model:SetAttribute("EncounterProtected", false)
						root.Color = COLORS.charged
						task.wait(Bosses047.WindowOpenSeconds)
						if not alive() or not model.Parent then
							return
						end
						model:SetAttribute("EncounterProtected", true)
						root.Color = COLORS.weak
					end
				end)
			end
		end
	end

	-- after the boss took damage: a crossed threshold ends the phase there
	function controller.damaged()
		if entry.humanoid.Health <= 0 then
			return
		end
		local fraction = entry.humanoid.Health / math.max(1, entry.humanoid.MaxHealth)
		local keep, advance = Rules.clamp(boss, entry.phase, fraction)
		if advance then
			entry.humanoid.Health = keep * entry.humanoid.MaxHealth
			setup(entry.phase + 1)
		end
	end
	controller.phase = setup
	function controller.destroy()
		generation += 1
		clearWeak()
		scenery:Destroy()
		recovery:Destroy()
	end
	entry.controller = controller
	setup(1)
	return controller
end

return table.freeze(Arena)
