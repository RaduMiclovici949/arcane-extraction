--!strict
-- 0.49 CH00 D49-01: after an arrival (server move or scripted camera handed
-- back) the camera sits behind the character and looks the way it faces,
-- so the first instruction's target is in view (Shared/Util/CameraRules,
-- client CameraController).

local fs = require("@lune/fs")
local roblox = require("@lune/roblox") :: any

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Vector3, CFrame = roblox.Vector3, roblox.CFrame
	local CameraRules = Runtime.require("ReplicatedStorage/Shared/Util/CameraRules")

	describe("0.49 D49-01 | arrival camera framing", function()
		it("a server move counts as an arrival; walking, brooms and dashes do not", function()
			expect(CameraRules.isArrival(nil, Vector3.new(0, 0, 0))).toBe(false)
			expect(CameraRules.isArrival(Vector3.new(0, 3, 14), Vector3.new(0, 3, 1644))).toBe(true)
			expect(CameraRules.isArrival(Vector3.new(0, 3, 0), Vector3.new(2, 3, 0))).toBe(false)
			expect(CameraRules.isArrival(Vector3.new(0, 3, 0), Vector3.new(0, 3, 39))).toBe(false)
			expect(CameraRules.isArrival(Vector3.new(0, 0 / 0, 0), Vector3.new(0, 3, 900))).toBe(false)
		end)

		it("the prologue arrival frames the sentry ahead (player faces -Z, sentry 16 studs ahead)", function()
			local root = CFrame.lookAt(Vector3.new(0, 3, 1644), Vector3.new(0, 3, 1628))
			local cam = CameraRules.behind(root, 12)
			-- the camera is behind the player (larger Z) and looks toward the sentry
			expect(cam.Position.Z > 1644).toBe(true)
			expect(cam.LookVector.Z < -0.8).toBe(true)
			expect(cam.Position.Y > root.Position.Y).toBe(true)
			local toSentry = (Vector3.new(0, 3, 1628) - cam.Position).Unit
			expect(cam.LookVector:Dot(toSentry) > 0.95).toBe(true)
		end)

		it("zoom is kept within bounds and NaN or a vertical look never breaks the frame", function()
			local root = CFrame.new(0, 3, 0)
			local near = CameraRules.behind(root, 1)
			local far = CameraRules.behind(root, 500)
			local focus = Vector3.new(0, 3 + CameraRules.FocusHeight, 0)
			expect(math.abs((near.Position - focus).Magnitude - CameraRules.MinDistance) < 1e-3).toBe(true)
			expect(math.abs((far.Position - focus).Magnitude - CameraRules.MaxDistance) < 1e-3).toBe(true)
			local nan = CameraRules.behind(root, 0 / 0)
			expect(nan.Position.X == nan.Position.X).toBe(true)
			local up = CameraRules.behind(CFrame.lookAt(Vector3.new(0, 3, 0), Vector3.new(0, 10, 0)), 12)
			expect(up.Position.Y == up.Position.Y).toBe(true)
		end)

		it("CameraController frames arrivals and the hand-back from a scripted view", function()
			local src = fs.readFile("src/client/Controllers/Common/CameraController.luau")
			expect(string.find(src, "CameraRules.isArrival", 1, true) ~= nil).toBe(true)
			expect(string.find(src, "CameraRules.behind", 1, true) ~= nil).toBe(true)
			expect(string.find(src, 'GetPropertyChangedSignal("CameraType")', 1, true) ~= nil).toBe(true)
		end)
	end)
end
