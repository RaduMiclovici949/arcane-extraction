--!strict
-- 0.49 world readability and infiltration (FA-0.49-02 founder findings):
--   F12 district permits read at the point of use (desk prompt, sealed
--       crates, the refusal says how to get access), no floating advert;
--   F13 climbing through a window puts you inside an open building, under
--       the same crime rules as a door break-in;
--   F15 one floating-text rule (Util/Build.sign): small, near-only, no
--       ALL-CAPS markers, no dev ids; only far markers see through walls;
--   F16 fog, night interiors and terrain grass blades stay readable.

local fs = require("@lune/fs")
local Roblox = require("@lune/roblox")
local Services = require("./lib/Services")

local Vector3, CFrame = Roblox.Vector3, Roblox.CFrame

local HOSTS = { "Mill Basement", "The Crypt", "Manor Vault" }

local function loadWorld(Runtime: any, module: string, tags: { [string]: { any } }): any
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
	return Runtime.loadFresh(`ServerScriptService/Server/Util/{module}`, env)
end

-- Hollowmere as the Gameplay profile builds it: the authored overlay (the
-- retained gates already exist) and the exploration batch.
local function hollowmere(Runtime: any): ({ any }, { [string]: { any } })
	local tags: { [string]: { any } } = { Channel = {}, Building = {} }
	for _, id in { "H.G1", "H.G3", "H.G6" } do
		local gate = Roblox.Instance.new("Part")
		gate:SetAttribute("GateId", id)
		table.insert(tags.Channel, gate)
	end
	for _, name in HOSTS do
		local host = Roblox.Instance.new("Model")
		host.Name = name
		host:SetAttribute("BuildingType", name)
		table.insert(tags.Building, host)
	end
	local overlay = loadWorld(Runtime, "AuthoredWorld", tags).region("H").root
	local explore = loadWorld(Runtime, "ExploreWorld", tags).region("H")
	return { overlay, explore }, tags
end

local function billboards(roots: { any }): { any }
	local out = {}
	for _, root in roots do
		for _, d in root:GetDescendants() do
			if d.ClassName == "BillboardGui" then
				table.insert(out, d)
			end
		end
	end
	return out
end

