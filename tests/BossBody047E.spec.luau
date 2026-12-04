--!strict
-- 0.47 E closure OB-E-30a + OB-E-31 (docs/audits/0.47/OBLIGATIONS.md):
--   * each of the 16 permanent bosses has its own greybox body
--     (Config/BossBodies047, Enemies/BossBody) with a distinct silhouette,
--     scale, palette and signature prop, on an AI root of the stand-in
--     Guards type's size; a ServerStorage.BossAssets / MapAssets model named
--     by the boss key replaces the greybox;
--   * the 8 new bosses' recovery lane + permanent gate face their bible exit
--     room (Config/Exploration047), failing closed (no arena, Start_ refuses,
--     warned, listed) when the exit site is not built;
--   * caravan wagons drive the district road network (Util/RouteNetwork)
--     between stops; a disconnected leg is the counted straight segment.
-- Runtime: docs/audits/0.47/E/BOSSES.md section 9, CARAVANS_HAZARDS.md section 6.

local Services = require("./lib/Services")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Roblox = require("@lune/roblox")
	local fs = require("@lune/fs")
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Bodies = Runtime.require(Shared .. "Config/BossBodies047")
	local Bosses047 = Runtime.require(Shared .. "Config/Bosses047")
	local Guards = Runtime.require(Shared .. "Config/Guards")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local Caravans = Runtime.require(Shared .. "Config/Caravans047")
	local Catalog = Runtime.require(Server .. "Util/AuthoredCatalog")
	local Rules = Runtime.require(Server .. "Util/BossRules047")
	local CaravanRules = Runtime.require(Server .. "Util/CaravanRules")
	local RouteNetwork = Runtime.require(Server .. "Util/RouteNetwork")
	local Vector3 = Runtime.Vector3
	local CFrame = Runtime.CFrame

	local INHERITED = { "H.B1", "H.B2", "S.B1", "S.B2", "M.B1", "M.B2", "A.B1", "A.B2" }
	-- bible Encounters_80 `exit` of the eight new permanent bosses
	local BIBLE_EXIT = {
		["GDE.Boss.01"] = "GDE.Site.H.D04.4.exit",
		["GDE.Boss.02"] = "GDE.Site.H.D08.4.exit",
		["GDE.Boss.03"] = "GDE.Site.S.D07.4.exit",
		["GDE.Boss.04"] = "GDE.Site.S.D10.4.exit",
		["GDE.Boss.05"] = "GDE.Site.M.D05.4.exit",
		["GDE.Boss.06"] = "GDE.Site.M.D09.4.exit",
		["GDE.Boss.07"] = "GDE.Site.A.D09.4.exit",
		["GDE.Boss.08"] = "GDE.Site.A.D08.4.exit",
	}
	local inheritedEnemy: { [string]: string } = {}
	do
		local arena = fs.readFile("src/server/Util/AuthoredArena.luau")
		for _, id in INHERITED do
			local escaped = string.gsub(id, "%.", "%%.")
			inheritedEnemy[id] = assert(string.match(arena, `%["{escaped}"%] = encounter%(%s*"(%w+)"`))
		end
	end
	local function standIn(id: string): string
		return if Bosses047.ById[id] then Bosses047.ById[id].enemy else inheritedEnemy[id]
	end
	local function allIds(): { string }
		local ids = table.clone(INHERITED)
		for _, boss in Bosses047.List do
			table.insert(ids, boss.id)
		end
		return ids
	end

	-- a fresh module with real Roblox instances; `storage` = the ServerStorage
	local function load(path: string, storage: any?, extraModules: { [string]: any }?): (any, { string }, any)
		local env = Services.engine(Runtime, { ServerStorage = storage or Roblox.Instance.new("Folder") })
		local world = Roblox.Instance.new("Folder")
		env.workspace = world
		env.Instance = Roblox.Instance
		local warnings: { string } = {}
		env.warn = function(text)
			table.insert(warnings, tostring(text))
		end
		env.__modules = extraModules
		return Runtime.loadFresh(path, env), warnings, world
	end

	local function spec(id: string): any
		local def = Guards[standIn(id)]
		return {
			name = id,
			color = def.color,
			health = def.health,
			walkSpeed = def.walkSpeed,
			size = def.size,
		}
	end

	describe("OB-E-30a | sixteen permanent bosses, sixteen bodies", function()
		it("every permanent boss (8 inherited + 8 new) has exactly one body; nothing else has one", function()
			local ids = allIds()
			expect(#ids).toBe(16)
			expect(#Bodies.List).toBe(16)
			for _, id in ids do
				expect(`{id} {Bodies.ById[id] ~= nil}`).toBe(`{id} true`)
			end
			for _, body in Bodies.List do
				expect(`{body.id} {table.find(ids, body.id) ~= nil}`).toBe(`{body.id} true`)
			end
		end)

		it(
			"each body is distinct: silhouette, palette, scale + shapes, one focal part and its signature prop",
			function()
				local silhouettes, palettes, shapes = {}, {}, {}
				for _, body in Bodies.List do
					expect(#body.source > 20).toBe(true)
					expect(body.scale >= 1.2 and body.scale <= 3).toBe(true)
					expect(#body.parts >= 4 and #body.parts <= 10).toBe(true) -- lean (FA-0.47-08)
					local focal, props, signature = 0, 0, { tostring(body.scale) }
					for _, part in body.parts do
						focal += if part.focal then 1 else 0
						if part.prop then
							props += 1
							expect(part.name).toBe(body.prop)
						end
						table.insert(signature, `{part.shape}:{part.size}`)
						expect(body.palette[part.tone] ~= nil).toBe(true)
					end
					expect(`{body.id} focal {focal} props {props}`).toBe(`{body.id} focal 1 props 1`)
					table.sort(signature)
					local key = table.concat(signature, "|")
					local colors = `{body.palette.primary}/{body.palette.glow}`
					for name, seen in { silhouette = silhouettes, palette = palettes, shape = shapes } do
						local value = if name == "silhouette"
							then body.silhouette
							elseif name == "palette" then colors
							else key
						expect(`{name} {body.id} {seen[value] or "unique"}`).toBe(`{name} {body.id} unique`)
						seen[value] = body.id
					end
				end
			end
		)

		it("the new bosses' body text is their bible art identity (Bosses047 names match)", function()
			-- the source text is the bible art_identity / presentation_and_counterplay
			-- (the catalogue audit compares the rest of the bible record)
			expect(string.find(Bodies.ById["GDE.Boss.01"].source, "waterwheel", 1, true) ~= nil).toBe(true)
			expect(string.find(Bodies.ById["GDE.Boss.05"].source, "missing seventh", 1, true) ~= nil).toBe(true)
			expect(string.find(Bodies.ById["H.B1"].source, "Bell silhouette", 1, true) ~= nil).toBe(true)
		end)

		it("greybox build: the AI root and hip height are the stand-in type's (AI ranges unchanged)", function()
			local BossBody = load(Server .. "Enemies/BossBody")
			for _, id in allIds() do
				local s = spec(id)
				local rootScale = s.size or 1
				local model, humanoid, root = BossBody.build(id, s, Vector3.new(10, 0, -4))
				expect(model ~= nil and humanoid ~= nil and root ~= nil).toBe(true)
				expect(model.PrimaryPart).toBe(root)
				expect(root.Name).toBe("HumanoidRootPart")
				expect((root.Size - Vector3.new(2, 2, 1) * rootScale).Magnitude < 1e-4).toBe(true)
				expect((root.CFrame.Position - Vector3.new(10, 3 * rootScale, -4)).Magnitude < 1e-4).toBe(true)
				expect(math.abs(humanoid.HipHeight - 2 * rootScale) < 1e-4).toBe(true)
				expect(humanoid.MaxHealth).toBe(s.health)
				expect(humanoid.WalkSpeed).toBe(s.walkSpeed)
				expect(model:GetAttribute("BossBody")).toBe("greybox")
				expect(model:GetAttribute("BossBodyKey")).toBe(id)
				local heads, visuals, props = 0, 0, 0
				for _, child in model:GetChildren() do
					if child:IsA("BasePart") and child ~= root then
						visuals += 1
						heads += if child.Name == "Head" then 1 else 0
						props += if child:GetAttribute("SignatureProp") then 1 else 0
						expect(child.Anchored).toBe(false)
						expect(child.CanCollide).toBe(false)
						expect(child.Massless).toBe(true)
						local weld = child:FindFirstChildOfClass("WeldConstraint")
						expect(weld ~= nil and weld.Part0 == root).toBe(true)
					end
				end
				expect(`{id} {visuals} {heads} {props}`).toBe(`{id} {#Bodies.ById[id].parts} 1 1`)
			end
		end)

		it("asset drop-in: a BossAssets (else MapAssets) model named by the boss key replaces the greybox", function()
			local storage = Roblox.Instance.new("Folder")
			local assets = Roblox.Instance.new("Folder")
			assets.Name = "BossAssets"
			assets.Parent = storage
			local art = Roblox.Instance.new("Model")
			art.Name = "GDE.Boss.01"
			local base = Roblox.Instance.new("Part")
			base.Name = "Base"
			base.CFrame = CFrame.new(100, 50, 100)
			base.Anchored = true
			base.Parent = art
			local head = Roblox.Instance.new("Part")
			head.Name = "Head"
			head.CFrame = CFrame.new(100, 58, 100)
			head.Anchored = true
			head.Parent = art
			art.PrimaryPart = base
			art.Parent = assets
			local mapAssets = Roblox.Instance.new("Folder")
			mapAssets.Name = "MapAssets"
			mapAssets.Parent = storage
			local mapArt = art:Clone()
			mapArt.Name = "H.B1"
			mapArt.PrimaryPart = mapArt:FindFirstChild("Base")
			mapArt.Parent = mapAssets
			local BossBody = load(Server .. "Enemies/BossBody", storage)
			expect(BossBody.assetFor("GDE.Boss.01")).toBe(art)
			expect(BossBody.assetFor("H.B1")).toBe(mapArt)
			expect(BossBody.assetFor("GDE.Boss.02")).toBe(nil)
			local model, _, root = BossBody.build("GDE.Boss.01", spec("GDE.Boss.01"), Vector3.new(0, 0, 0))
			expect(model:GetAttribute("BossBody")).toBe("asset")
			local skin = model:FindFirstChild("Skin")
			expect(skin ~= nil).toBe(true)
			-- its PrimaryPart stands on the ground point; the rest keeps its offset
			expect(skin:FindFirstChild("Base").CFrame.Position).toBe(Vector3.new(0, 0, 0))
			expect(skin:FindFirstChild("Head").CFrame.Position).toBe(Vector3.new(0, 8, 0))
			expect(skin:FindFirstChild("Head"):FindFirstChildOfClass("WeldConstraint").Part0).toBe(root)
			expect(skin:FindFirstChild("Head").Anchored).toBe(false)
			-- no greybox part beside the art; the source art is untouched
			for _, child in model:GetChildren() do
				expect(child:IsA("BasePart") and child ~= root).toBe(false)
			end
			expect(art:FindFirstChild("Base").CFrame.Position).toBe(Vector3.new(100, 50, 100))
			-- the other bosses keep their greybox
			local other = BossBody.build("GDE.Boss.02", spec("GDE.Boss.02"), Vector3.new(0, 0, 0))
			expect(other:GetAttribute("BossBody")).toBe("greybox")
		end)

		it("an unknown key builds nothing (warned): the spawn is refused, never a generic body", function()
			local BossBody, warnings = load(Server .. "Enemies/BossBody")
			expect(BossBody.build("EB.EV11.M", spec("H.B1"), Vector3.zero)).toBe(nil)
			expect(#warnings).toBe(1)
		end)

		it("AIService builds a boss body only when asked; summons never wear it", function()
			local source = fs.readFile("src/server/Services/Map/AIService.luau")
			expect(string.find(source, "if opts.body then", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "BossBody.build(opts.body, spec, position)", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "summonOpts.body = nil", 1, true) ~= nil).toBe(true)
		end)

		it("Regression | E-BENCH-1: a permanent boss never mends through the rank RetreatHeal tactic", function()
			-- Studio E-BENCH-1: Reedwheel (Elite rank) healed ~24 % per retreat in
			-- phase 3, undoing exposure-window damage. Its rank still grants it...
			local EnemyTactics = Runtime.require(Server .. "Util/EnemyTactics")
			local traits = EnemyTactics.traits(Guards.MineGolem :: any, true)
			expect(traits.RetreatHeal).toBe(true)
			-- ...but a body-spawned (permanent) boss drops it, and Cover, at spawn.
			local source = fs.readFile("src/server/Services/Map/AIService.luau")
			local at = string.find(source, "if opts.body then\n\t\t-- 0.47 E-BENCH-1", 1, true)
			expect(at ~= nil).toBe(true)
			local block = string.sub(source, at :: number, (at :: number) + 600)
			expect(string.find(block, "traits.RetreatHeal = false", 1, true) ~= nil).toBe(true)
			expect(string.find(block, "traits.Cover = false", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("OB-E-31 | the new bosses' recovery lane leads to their bible exit", function()
		it("each new boss's bible exit resolves to its built exit room", function()
			for _, boss in Bosses047.List do
				expect(boss.exit).toBe(BIBLE_EXIT[boss.id])
				local room, site = Rules.exitRoom(boss, Exploration.SiteById)
				expect(`{boss.id} {room ~= nil}`).toBe(`{boss.id} true`)
				local siteId = string.match(boss.exit, "^(.+)%.exit$")
				expect(site.id).toBe(siteId)
				local want
				for _, r in Exploration.SiteById[siteId].rooms do
					if r.id == "exit" then
						want = r.at
					end
				end
				expect(room).toBe(want)
			end
		end)

		it("the lane and the permanent gate face the exit room and name it (never +X by default)", function()
			local Arena047, warnings = load(Server .. "Util/BossArena047", nil, {
				FeatureFlags = {
					isEnabled = function()
						return true
					end,
				},
			})
			local AuthoredArena = load(Server .. "Util/AuthoredArena")
			for _, boss in Bosses047.List do
				local center = assert(Arena047.arenaPosition(boss))
				local exit = assert(Arena047.exitFor(boss, center))
				local room = Rules.exitRoom(boss, Exploration.SiteById)
				local toward = Vector3.new(room.X - center.X, 0, room.Z - center.Z).Unit
				expect((exit.direction - toward).Magnitude < 1e-6).toBe(true)
				expect(exit.exit).toBe(BIBLE_EXIT[boss.id])
				local folder = AuthoredArena.fixtures(center, 60, boss.name, exit)
				local gate = folder:FindFirstChild("PermanentGate")
				local lane = folder:FindFirstChild("RecoveryLane")
				expect(gate:GetAttribute("ExitAnchor")).toBe(boss.exit)
				expect(lane:GetAttribute("ExitAnchor")).toBe(boss.exit)
				-- the gate stands just outside the arena, on the line to the exit room
				local flatGate = Vector3.new(gate.CFrame.Position.X - center.X, 0, gate.CFrame.Position.Z - center.Z)
				expect(math.abs(flatGate.Magnitude - 66) < 1e-3).toBe(true)
				expect(flatGate.Unit:Dot(toward) > 0.9999).toBe(true)
				-- the lane runs along that line (its long Z axis)
				expect(math.abs(lane.CFrame.LookVector:Dot(toward)) > 0.9999).toBe(true)
				expect(lane.Size.Z > lane.Size.X).toBe(true)
			end
			expect(#warnings).toBe(0)
			-- the inherited arenas keep the bible "marked public recovery lane" on +X, no exit anchor
			local plain = AuthoredArena.fixtures(Vector3.zero, 80, "H.B1")
			expect(plain:FindFirstChild("PermanentGate").CFrame.Position).toBe(Vector3.new(86, 13, 0))
			expect(plain:FindFirstChild("PermanentGate"):GetAttribute("ExitAnchor")).toBe(nil)
		end)

		it("fail closed: an unbuilt exit site places no arena, is warned once and listed", function()
			local Arena047, warnings = load(Server .. "Util/BossArena047", nil, {
				FeatureFlags = {
					isEnabled = function()
						return true
					end,
				},
			})
			local broken = table.clone(Bosses047.ById["GDE.Boss.01"])
			broken.exit = "GDE.Site.H.D04.99.exit"
			local room, reason = Rules.exitRoom(broken, Exploration.SiteById)
			expect(room).toBe(nil)
			expect(string.find(reason, "not built", 1, true) ~= nil).toBe(true)
			local noRoom = table.clone(broken)
			noRoom.exit = "GDE.Site.H.D04.4.vault"
			expect((Rules.exitRoom(noRoom, Exploration.SiteById))).toBe(nil)
			expect(Arena047.arenaPosition(broken)).toBe(nil)
			expect(Arena047.exitFor(broken, Vector3.zero)).toBe(nil)
			expect(Arena047.exitFailures["GDE.Boss.01"] ~= nil).toBe(true)
			expect(#warnings).toBe(1)
			expect(string.find(warnings[1], "OB-E-31 fail closed", 1, true) ~= nil).toBe(true)
			-- a resolved call clears the listing
			expect(Arena047.exitFor(Bosses047.ById["GDE.Boss.01"], Vector3.zero) ~= nil).toBe(true)
			expect(Arena047.exitFailures["GDE.Boss.01"]).toBe(nil)
		end)

		it(
			"EncounterService refuses a new boss with an unresolved exit and passes every permanent boss its body",
			function()
				local spawned: { any } = {}
				local exitOk = true
				local real = load(Server .. "Util/BossArena047", nil, {
					FeatureFlags = {
						isEnabled = function()
							return true
						end,
					},
				})
				local service = load(Server .. "Services/Map/EncounterService", nil, {
					FeatureFlags = {
						isEnabled = function()
							return true
						end,
					},
					Net = {
						get = function()
							return { FireClient = function() end }
						end,
					},
					BossArena047 = {
						defs = real.defs,
						exitFor = function()
							return if exitOk then {} else nil
						end,
						begin = function() end,
						damaged = function() end,
					},
					AuthoredArena = { defs = {}, begin = function() end, killed = function() end },
				})
				service:Init({
					AIService = {
						Spawn = function(_, enemy, _position, options)
							table.insert(spawned, { enemy = enemy, options = options })
							return nil -- the encounter itself is not under test here
						end,
					},
				})
				exitOk = false
				expect(service:Start_("GDE.Boss.01", Vector3.zero)).toBe(nil)
				expect(#spawned).toBe(0)
				exitOk = true
				service:Start_("GDE.Boss.01", Vector3.zero)
				expect(#spawned).toBe(1)
				expect(spawned[1].enemy).toBe("MineGolem") -- the Guards type still drives the AI
				expect(spawned[1].options.body).toBe("GDE.Boss.01")
				expect(spawned[1].options.leash).toBe(60)
				local source = fs.readFile("src/server/Services/Map/EncounterService.luau")
				-- inherited permanent bosses get their body too (never event / quest variants)
				expect(
					string.find(
						source,
						"bosses047On() and BossBodies047.ById[def.id] and not def.variant and not def.quest and not event",
						1,
						true
					) ~= nil
				).toBe(true)
			end
		)
	end)

	describe("OB-E-30a | caravan wagons drive the road network", function()
		local World = load(Server .. "Util/AuthoredWorld")
		local function graphFor(region: string): any
			return CaravanRules.network(Catalog.Regions[region].districts, World.anchorPosition)
		end

		it("the network is the catalog district roads on the route anchors", function()
			for regionId, def in Catalog.Regions do
				local graph = graphFor(regionId)
				for _, district in def.districts do
					expect(graph.nodes[district.id]).toBe(World.anchorPosition(district.id .. ".route"))
					for _, neighbor in district.neighbors do
						expect(`{district.id}-{neighbor} {graph.edges[district.id][neighbor] ~= nil}`).toBe(
							`{district.id}-{neighbor} true`
						)
					end
				end
			end
		end)

		it("every caravan leg follows network nodes from stop to stop (no straight fallback)", function()
			local straight = 0
			for _, caravan in Caravans.List do
				local graph = graphFor(caravan.region)
				for i = 1, #caravan.route - 1 do
					local a, b = caravan.route[i], caravan.route[i + 1]
					local fromStop = graph.nodes[a] + Vector3.new(Caravans.StopSideOffset, 0, 0)
					local toStop = graph.nodes[b] + Vector3.new(Caravans.StopSideOffset, 0, 0)
					local points, nodes = CaravanRules.legPath(graph, a, b, fromStop, toStop)
					if not nodes then
						straight += 1
					else
						expect(points[1]).toBe(fromStop)
						expect(points[#points]).toBe(toStop)
						expect(#points).toBe(#nodes + 2)
						for n, id in nodes do
							expect(points[n + 1]).toBe(graph.nodes[id])
							if n > 1 then
								expect(graph.edges[nodes[n - 1]][id] ~= nil).toBe(true)
							end
						end
						-- the wagon is on the road (between the two route nodes) mid-leg
						local mid = CaravanRules.along(points, 0.5)
						expect((mid - graph.nodes[a]:Lerp(graph.nodes[b], 0.5)).Magnitude < 1e-3).toBe(true)
					end
				end
			end
			expect(straight).toBe(0)
		end)

		it("a leg the network does not connect is the documented straight segment", function()
			local graph = RouteNetwork.new()
			RouteNetwork.addNode(graph, "X", Vector3.new(0, 0, 0))
			RouteNetwork.addNode(graph, "Y", Vector3.new(100, 0, 0))
			local points, nodes = CaravanRules.legPath(graph, "X", "Y", Vector3.new(0, 0, 10), Vector3.new(100, 0, 10))
			expect(nodes).toBe(nil)
			expect(#points).toBe(2)
			local source = fs.readFile("src/server/Services/Map/CaravanService.luau")
			expect(string.find(source, "pathStats.straight += 1", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "function CaravanService:PathStats()", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "CaravanRules.along(leg, where.alpha)", 1, true) ~= nil).toBe(true)
		end)

		it("along: position by length, heading of the current segment", function()
			local points = { Vector3.new(0, 0, 0), Vector3.new(10, 0, 0), Vector3.new(10, 0, 30) }
			local at, dir = CaravanRules.along(points, 0.25)
			expect(at).toBe(Vector3.new(10, 0, 0))
			expect(dir).toBe(Vector3.new(1, 0, 0))
			at, dir = CaravanRules.along(points, 0.5)
			expect(at).toBe(Vector3.new(10, 0, 10))
			expect(dir).toBe(Vector3.new(0, 0, 1))
			at = CaravanRules.along(points, 1)
			expect(at).toBe(Vector3.new(10, 0, 30))
			at, dir = CaravanRules.along({ Vector3.new(1, 2, 3) }, 0.5)
			expect(at).toBe(Vector3.new(1, 2, 3))
			expect(dir).toBe(Vector3.zero)
		end)
	end)
end
