--!strict
-- Movement and remote security (0.25 WP5). "Regression | ..." = intended
-- behavior. The movement envelope is pure; the remote rules are checked
-- statically against the source (CLAUDE.md rules 3-5).

local fs = require("@lune/fs")

local function luauFiles(dir: string, out: { string }): { string }
	for _, name in fs.readDir(dir) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			if name ~= "Packages" then
				luauFiles(path, out)
			end
		elseif string.sub(name, -5) == ".luau" then
			table.insert(out, path)
		end
	end
	return out
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Envelope = Runtime.require("ServerScriptService/Server/Util/MovementEnvelope")
	local V = Runtime.Vector3.new
	local walk = Envelope.limits({ walkSpeed = 16, flying = false, broomSpeed = 0, jumpHeight = 7.2, grantSpeed = 0 })
	local broom = Envelope.limits({ walkSpeed = 16, flying = true, broomSpeed = 90, jumpHeight = 7.2, grantSpeed = 0 })

	describe("Regression | movement envelope", function()
		it("ordinary walking and jumping are fine", function()
			expect((Envelope.check(V(0, 0, 0), V(4, 0, 0), 0.25, walk))).toBe(true)
			expect((Envelope.check(V(0, 0, 0), V(3, 7, 0), 0.25, walk))).toBe(true) -- a jump
		end)
		it("a lag spike that catches up at walking speed is fine", function()
			expect((Envelope.check(V(0, 0, 0), V(32, 0, 0), 2, walk))).toBe(true)
		end)
		it("a teleport on foot is not", function()
			expect((Envelope.check(V(0, 0, 0), V(200, 0, 0), 0.25, walk))).toBe(false)
		end)
		it("broom speed only while flying", function()
			expect((Envelope.check(V(0, 0, 0), V(30, 0, 0), 0.25, broom))).toBe(true)
			expect((Envelope.check(V(0, 0, 0), V(30, 0, 0), 0.25, walk))).toBe(false)
		end)
		it("falling is never limited; rising on foot is", function()
			expect((Envelope.check(V(0, 100, 0), V(0, 0, 0), 0.25, walk))).toBe(true)
			expect((Envelope.check(V(0, 0, 0), V(0, 60, 0), 0.25, walk))).toBe(false)
			expect((Envelope.check(V(0, 0, 0), V(0, 20, 0), 0.25, broom))).toBe(true) -- broom climb
		end)
		it("a server-granted burst (knockback) is allowed for its window", function()
			local pushed =
				Envelope.limits({ walkSpeed = 16, flying = false, broomSpeed = 0, jumpHeight = 7.2, grantSpeed = 120 })
			expect((Envelope.check(V(0, 0, 0), V(40, 10, 0), 0.25, pushed))).toBe(true)
		end)
		it("NaN positions fail; NaN / negative limits fall back to safe values", function()
			expect((Envelope.check(V(0, 0, 0), V(0 / 0, 0, 0), 0.25, walk))).toBe(false)
			local odd = Envelope.limits({
				walkSpeed = 0 / 0,
				flying = true,
				broomSpeed = -5,
				jumpHeight = math.huge,
				grantSpeed = 0 / 0,
			})
			expect(odd.horizontal).toBe(16)
			expect(odd.rise).toBe(0)
			expect(odd.jump).toBe(7.2)
		end)
	end)

	describe("Regression | remote rules (static)", function()
		local files = luauFiles("src", {})
		it("remotes are only created in Shared/Net", function()
			local offenders = {}
			for _, path in files do
				local source = fs.readFile(path)
				if
					(
						string.find(source, 'Instance.new("RemoteEvent")', 1, true)
						or string.find(source, 'Instance.new("RemoteFunction")', 1, true)
					) and not string.find(path, "shared/Net.luau", 1, true)
				then
					table.insert(offenders, path)
				end
			end
			expect(table.concat(offenders, ", ")).toBe("")
		end)
		it("every module that handles client requests rate-limits them", function()
			local offenders = {}
			for _, path in files do
				local source = fs.readFile(path)
				if string.find(source, "OnServerEvent", 1, true) and not string.find(source, "RateLimit", 1, true) then
					table.insert(offenders, path)
				end
			end
			expect(table.concat(offenders, ", ")).toBe("")
		end)
		it("every Request* remote has a server handler", function()
			local net = fs.readFile("src/shared/Net.luau")
			local all = {}
			for _, path in files do
				table.insert(all, fs.readFile(path))
			end
			local joined = table.concat(all, "\n")
			local missing = {}
			local checked = 0
			for name in string.gmatch(net, '\n\t"(Request%w+)"') do
				checked += 1
				local direct = string.find(joined, `Net.get("{name}").OnServerEvent`, 1, true)
				local alias = string.find(joined, `= Net.get("{name}")`, 1, true)
				if not direct and not alias then
					table.insert(missing, name)
				end
			end
			expect(table.concat(missing, ", ")).toBe("")
			expect(checked).toBeAtLeast(30) -- the pattern really found the Request* remotes
		end)
		it("Studio-only test hooks and mock rewards are gated (never in production)", function()
			local offenders = {}
			for _, path in files do
				local source = fs.readFile(path)
				local makesDebugHook = string.find(source, '%.Name = "Debug%u') ~= nil
				local readsStudioGrants = string.find(source, "StudioStarting", 1, true) ~= nil
					and not string.find(path, "Config/Data.luau", 1, true)
				if makesDebugHook and not string.find(source, "IsStudio()", 1, true) then
					table.insert(offenders, path .. " (Debug hook without IsStudio)")
				end
				if
					readsStudioGrants
					and not (string.find(source, "usingMock", 1, true) or string.find(source, "IsUsingMock", 1, true))
				then
					table.insert(offenders, path .. " (StudioStarting* without the mock-store check)")
				end
			end
			expect(table.concat(offenders, ", ")).toBe("")
		end)
		it("server handlers never trust a client-sent item id, damage or position name", function()
			-- Rule 3: Request* payloads are intent. Spot-check the documented
			-- signatures in Net.luau for forbidden parameter names.
			local net = fs.readFile("src/shared/Net.luau")
			for _, forbidden in { "damage", "templateId", "gold:", "amount:" } do
				for line in string.gmatch(net, "[^\n]+") do
					if string.find(line, '"Request', 1, true) and string.find(line, forbidden, 1, true) then
						error(`Net.luau request carries "{forbidden}": {line}`)
					end
				end
			end
		end)
	end)
end
