--!strict
-- 0.49 FA-0.49-02 lane A (movement, casting, interaction integrity):
--   F1 the broom flew only up and down: no PlayerModule in current Roblox,
--      so every horizontal input read zero (Util/MoveInput)
--   F2 prompts showed through walls and a container behind a wall could be
--      searched from outside (Util/PromptSight, Prompts.inSight)
--   F5 a Ghost's spell on a site guard landed silently for nothing; it now
--      asks the first-crime question (CombatService:OfferCrime)
--   F6 phantom Fireballs: the client predicted with Config/Spells, the
--      server cooled down with Config/SpellBalance (Util/SpellTiming)

local fs = require("@lune/fs")
local Roblox = require("@lune/roblox")
local Vector3 = Roblox.Vector3
local CFrame = Roblox.CFrame

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect

	local function has(path: string, needle: string): boolean
		return string.find(fs.readFile(path), needle, 1, true) ~= nil
	end

	describe("0.49 F1 | broom and owl read move input without a PlayerModule", function()
		it("world move direction turns back into camera-relative input", function()
			local MoveInput = Runtime.require("StarterPlayer/StarterPlayerScripts/Client/Util/MoveInput")
			local look = Vector3.new(0, -0.3, -1).Unit -- camera tilted down, facing -Z
			local forward = MoveInput.fromWorld(Vector3.new(0, 0, -1), look)
			expect(math.abs(forward.Z + 1) < 1e-3 and math.abs(forward.X) < 1e-3).toBe(true)
			local right = MoveInput.fromWorld(Vector3.new(1, 0, 0), look)
			expect(math.abs(right.X - 1) < 1e-3 and math.abs(right.Z) < 1e-3).toBe(true)
			local back = MoveInput.fromWorld(Vector3.new(0, 0, 1), look)
			expect(math.abs(back.Z - 1) < 1e-3).toBe(true)
			expect(MoveInput.fromWorld(Vector3.zero, look)).toBe(Vector3.zero)
			-- facing +X: walking +X is forward
			local turned = MoveInput.fromWorld(Vector3.new(1, 0, 0), Vector3.new(1, 0, 0))
			expect(math.abs(turned.Z + 1) < 1e-3).toBe(true)
		end)

		it("no flight or menu code looks for the PlayerModule itself", function()
			for _, path in
				{
					"src/client/Controllers/Map/BroomController.luau",
					"src/client/Controllers/Common/OwlController.luau",
					"src/client/Controllers/Tavern/MainMenuController.luau",
				}
			do
				expect(has(path, "MoveInput")).toBe(true)
				expect(has(path, 'WaitForChild("PlayerModule"')).toBe(false)
			end
			-- the broom flies level on the camera's heading; tilt only past a deadzone
			expect(has("src/client/Controllers/Map/BroomController.luau", "PITCH_DEADZONE")).toBe(true)
		end)
	end)

	describe("0.49 F2 | no prompt through a wall", function()
		it("a ray reaching the part (or its box edge) sees it; one stopped by a wall a stud away does not", function()
			local PromptSight = Runtime.require("ReplicatedStorage/Shared/Util/PromptSight")
			local box = CFrame.new(0, 2, 0)
			local size = Vector3.new(4, 4, 2)
			expect(PromptSight.reaches(nil, box, size)).toBe(true)
			expect(PromptSight.reaches(Vector3.new(0, 2, 1), box, size)).toBe(true) -- on its face
			expect(PromptSight.reaches(Vector3.new(0, 2, 1.5), box, size)).toBe(true) -- a lid / frame
			expect(PromptSight.reaches(Vector3.new(0, 2, 2.2), box, size)).toBe(false) -- a wall in front
			expect(PromptSight.distanceToBox(Vector3.new(0, 2, 0), box, size)).toBe(0)
		end)

		it("prompts are offered only in sight (client) and used only in sight (server), with one rule", function()
			local prompts = "src/server/Util/Prompts.luau"
			-- Roblox's own check aims at the part centre and hid sunk markers
			expect(has(prompts, "prompt.RequiresLineOfSight = false")).toBe(true)
			expect(has(prompts, "if not Prompts.inSight(player, prompt) then")).toBe(true)
			expect(has(prompts, "and Prompts.inSight(player, prompt)")).toBe(true) -- consent retries too
			expect(has(prompts, "PromptSight.clear(head.Position, part, exclude)")).toBe(true)
			local client = "src/client/Controllers/Common/PromptSightController.luau"
			expect(has(client, "PromptSight.clear(eye, part, exclude)")).toBe(true)
			expect(has(client, "setDistance(prompt, entry, if visible then entry.base else 0)")).toBe(true)
		end)

		it("a marker sunk into the ground is still seen when the ray stops in its own box", function()
			local PromptSight = Runtime.require("ReplicatedStorage/Shared/Util/PromptSight")
			-- pad 1.6 x 3 x 1.6 centred at y 1.5, terrain surface at y 2.5
			local pad = CFrame.new(78, 1.5, -124)
			expect(PromptSight.reaches(Vector3.new(78.3, 2.5, -124.6), pad, Vector3.new(1.6, 3, 1.6))).toBe(true)
		end)
	end)

	describe("0.49 F5 | a blocked hit asks instead of fizzling", function()
		it("projectile impacts and blasts offer the first-crime question; target searches do not", function()
			expect(has("src/server/Services/Common/CombatService.luau", "function CombatService:OfferCrime(")).toBe(
				true
			)
			expect(has("src/server/Spells/Projectile.luau", "Context.offerCrime(ctx, p.caster, humanoid)")).toBe(true)
			expect(has("src/server/Spells/Context.luau", "Context.offerCrime(ctx, caster, humanoid) -- 0.49 F5")).toBe(
				true
			)
			-- canAffect stays a pure predicate (used by homing and chain searches)
			local context = fs.readFile("src/server/Spells/Context.luau")
			local body = string.match(context, "function Context%.canAffect%(.-\nend")
			expect(body ~= nil and string.find(body :: string, "Offer", 1, true) == nil).toBe(true)
		end)
	end)

	describe("0.49 F5 | a downward shot levels off past its aim point", function()
		it(
			"flies its line up to the aim point, then level at the same speed; steep and upward shots keep their line",
			function()
				local Projectile = Runtime.require("ReplicatedStorage/Shared/Util/Projectile")
				local origin = Vector3.new(0, 6.6, 0)
				local aim = Vector3.new(0, 4, -20) -- a low enemy 20 studs ahead
				local levelAt = Projectile.levelDistance(origin, aim)
				expect(levelAt ~= nil).toBe(true)
				local direction = (aim - origin).Unit
				local atAim = Projectile.positionAt(origin, direction, 90, (levelAt :: number) / 90, levelAt)
				expect((atAim - aim).Magnitude < 1e-3).toBe(true) -- reaches exactly what was aimed at
				local later = Projectile.positionAt(origin, direction, 90, 1, levelAt)
				expect(math.abs(later.Y - aim.Y) < 1e-3).toBe(true) -- no dive into the grass behind
				expect(later.Z < aim.Z - 60).toBe(true)
				expect(Projectile.levelDistance(origin, Vector3.new(0, 20, -20))).toBe(nil) -- upward
				expect(Projectile.levelDistance(origin, Vector3.new(0, -30, -5))).toBe(nil) -- steep (broom, roof)
				expect(Projectile.positionAt(origin, direction, 90, 1)).toBe(origin + direction * 90) -- unchanged without it
			end
		)

		it("server path, client prediction and the SpellCast fact carry the same level-off point", function()
			expect(has("src/server/Spells/Projectile.luau", "ProjectileMath.levelDistance(origin, cast.aim)")).toBe(
				true
			)
			expect(has("src/server/Spells/Projectile.luau", "elapsed, p.levelAt)")).toBe(true)
			expect(
				has("src/client/Controllers/Common/SpellController.luau", "Projectile.levelDistance(origin, aimPoint)")
			).toBe(true)
			expect(has("src/client/Controllers/Common/SpellController.luau", "elapsed, v.levelAt)")).toBe(true)
		end)
	end)

	describe("0.49 F6 | client and server agree on cooldown and mana", function()
		it("SpellTiming uses SpellBalance with the combat model and Config/Spells without it", function()
			local SpellTiming = Runtime.require("ReplicatedStorage/Shared/Util/SpellTiming")
			local Spells = Runtime.require("ReplicatedStorage/Shared/Config/Spells")
			local SpellBalance = Runtime.require("ReplicatedStorage/Shared/Config/SpellBalance")
			local checked = 0
			for id, balance in SpellBalance.ById do
				local spell = Spells[id]
				expect(spell ~= nil).toBe(true)
				expect(SpellTiming.cooldown(spell, true)).toBe(balance.cooldown or spell.cooldown)
				expect(SpellTiming.manaCost(spell, true)).toBe(balance.manaCost or spell.manaCost)
				expect(SpellTiming.cooldown(spell, false)).toBe(spell.cooldown)
				checked += 1
			end
			expect(checked > 20).toBe(true)
			expect(SpellTiming.cooldown(Spells.Fireball, true)).toBe(1.2) -- was predicted at 0.8
		end)

		it(
			"both sides read SpellTiming; a refusal only touches its own spell and carries the remaining time",
			function()
				local client = "src/client/Controllers/Common/SpellController.luau"
				local server = "src/server/Services/Common/SpellService.luau"
				expect(has(client, "SpellTiming.cooldown(spell, combatModel)")).toBe(true)
				expect(has(client, "table.clear(localCooldowns)")).toBe(false)
				expect(has(client, 'reason == "Cooldown" and typeof(remaining) == "number"')).toBe(true)
				expect(has(server, "SpellTiming.cooldown(spell,")).toBe(true)
				expect(has(server, "SpellTiming.manaCost(spell,")).toBe(true)
				expect(has(server, "SpellBalance.ById")).toBe(false)
				expect(has(server, "PlayerStateService:CooldownRemaining(player, spell.id)")).toBe(true)
			end
		)
	end)
end
