--!strict
local Roblox = require("@lune/roblox")
local Services = require("./lib/Services")

return function(Runtime: any, Test: any)
	local it, expect = Test.it, Test.expect

	it("builds all authored districts, new sockets and extraction gate bindings from the catalogs", function()
		local counts = { H = 77, S = 150, M = 165, A = 180 }
		for region, expected in counts do
			local tags: { [string]: { any } } = {}
			local env = Services.engine(Runtime, {
				CollectionService = {
					GetTagged = function(_, tag)
						return tags[tag] or {}
					end,
					AddTag = function(_, instance, tag)
						tags[tag] = tags[tag] or {}
						table.insert(tags[tag], instance)
					end,
				},
			})
			env.Instance = Roblox.Instance
			if region == "H" then
				tags.Channel = {}
				for _, id in { "H.G1", "H.G3", "H.G6" } do
					local gate = Roblox.Instance.new("Part")
					gate:SetAttribute("GateId", id)
					table.insert(tags.Channel, gate)
				end
			end
			local world = Runtime.loadFresh("ServerScriptService/Server/Util/AuthoredWorld", env)
			local flags = Runtime.require("ReplicatedStorage/Shared/Util/FeatureFlags")
			expect(flags.isEnabled("AuthoredWorld")).toBe(false)
			local layout = world.region(region)
			expect(#layout.root:GetChildren()).toBeAtLeast(10)
			expect(#layout.spawns).toBe(2)
			expect(#layout.gates + (if region == "H" then 3 else 0)).toBe(7)
			expect(#tags.Container).toBe(expected)
			expect(#tags.EnemySpawn).toBe(8)
			expect(#tags.EncounterArena).toBe(2)
			expect(#tags.AtlasSite).toBe(10)
			local ids = {}
			for _, socket in tags.Container do
				local id = socket:GetAttribute("SocketId")
				assert(id and not ids[id], "Missing or duplicate socket identity")
				ids[id] = true
			end
		end
	end)

	it("requires the actual ordered controls, carried tokens and dial settings for every regional secret", function()
		local puzzles = Runtime.require("ServerScriptService/Server/Util/SecretPuzzles")
		local count = 0
		for id, stages in puzzles.layouts do
			local state = {}
			expect(puzzles.input(state, id, 3, 1, true)).toBe(false)
			for index, spec in stages do
				if spec.ebb then
					expect(puzzles.input(state, id, index, 1, false)).toBe(false)
				end
				if spec.kind == "dials" then
					expect(puzzles.input(state, id, index, #spec.controls + 1, true)).toBe(false)
					for i, value in spec.answer do
						for _ = 1, value do
							puzzles.input(state, id, index, i, true)
						end
					end
					expect(puzzles.input(state, id, index, #spec.controls + 1, true)).toBe(true)
				elseif spec.kind == "inspect" then
					for i = 1, #spec.controls do
						puzzles.input(state, id, index, i, true)
					end
				elseif spec.answer then
					for _, i in spec.answer do
						puzzles.input(state, id, index, i, true)
					end
				else
					expect(puzzles.input(state, id, index, 1, true)).toBe(true)
				end
				expect(state.step).toBe(index + 1)
			end
			count += 1
		end
		expect(count).toBe(20)
	end)

	it("settles a disconnected contributor on return and excludes a wiped attempt", function()
		local env, fakes = Services.engine(Runtime)
		local queued = {}
		env.task = {
			spawn = function(fn)
				table.insert(queued, fn)
			end,
			defer = function(fn, p)
				fn(p)
			end,
			delay = function() end,
		}
		env.__modules = { FeatureFlags = {
			isEnabled = function()
				return true
			end,
		} }
		local awards = Runtime.loadFresh("ServerScriptService/Server/Services/Common/ActivityAwardService", env)
		local loaded
		local data = {}
		local d = {
			GetData = function(_, p)
				return data[p]
			end,
			OnLoaded = function(_, fn)
				loaded = fn
			end,
		}
		local count = 0
		awards:Init({
			DataService = d,
			InventoryService = {
				CreateItem = function(_, id)
					return { id = id }
				end,
				AddToStash = function()
					count += 1
					return true
				end,
			},
			ReceiptService = {
				Claim = function(_, p, key, _, fn)
					local save = data[p]
					if save.seen[key] then
						return "duplicate"
					end
					fn(save)
					save.seen[key] = true
					return "committed"
				end,
			},
		})
		d.IsUsingMock = function()
			return true
		end
		awards:Start()
		table.clear(queued)
		local players = {}
		for i = 1, 2 do
			local p = Services.player(i, fakes.Players)
			data[p] = { Progress = {}, Quests = {}, seen = {} }
			players[i] = p
			awards:Track(p, "test-instance", i, "H.B1")
		end
		awards:Close("test-instance", 2, "H.B1", "Encounter", { 2 }, "H.I1", 0)
		queued[1]()
		expect(count).toBe(0)
		for _, p in players do
			loaded(p)
			loaded(p)
		end
		expect(count).toBe(1)
		expect(next(data[players[1]].Progress.PendingActivities)).toBeNil()
	end)

	it("starts all regional event variants and closes their extraction signals", function()
		local env = Services.engine(Runtime)
		local world = Roblox.Instance.new("Folder")
		env.workspace = world
		env.Instance = Roblox.Instance
		local closers = {}
		env.task = {
			spawn = function() end,
			delay = function(_, fn)
				table.insert(closers, fn)
			end,
		}
		local prompts = {}
		env.__modules = {
			Prompts = {
				create = function(part)
					prompts[part.Name] = true
					return {}
				end,
				onTriggered = function() end,
			},
		}
		local loaded = Runtime.loadFresh("ServerScriptService/Server/Util/AuthoredFieldEvents", env)
		local catalog = Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog")
		local count = 0
		local bosses = 0
		local signals = 0
		local ordinary = 0
		local services = {
			extraction = {
				EventWindow = function()
					return function(open)
						if not open then
							signals += 1
						end
					end
				end,
			},
			encounter = {
				Start_ = function(_, id)
					bosses += 1
					local model = Roblox.Instance.new("Model")
					return { Destroying = Services.signal(), name = id, model = model }
				end,
			},
			state = { SetTruce = function() end },
			awards = {
				Close = function()
					ordinary += 1
				end,
			},
			ai = {
				Spawn = function()
					return nil
				end,
			},
			announce = function() end,
		}
		for _, event in catalog.Events do
			for _, variant in event.variants do
				table.clear(prompts)
				count += 1
				local now = os.time()
				loaded.start(
					event,
					variant,
					{ id = variant.name, startsAt = now, endsAt = now + 120 },
					Roblox.Vector3.zero,
					services
				)
				if not variant.encounter then
					assert(next(prompts), variant.name .. " did not install its gameplay controls")
				end
				table.remove(closers, 1)()
			end
		end
		expect(count).toBe(28)
		expect(bosses).toBe(4)
		expect(ordinary).toBe(24)
		expect(signals).toBe(28)
	end)

	it("resolves housing assignments to their exact place without replacing the legacy destination", function()
		local env = Services.engine(Runtime)
		env.__modules = {
			Places = {
				ById = {
					[100] = { kind = "Neighborhood" },
					[101] = { kind = "Neighborhood", neighborhoodId = "H.HOME" },
					[102] = { kind = "Neighborhood", neighborhoodId = "S.HOME" },
					[103] = { kind = "Neighborhood", neighborhoodId = "M.HOME" },
					[104] = { kind = "Neighborhood", neighborhoodId = "A.HOME" },
				},
				StudioDefault = { kind = "Tavern" },
			},
		}
		local places = Runtime.loadFresh("ReplicatedStorage/Shared/Util/PlaceInfo", env)
		local catalog = Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog")
		local expected = { Willowbrook = 101, Silvergrove = 102, Mooncrest = 103, Aetherhaven = 104 }
		for name, placeId in expected do
			expect(places.placeIdFor("Neighborhood", catalog.NeighborhoodIdsByPropertyName[name])).toBe(placeId)
		end
		expect(places.placeIdFor("Neighborhood")).toBe(100)
		expect(places.placeIdFor("Neighborhood", "missing")).toBeNil()
	end)

	it("builds every housing hub and publishes local anchors for its schedule actors", function()
		for _, region in { "H", "S", "M", "A" } do
			local anchors: { [string]: boolean } = {}
			local env = Services.engine(Runtime, {
				CollectionService = {
					GetTagged = function()
						return {}
					end,
					AddTag = function(_, instance, tag)
						if tag == "Anchor" then
							anchors[instance:GetAttribute("Anchor")] = true
						end
					end,
				},
			})
			env.Instance = Roblox.Instance
			local world = Runtime.loadFresh("ServerScriptService/Server/Util/AuthoredWorld", env)
			local root = Roblox.Instance.new("Folder")
			local id = region .. ".HOME"
			local authoredBeforeParenting = Roblox.Instance.new("Part")
			authoredBeforeParenting:SetAttribute("Anchor", id .. ".route")
			authoredBeforeParenting.Parent = root
			world.neighborhood(root, id)
			expect(root:GetAttribute("AuthoredSiteId")).toBe(id)
			expect(anchors[id .. ".N1.work"]).toBe(true)
			expect(anchors[id .. ".shelter"]).toBe(true)
			expect(anchors[id .. ".route"]).toBeNil()
		end
	end)
end