local function allCaps(text: string): boolean
	return string.find(text, "%u%u%u%u") ~= nil and string.find(text, "%l") == nil
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Build = loadWorld(Runtime, "Build", {})
	local Text = Runtime.require("ReplicatedStorage/Shared/Util/Text")
	local World = Runtime.require("ReplicatedStorage/Shared/Config/World")

	describe("0.49 CH05 F15 | one floating-text rule", function()
		it("ALL-CAPS markers read in title case; acronyms, words and dev ids are told apart", function()
			expect(Build.signText("THE CROOKED INN")).toBe("The Crooked Inn")
			expect(Build.signText("DECOR & THEMES")).toBe("Decor & Themes")
			expect(Build.signText("LANTERN")).toBe("Lantern")
			expect(Build.signText("DPS: 0")).toBe("DPS: 0") -- an acronym stays
			expect(Build.signText("Notice board")).toBe("Notice board")
			expect(Build.signText("")).toBe("") -- a live sign filled in later
			for _, id in { "H.D03", "GDE.Site.Mill", "hand_tunnel", "S.G2" } do
				expect(Build.isDevText(id)).toBe(true)
				expect(Build.signText(id)).toBeNil()
			end
			expect(Build.isDevText("The Crooked Inn")).toBe(false)
		end)

		it("a sign is small and near-only; only a far marker keeps its distance and sees through walls", function()
			local part = Roblox.Instance.new("Part")
			Build.sign(
				part,
				"NOTICE BOARD",
				Roblox.Color3.new(1, 1, 1),
				{ maxDistance = 140, width = 300, height = 60 }
			)
			local gui = part:FindFirstChildOfClass("BillboardGui")
			expect(gui.MaxDistance).toBe(Build.SIGN_MAX_DISTANCE)
			expect(gui.AlwaysOnTop).toBe(false)
			expect(gui.Size.X.Offset <= 180 and gui.Size.Y.Offset <= 30).toBe(true)
			expect(gui:FindFirstChildOfClass("TextLabel").Text).toBe("Notice Board")

			local gate = Roblox.Instance.new("Part")
			Build.sign(gate, "North Waygate", Roblox.Color3.new(1, 1, 1), { maxDistance = 160, alwaysOnTop = true })
			local far = gate:FindFirstChildOfClass("BillboardGui")
			expect(far.MaxDistance).toBe(160)
			expect(far.AlwaysOnTop).toBe(true)

			local plain = Roblox.Instance.new("Part")
			Build.sign(plain, "Old Well", Roblox.Color3.new(1, 1, 1))
			expect(plain:FindFirstChildOfClass("BillboardGui").MaxDistance).toBe(Build.SIGN_DEFAULT_DISTANCE)

			local dev = Roblox.Instance.new("Part")
			expect(Build.sign(dev, "H.D03", Roblox.Color3.new(1, 1, 1))).toBeNil()
			expect(dev:FindFirstChildOfClass("BillboardGui")).toBeNil() -- the part itself is the cue
		end)

		it("Hollowmere's generated places: near-only, no capitals, no ids, no permit advert", function()
			local roots = hollowmere(Runtime)
			local guis = billboards(roots)
			local offenders = {}
			for _, gui in guis do
				local label = gui:FindFirstChildOfClass("TextLabel")
				local text = if label then label.Text else ""
				if
					(not gui.AlwaysOnTop and gui.MaxDistance > Build.SIGN_MAX_DISTANCE)
					or allCaps(text)
					or Build.isDevText(text)
					or string.find(text, "permit", 1, true)
				then
					table.insert(offenders, `{gui.Parent.Name}: {text} ({gui.MaxDistance})`)
				end
				expect(gui.AlwaysOnTop).toBe(false) -- nothing generated here shows through walls
			end
			expect(table.concat(offenders, "\n")).toBe("")
			-- 10 district signposts + the exploration site entrances; nothing else floats
			local entrances = 0
			for _, gui in guis do
				if gui.Parent.Name == "Entrance" then
					entrances += 1
				end
			end
			expect(#guis).toBe(10 + entrances)
		end)

		it("the map builder passes no ALL-CAPS literal or string.upper to a sign", function()
			local offenders = {}
			local function scan(dir: string)
				for _, name in fs.readDir(dir) do
					local path = `{dir}/{name}`
					if fs.isDir(path) then
						scan(path)
					elseif string.sub(name, -5) == ".luau" then
						local source = fs.readFile(path)
						for args in string.gmatch(source, "Build%.sign(%b())") do
							if string.find(args, "string.upper", 1, true) then
								table.insert(offenders, `{path}: string.upper`)
							end
							for literal in string.gmatch(args, '"([^"]*)"') do
								if allCaps(literal) then
									table.insert(offenders, `{path}: {literal}`)
								end
							end
						end
					end
				end
			end
			scan("src/server/Services/Map")
			scan("src/server/Util")
			expect(table.concat(offenders, "\n")).toBe("")
		end)
	end)

	describe("0.49 CH05 F12 | district permits explain themselves where they matter", function()
		it(
			"each district has a physical permit desk (no floating label) and every permit crate wears its seal",
			function()
				local _, tags = hollowmere(Runtime)
				local desks = tags.DistrictPermitDesk or {}
				expect(#desks).toBe(10)
				for _, desk in desks do
					expect(desk:FindFirstChildOfClass("BillboardGui")).toBeNil()
					expect(desk.Transparency).toBe(0)
					expect(typeof(desk:GetAttribute("DistrictId"))).toBe("string")
					expect(typeof(desk:GetAttribute("DistrictName"))).toBe("string")
					expect(desk:FindFirstChild("PermitSeal") ~= nil).toBe(true)
				end
				local sealed = 0
				for _, chest in tags.Container or {} do
					local permit = chest:GetAttribute("AuthoredLootAccess") == "permit or public commission"
					expect(chest:FindFirstChild("PermitSeal") ~= nil).toBe(permit)
					if permit then
						sealed += 1
						expect(typeof(chest:GetAttribute("DistrictId"))).toBe("string") -- names the district in the refusal
					end
				end
				expect(sealed > 0).toBe(true)
			end
		)

		it("the desk prompt and the crate refusal name the district, the cost and the way in", function()
			local loot = Services.load(
				Runtime,
				"ServerScriptService/Server/Services/Map/LootService",
				Services.engine(Runtime),
				{ Net = Services.net() }
			)
			expect(loot.permitPrice("H.D01")).toBe(15)
			expect(loot.permitPrice("S.D01")).toBe(30)
			expect(loot.permitPrice(42)).toBeNil()
			local locked = Text.format("World.Permit.Locked", { district = "Mill Lane", price = 15 })
			expect(string.find(locked, "Mill Lane", 1, true) ~= nil).toBe(true)
			expect(string.find(locked, "15 gold", 1, true) ~= nil).toBe(true)
			expect(string.find(locked, "permit desk", 1, true) ~= nil).toBe(true)
			expect(string.find(locked, "commission", 1, true) ~= nil).toBe(true)
			local object = Text.format("World.Permit.Object", { district = "Mill Lane", price = 15 })
			expect(string.find(object, "{", 1, true)).toBeNil()
			local source = fs.readFile("src/server/Services/Map/LootService.luau")
			expect(string.find(source, 'Text.format("World.Permit.Locked"', 1, true) ~= nil).toBe(true)
			expect(string.find(source, 'Text.get("World.Permit.Action")', 1, true) ~= nil).toBe(true)
			expect(string.find(source, '"Buy permit"', 1, true)).toBeNil()
		end)
	end)

	describe("0.49 CH01 F13 | a window climb puts you inside", function()
		local function entry(): (any, any)
			local env = Services.engine(Runtime)
			local net = Services.net()
			local service =
				Services.load(Runtime, "ServerScriptService/Server/Services/Map/EntryService", env, { Net = net })
			return service, net
		end

		-- A greybox house as MapBuilderService builds it (window on the left wall).
		local function house(yaw: number): (any, any, any)
			local model = Roblox.Instance.new("Model")
			model.Name = "Cottage"
			model:SetAttribute("BuildingType", "Cottage")
			local base = CFrame.new(40, 0, -20) * CFrame.Angles(0, math.rad(yaw), 0)
			local floor = Roblox.Instance.new("Part")
			floor.Name = "Floor"
			floor.Size = Vector3.new(20, 0.4, 16)
			floor.CFrame = base * CFrame.new(0, 0.2, 0)
			floor.Parent = model
			local window = Roblox.Instance.new("Part")
			window.Name = "Window"
			window.Size = Vector3.new(0.4, 3, 3.5)
			window.CFrame = base * CFrame.new(-20 / 2 - 0.5 - 0.1, 5, 0)
			window.Parent = model
			return model, window, base
		end

		it("the landing is inside the walls, below the window, facing into the room (any facing)", function()
			local service = entry()
			for _, yaw in { 0, 90, 180, -90, 30 } do
				local _, window, base = house(yaw)
				local landing = service.windowLanding(window.CFrame, window.Size, base.Position)
				local inLocal = base:PointToObjectSpace(landing.Position)
				expect(math.abs(inLocal.X) < 20 / 2 - 1.5).toBe(true) -- clear of the 1-stud wall
				expect(math.abs(inLocal.Z) < 16 / 2).toBe(true)
				expect(landing.Position.Y < window.CFrame.Position.Y).toBe(true)
				expect(landing.Position.Y > 2).toBe(true)
				local facing = base:VectorToObjectSpace(landing.LookVector)
				expect(facing.X > 0.99).toBe(true) -- away from the left wall
			end
		end)

		it("climbing opens the building (quietly, same crime rules) and moves the player in", function()
			local service = entry()
			local building, window, base = house(0)
			local opened: { string } = {}
			local open = false
			local consent = { confirmed = false, pending = nil :: any }
			service:Init({
				BreakInService = {
					IsOpen = function()
						return open
					end,
					OpenBy = function(_, _, _, how)
						table.insert(opened, how)
						open = true
						return true
					end,
				},
				RaidService = {
					IsInRun = function()
						return true
					end,
				},
				CrimeConsentService = {
					Commit = function(_, _, category, _, retry)
						expect(category).toBe("burglary")
						if consent.confirmed then
							return true
						end
						consent.pending = retry
						return false
					end,
				},
			})
			local player = Services.player(1)
			local moved: any = nil
			player.Character = {
				FindFirstChild = function(_, name)
					return if name == "HumanoidRootPart" then {} else nil
				end,
				PivotTo = function(_, cf)
					moved = cf
				end,
			}
			-- a first-time Ghost: the consent warning, nothing opens, nobody moves
			expect(service._climbIn(player, building, window, nil)).toBe(false)
			expect(#opened).toBe(0)
			expect(moved).toBeNil()
			-- "Do it": the same climb finishes (no second 4 s hold)
			consent.confirmed = true
			expect(consent.pending()).toBe(true)
			expect(opened[1]).toBe("climbed into") -- quiet (Util/Noise), Red like any break-in
			expect(moved ~= nil).toBe(true)
			local inside = base:PointToObjectSpace(moved.Position)
			expect(math.abs(inside.X) < 10).toBe(true)
			expect((player:GetAttribute("MoveGuardReset") - moved.Position).Magnitude < 1e-3).toBe(true)
			-- an open building: the window does nothing more (use the door)
			moved = nil
			expect(service._climbIn(player, building, window, nil)).toBe(false)
			expect(moved).toBeNil()
		end)
	end)

	describe("0.49 CH05 F16 | readable fog, night and ground", function()
		it("no weather hides an enemy at gameplay range; fog is still the haziest", function()
			for id, look in World.WeatherLook do
				expect(`{id} {look.density <= 0.4}`).toBe(`{id} true`)
				expect(`{id} {look.haze <= 1.5}`).toBe(`{id} true`)
				expect(`{id} {look.brightness >= 1.2}`).toBe(`{id} true`)
				expect(look.density <= World.WeatherLook.Fog.density).toBe(true)
			end
		end)

		it("interiors and shadow never go near-black; WorldService applies the floor on every map", function()
			local floor = World.Readability
			for _, color in { floor.Ambient, floor.OutdoorAmbient } do
				expect(math.min(color.R, color.G, color.B) * 255 >= 90).toBe(true)
			end
			local source = fs.readFile("src/server/Services/Map/WorldService.luau")
			local apply = string.find(source, "WorldService.applyReadableLight(Lighting)", 1, true)
			local gate = string.find(source, 'if not FeatureFlags.isEnabled("LivingWorld") then', 1, true)
			expect(apply ~= nil and gate ~= nil and apply < gate).toBe(true)
		end)

		it("the playable ground grows no grass blades; the forest ring keeps them", function()
			expect(World.Readability.Ground).toBe("LeafyGrass")
			expect(World.Readability.BorderGround).toBe("Grass")
			local source = fs.readFile("src/server/Services/Map/MapBuilderService.luau")
			local from = assert(string.find(source, "local function terrain", 1, true))
			local to = assert(string.find(source, "local function tree", from, true))
			expect(string.find(string.sub(source, from, to), "Enum.Material.Grass", 1, true)).toBeNil()
			expect(string.find(source, "World.Readability.Ground", 1, true) ~= nil).toBe(true)
		end)
	end)
end
