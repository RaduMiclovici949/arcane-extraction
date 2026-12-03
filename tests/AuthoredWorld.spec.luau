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

	-- shared harness: a fresh ActivityAwardService with fake data / bag / receipts
	local function awardHarness(bagSize: number, reserved: any?)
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
		local notices = {}
		env.__modules = {
			FeatureFlags = {
				isEnabled = function()
					return true
				end,
			},
			Net = {
				get = function()
					return {
						FireClient = function(_, _, text)
							table.insert(notices, text)
						end,
					}
				end,
			},
		}
		local awards = Runtime.loadFresh("ServerScriptService/Server/Services/Common/ActivityAwardService", env)
		local h = {
			notices = notices,
			awards = awards,
			queued = queued,
			data = {},
			stashed = 0,
			fakes = fakes,
			bagSize = bagSize,
		}
		local d = {
			GetData = function(_, p)
				return h.data[p]
			end,
			OnLoaded = function(_, fn)
				h.loaded = fn
			end,
			IsUsingMock = function()
				return true
			end,
		}
		awards:Init({
			ReservedDropService = reserved,
			DataService = d,
			InventoryService = {
				CreateItem = function(_, id)
					return { id = id }
				end,
				AddToStash = function()
					h.stashed += 1 -- F04: event loot must never take this path
					return true
				end,
				GetFreeBagSlots = function(_, p)
					local run = h.data[p].Run
					return if run then math.max(0, h.bagSize - #run.Carried) else 0
				end,
				CreateIntoBag = function(_, p, id)
					local run = h.data[p].Run
					if not run or #run.Carried >= h.bagSize then
						return nil
					end
					local item = { id = id }
					table.insert(run.Carried, item)
					return item
				end,
			},
			ReceiptService = {
				Claim = function(_, p, key, _, fn)
					local save = h.data[p]
					if save.seen[key] then
						return "duplicate"
					end
					local ok, problem = pcall(fn, save)
					if not ok then
						return "rejected", tostring(problem)
					end
					save.seen[key] = true
					return "committed"
				end,
			},
		})
		awards:Start()
		table.clear(queued)
		return h
	end

	it("settles a disconnected contributor on return and excludes a wiped attempt", function()
		local h = awardHarness(10)
		local players = {}
		for i = 1, 2 do
			local p = Services.player(i, h.fakes.Players)
			h.data[p] = { Progress = {}, Quests = {}, seen = {}, Run = { StartedAt = 100, Carried = {} } }
			players[i] = p
			h.awards:Track(p, "test-instance", i, "H.B1")
		end
		h.awards:Close("test-instance", 2, "H.B1", "Encounter", { 2 }, "H.I1", 0)
		h.queued[1]()
		for _, p in players do
			h.loaded(p)
			h.loaded(p)
		end
		expect(#h.data[players[1]].Run.Carried).toBe(0) -- wiped attempt: nothing
		expect(#h.data[players[2]].Run.Carried).toBe(1) -- exactly once, into the bag
		expect(h.stashed).toBe(0)
		expect(next(h.data[players[1]].Progress.PendingActivities)).toBeNil()
	end)

	it(
		"Regression | 0.45 F04 event loot is at extraction risk: same run's bag, full bag waits, ended run forfeits",
		function()
			local h = awardHarness(1)
			local full = Services.player(1, h.fakes.Players)
			local gone = Services.player(2, h.fakes.Players)
			h.data[full] =
				{ Progress = {}, Quests = {}, seen = {}, Run = { StartedAt = 100, Carried = { { id = "x" } } } }
			h.data[gone] = { Progress = {}, Quests = {}, seen = {}, Run = { StartedAt = 100, Carried = {} } }
			h.awards:Track(full, "ev", 1, "H.EV1")
			h.awards:Track(gone, "ev", 1, "H.EV1")
			-- the second contributor extracts / dies before the event settles
			h.data[gone].Run = nil
			h.awards:Close("ev", 1, "H.EV1", "WorldEvent", { 1, 2 }, "H.I1", 0)
			h.queued[1]()
			h.loaded(full)
			h.loaded(full) -- a retry with the bag still full
			h.loaded(gone)
			-- full bag: nothing granted, the claim stays pending (no receipt used)
			expect(#h.data[full].Run.Carried).toBe(1)
			expect(h.data[full].seen["activity:ev"]).toBeNil()
			expect(h.data[full].Progress.PendingActivities.ev ~= nil).toBe(true)
			-- ended run: the item is forfeited, the claim closes once (no later grant)
			expect(h.data[gone].seen["activity:ev"]).toBe(true)
			expect(h.data[gone].Progress.PendingActivities.ev).toBeNil()
			h.data[gone].Run = { StartedAt = 200, Carried = {} } -- a later run gets nothing
			h.loaded(gone)
			expect(#h.data[gone].Run.Carried).toBe(0)
			-- room made: the next retry puts it in the bag, exactly once
			table.remove(h.data[full].Run.Carried, 1)
			h.loaded(full)
			h.loaded(full)
			expect(#h.data[full].Run.Carried).toBe(1)
			expect(h.data[full].Run.Carried[1].id).toBe("H.I1")
			expect(h.stashed).toBe(0)
		end
	)

	it("Regression | 0.46 QA46-01 a full bag settles the claim once as an owner-reserved ground drop", function()
		local drops = {}
		local canDrop = true
		local reserved = {
			CanDrop = function()
				return canDrop
			end,
			Drop = function(_, p, templateId, _, _, source)
				table.insert(drops, { owner = p, id = templateId, source = source })
				return true
			end,
		}
		local h = awardHarness(1, reserved)
		local full = Services.player(1, h.fakes.Players)
		local noBody = Services.player(2, h.fakes.Players)
		h.data[full] = { Progress = {}, Quests = {}, seen = {}, Run = { StartedAt = 100, Carried = { { id = "x" } } } }
		h.data[noBody] =
			{ Progress = {}, Quests = {}, seen = {}, Run = { StartedAt = 100, Carried = { { id = "x" } } } }
		h.awards:Track(full, "ev3", 1, "H.EV1")
		h.awards:Track(noBody, "ev3", 1, "H.EV1")
		canDrop = false -- the second player has no body to drop at when it settles
		h.awards:Close("ev3", 1, "H.EV1", "WorldEvent", { 1, 2 }, "H.I1", 0)
		canDrop = true
		h.queued[1]()
		h.loaded(full)
		h.loaded(full) -- a retry finds the receipt: no second drop
		expect(#drops).toBe(1)
		expect(drops[1].owner).toBe(full)
		expect(drops[1].id).toBe("H.I1")
		expect(drops[1].source).toBe("activity:ev3")
		expect(h.data[full].seen["activity:ev3"]).toBe(true)
		expect(h.data[full].Progress.PendingActivities.ev3).toBeNil()
		expect(#h.data[full].Run.Carried).toBe(1) -- not forced into the bag
		expect(h.stashed).toBe(0) -- never the stash
		-- no drop possible at settle time -> fallback: still pending, retried
		expect(h.data[noBody].Progress.PendingActivities.ev3 ~= nil).toBe(true)
		h.loaded(noBody)
		expect(#drops).toBe(2)
		expect(drops[2].owner).toBe(noBody)
		expect(h.data[noBody].Progress.PendingActivities.ev3).toBeNil()
	end)

	it(
		"0.46 FD46-02 a boss jackpot goes to its own player: bag first, the rest reserved, no false 'lost' notice",
		function()
			local drops = {}
			local reserved = {
				CanDrop = function()
					return true
				end,
				Drop = function(_, p, templateId)
					table.insert(drops, { owner = p, id = templateId })
					return true
				end,
			}
			local h = awardHarness(2, reserved)
			local lucky = Services.player(1, h.fakes.Players)
			local other = Services.player(2, h.fakes.Players)
			h.data[lucky] =
				{ Progress = {}, Quests = {}, seen = {}, Run = { StartedAt = 100, Carried = { { id = "x" } } } }
			h.data[other] = { Progress = {}, Quests = {}, seen = {}, Run = { StartedAt = 100, Carried = {} } }
			h.awards:Track(lucky, "boss1", 1, "S.B1")
			h.awards:Track(other, "boss1", 1, "S.B1")
			h.awards:Close("boss1", 1, "S.B1", "Encounter", { 1, 2 }, "S.I1", 0, { ["1"] = "Val_SilverportHeart" })
			h.queued[1]()
			h.loaded(lucky)
			h.loaded(other)
			h.loaded(lucky) -- retry: receipt already there, nothing twice
			-- lucky: 1 free slot -> the boss item fits, the 2-slot jackpot is reserved on the ground
			expect(#h.data[lucky].Run.Carried).toBe(2)
			expect(h.data[lucky].Run.Carried[2].id).toBe("S.I1")
			expect(#drops).toBe(1)
			expect(drops[1].owner).toBe(lucky)
			expect(drops[1].id).toBe("Val_SilverportHeart")
			-- the other participant gets only the boss item
			expect(#h.data[other].Run.Carried).toBe(1)
			expect(h.data[other].Run.Carried[1].id).toBe("S.I1")
			for _, text in h.notices do
				expect(string.find(text, "was lost", 1, true)).toBeNil()
			end
			expect(h.stashed).toBe(0)
		end
	)

	it("Regression | 0.45 F04 a player who died and contributed again gets the loot in the new run", function()
		local h = awardHarness(5)
		local p = Services.player(1, h.fakes.Players)
		h.data[p] = { Progress = {}, Quests = {}, seen = {}, Run = { StartedAt = 100, Carried = {} } }
		h.awards:Track(p, "ev2", 1, "H.EV1")
		h.data[p].Run = { StartedAt = 200, Carried = {} } -- died, new run, same event
		h.awards:Track(p, "ev2", 1, "H.EV1")
		h.awards:Close("ev2", 1, "H.EV1", "WorldEvent", { 1 }, "H.I1", 0)
		h.queued[1]()
		h.loaded(p)
		expect(#h.data[p].Run.Carried).toBe(1)
		expect(h.stashed).toBe(0)
	end)

	it("Regression | 0.45 F04 no world reward path puts items straight into the stash", function()
		local fs = require("@lune/fs")
		for _, path in
			{
				"src/server/Services/Common/ActivityAwardService.luau",
				"src/server/Util/AuthoredFieldEvents.luau",
				"src/server/Services/Map/WorldService.luau",
				"src/server/Services/Map/EncounterService.luau",
			}
		do
			expect(string.find(fs.readFile(path), "AddToStash", 1, true)).toBeNil()
		end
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
