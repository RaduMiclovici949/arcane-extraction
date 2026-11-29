--!strict
-- REGRESSION tests for the 0.25 WP2 lifecycle (Shared/Util/Loader +
-- Lifecycle). They replace the WP1 "Characterization (KNOWN DEFECT -> WP2)"
-- tests: a failing core module must now stop the boot.

local Fake = require("./lib/FakeModules")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local folder, service, count, indexOf = Fake.folder, Fake.service, Fake.count, Fake.indexOf

	describe("Regression | Loader order and declarations", function()
		it("Init and Start run in name order, never table order", function()
			local env = Fake.loader(Runtime)
			local _, report = env.Loader.run({
				folder("Map", { Zeta = service(env.log, "Zeta"), Alpha = service(env.log, "Alpha") }),
				folder("Common", { Mid = service(env.log, "Mid") }),
			}, { startTimeout = 1 })
			expect(table.concat(report.order, ",")).toBe("Alpha,Mid,Zeta")
			expect(indexOf(env.log, "init Alpha") < indexOf(env.log, "init Mid")).toBeTruthy()
			expect(indexOf(env.log, "init Mid") < indexOf(env.log, "init Zeta")).toBeTruthy()
			expect(indexOf(env.log, "init Zeta") < indexOf(env.log, "start Alpha")).toBeTruthy()
			expect(report.state).toBe("Ready")
			expect(env.Lifecycle.state()).toBe("Ready")
		end)
		it("StartAfter is a stable topological order (ties by name)", function()
			local env = Fake.loader(Runtime)
			local _, report = env.Loader.run({
				folder("Common", {
					A = service(env.log, "A", { startAfter = { "C" } }),
					B = service(env.log, "B"),
					C = service(env.log, "C"),
				}),
			}, { startTimeout = 1 })
			expect(table.concat(report.order, ",")).toBe("B,C,A")
		end)
		it("a StartAfter cycle is rejected with the modules named", function()
			local env = Fake.loader(Runtime)
			local ok, err = pcall(env.Loader.run, {
				folder("Common", {
					A = service(env.log, "A", { startAfter = { "B" } }),
					B = service(env.log, "B", { startAfter = { "A" } }),
				}),
			})
			expect(ok).toBe(false)
			expect(string.find(tostring(err), "cycle between: A, B", 1, true) ~= nil).toBeTruthy()
		end)
		it("a StartAfter on an unknown module is rejected", function()
			local env = Fake.loader(Runtime)
			local ok =
				pcall(env.Loader.run, { folder("Common", { A = service(env.log, "A", { startAfter = { "Nope" } }) }) })
			expect(ok).toBe(false)
		end)
		it("a duplicate module name is rejected", function()
			local env = Fake.loader(Runtime)
			local ok = pcall(env.Loader.run, { folder("Common", { A = {} }), folder("Map", { A = {} }) })
			expect(ok).toBe(false)
		end)
		it("reading a missing dependency fails that Init and the boot", function()
			local env = Fake.loader(Runtime)
			local _, report =
				env.Loader.run({ folder("Common", { A = service(env.log, "A", { uses = { "StateService" } }) }) })
			expect(report.state).toBe("Failed")
			expect(string.find(report.failures[1].message, 'missing dependency "StateService"', 1, true) ~= nil).toBeTruthy()
			expect(count(env.log, "start")).toBe(0)
		end)
		it("a declared optional dependency reads as nil and boots fine", function()
			local env = Fake.loader(Runtime)
			local _, report = env.Loader.run({
				folder(
					"Common",
					{ A = service(env.log, "A", { uses = { "StateService" }, optional = { "StateService" } }) }
				),
			}, { startTimeout = 1 })
			expect(report.state).toBe("Ready")
		end)
		it("the registry can't be written to from Init", function()
			local env = Fake.loader(Runtime)
			local _, report = env.Loader.run({
				folder("Common", {
					A = {
						Init = function(_, registry)
							registry.B = {}
						end,
					},
				}),
			})
			expect(report.state).toBe("Failed")
		end)
		it("run() can only be called once", function()
			local env = Fake.loader(Runtime)
			env.Loader.run({ folder("Common", {}) }, { startTimeout = 1 })
			local ok = pcall(env.Loader.run, { folder("Common", {}) })
			expect(ok).toBe(false)
		end)
	end)

	describe("Regression | critical boot failures stop gameplay (server)", function()
		it("a failing Init stops the boot: no Start runs at all", function()
			local env = Fake.loader(Runtime)
			local _, report = env.Loader.run({
				folder(
					"Common",
					{ Data = service(env.log, "Data", { failInit = true }), Quest = service(env.log, "Quest") }
				),
			})
			expect(report.state).toBe("Failed")
			expect(count(env.log, "start")).toBe(0)
			expect(report.failures[1].module).toBe("Data")
			expect(report.failures[1].phase).toBe("Init")
		end)
		it("a yielding Init is a failure", function()
			local env = Fake.loader(Runtime)
			local _, report = env.Loader.run({ folder("Common", { A = service(env.log, "A", { yieldInit = true }) }) })
			expect(report.state).toBe("Failed")
			expect(string.find(report.failures[1].message, "yielded", 1, true) ~= nil).toBeTruthy()
		end)
		it("a failing Start fails the boot; Lifecycle never becomes Ready", function()
			local env = Fake.loader(Runtime)
			local readyRan = false
			env.Lifecycle.whenReady(function()
				readyRan = true
			end)
			local _, report = env.Loader.run({
				folder(
					"Common",
					{ Data = service(env.log, "Data", { failStart = true }), Quest = service(env.log, "Quest") }
				),
			}, { startTimeout = 1 })
			expect(report.state).toBe("Failed")
			expect(env.Lifecycle.state()).toBe("Failed")
			expect(readyRan).toBe(false)
		end)
		it("onFailed callbacks get the structured failures", function()
			local env = Fake.loader(Runtime)
			local got: { any }? = nil
			env.Lifecycle.onFailed(function(failures)
				got = failures
			end)
			env.Loader.run({ folder("Common", { A = service(env.log, "A", { failInit = true }) }) })
			require("@lune/task").wait()
			expect(got ~= nil and got[1].module == "A" and got[1].phase == "Init").toBeTruthy()
		end)
		it("a Start that never returns within the timeout fails the boot", function()
			local env = Fake.loader(Runtime)
			local _, report = env.Loader.run(
				{ folder("Common", { Slow = service(env.log, "Slow", { startSeconds = 5 }) }) },
				{ startTimeout = 0.1 }
			)
			expect(report.state).toBe("Failed")
			expect(string.find(report.failures[1].message, "still running", 1, true) ~= nil).toBeTruthy()
		end)
		it("a Start that yields briefly and returns is waited for, then Ready", function()
			local env = Fake.loader(Runtime)
			local _, report = env.Loader.run(
				{ folder("Common", { Slow = service(env.log, "Slow", { startSeconds = 0.05 }) }) },
				{ startTimeout = 2 }
			)
			expect(report.state).toBe("Ready")
			expect(count(env.log, "started Slow")).toBe(1)
		end)
		it("whenReady callbacks run once Ready (and immediately afterwards)", function()
			local env = Fake.loader(Runtime)
			local before, after = 0, 0
			env.Lifecycle.whenReady(function()
				before += 1
			end)
			env.Loader.run({ folder("Common", { A = service(env.log, "A") }) }, { startTimeout = 1 })
			env.Lifecycle.whenReady(function()
				after += 1
			end)
			require("@lune/task").wait()
			expect(before).toBe(1)
			expect(after).toBe(1)
		end)
	end)

	describe("Regression | optional failures don't block the client", function()
		it("critical = false: a failing controller is recorded, the rest Start (Degraded)", function()
			local env = Fake.loader(Runtime)
			local _, report = env.Loader.run({
				folder("Common", { Fx = service(env.log, "Fx", { failInit = true }), Hud = service(env.log, "Hud") }),
			}, { critical = false, startTimeout = 1 })
			expect(report.state).toBe("Degraded")
			expect(count(env.log, "start Hud")).toBe(1)
			expect(env.Lifecycle.isReady()).toBe(true)
		end)
	end)
end
