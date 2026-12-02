--!strict
-- Update 0.45 integration regressions (docs/UPDATE_0.45.md).

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect

	describe("Regression | 0.45 Hollowmere reserved socket aliases", function()
		local Catalog = Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog")
		local IdCrosswalk = Runtime.require("ReplicatedStorage/Shared/Config/IdCrosswalk")
		local StableIds = Runtime.require("ReplicatedStorage/Shared/Util/StableIds")
		local Hollowmere = Runtime.require("ReplicatedStorage/Shared/Config/Layouts/Hollowmere")
		local ConfigCheck = Runtime.require("ServerScriptService/Server/Util/ConfigCheck")

		local function reserved(): { [string]: string }
			local out: { [string]: string } = {}
			for _, district in Catalog.Regions.H.districts do
				for _, socket in district.containers do
					if socket.reuseBaseline then
						out[socket.id] = district.id
					end
				end
			end
			return out
		end

		local function legacy(): { [string]: any }
			local out: { [string]: any } = {}
			for _, building in Hollowmere.buildings do
				for _, socket in building.containers do
					out[socket.socketId] = { building = building.name, type = socket.type }
				end
			end
			return out
		end

		it("every one of the 58 reserved catalog sockets is bound to exactly one retained container", function()
			local targets = reserved()
			local count = 0
			for alias in targets do
				count += 1
				local socketId = StableIds.socketForAlias(alias)
				if not socketId then
					error(`{alias} is not bound`)
				end
				expect(StableIds.socketAlias(socketId)).toBe(alias)
			end
			expect(count).toBe(58)
			local bound, seen = 0, {}
			for _, entry in IdCrosswalk.Entries do
				if entry.kind == "socket" then
					bound += 1
					expect(entry.status).toBe("bound")
					expect(targets[entry.target] ~= nil).toBe(true) -- only reserved sockets get an alias
					expect(seen[entry.legacy]).toBeNil() -- one-to-one
					seen[entry.legacy] = true
				end
			end
			expect(bound).toBe(58)
		end)

		it("the retained containers keep their ids and loot types; 77 unreserved sockets stay authored", function()
			local containers = legacy()
			local count = 0
			for _ in containers do
				count += 1
			end
			expect(count).toBe(135)
			for _, entry in IdCrosswalk.Entries do
				if entry.kind == "socket" then
					expect(containers[entry.legacy] ~= nil).toBe(true)
				end
			end
			-- Thematic anchors of the mapping (Town Hall desk, manor studies, mill basement).
			expect(containers[StableIds.socketForAlias("H.C2.4") :: string].type).toBe("MayorsDesk")
			expect(containers[StableIds.socketForAlias("H.C10.9") :: string].type).toBe("ManorStudy")
			expect(containers[StableIds.socketForAlias("H.C4.3") :: string].building).toBe("Mill Basement")
			local unreserved = 0
			for _, district in Catalog.Regions.H.districts do
				for _, socket in district.containers do
					if not socket.reuseBaseline then
						unreserved += 1
						expect(StableIds.socketForAlias(socket.id)).toBeNil()
					end
				end
			end
			expect(unreserved).toBe(77)
		end)

		it("each alias stays inside its district's theme group", function()
			local groups: { [string]: { [string]: boolean } } = {
				["1"] = { Bakery = true, Tailor = true, Jeweler = true, Apothecary = true, Blacksmith = true },
				["2"] = { ["Mayor's House"] = true },
				["3"] = {
					["Farmhouse 1"] = true,
					["Farmhouse 2"] = true,
					["Farmhouse 3"] = true,
					["Barn 1"] = true,
					["Barn 2"] = true,
					["Barn 3"] = true,
				},
				["4"] = { ["Old Mill"] = true, ["Mill Basement"] = true },
				["6"] = { ["Inn Room 1"] = true, ["Inn Room 2"] = true, ["Inn Room 3"] = true, ["Inn Room 4"] = true },
				["7"] = { Chapel = true, ["The Crypt"] = true },
				["9"] = { ["Witch's Hut"] = true },
				["10"] = { ["Lord's Manor"] = true },
			}
			local containers = legacy()
			for alias, socketId in IdCrosswalk.SocketByAlias do
				local district = assert(string.match(alias, "^H%.C(%d+)%."))
				local building = containers[socketId].building
				if not groups[district][building] then
					error(`{alias} -> {socketId} ({building}) is outside its district group`)
				end
			end
		end)

		it("ConfigCheck rejects an unknown legacy socket and a doubly bound alias", function()
			local function problemsWith(mutate: (any) -> ()): string
				local src = ConfigCheck.sources()
				local entries = table.clone(src.IdCrosswalk.Entries)
				mutate(entries)
				src.IdCrosswalk = { Entries = entries, Index = src.IdCrosswalk.Index, Version = 0 }
				return table.concat(ConfigCheck.run(src), "\n")
			end
			local unknown = problemsWith(function(entries)
				table.insert(
					entries,
					{ kind = "socket", legacy = "H.LegacySocket.999", status = "bound", target = "H.C99.1", proof = "" }
				)
			end)
			expect(string.find(unknown, "Crosswalk socket:H.LegacySocket.999: legacy id not found", 1, true) ~= nil).toBe(
				true
			)
			local twice = problemsWith(function(entries)
				table.insert(
					entries,
					{ kind = "socket", legacy = "H.LegacySocket.001", status = "bound", target = "H.C1.1", proof = "" }
				)
			end)
			expect(string.find(twice, "socket alias H.C1.1 already bound", 1, true) ~= nil).toBe(true)
		end)
	end)
end
