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
