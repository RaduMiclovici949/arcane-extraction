--!strict
-- 0.47 Chapter G, lane G-mastery-fix (founder FA-0.47-13; OB-G-11..16;
-- docs/audits/0.47/G/MASTERY.md "FA-0.47-13 adaptations"). The bible choices
-- whose modifiers had no counterpart on the real spell are re-designed against
-- each spell's implemented behaviour (tools/audit/mastery047.py ADAPT):
--   * every bible choice is accounted for exactly once (live / adapted /
--     blocked) and none is blocked;
--   * every adapted choice keeps its bible id + name, records the bible
--     modifiers, changes a field its spell really has, and that field is read
--     by the handler / pipeline;
--   * every adapted choice is a real trade-off (something gets better, something
--     worse) and the adaptations vary by school (not all cooldown cuts);
--   * caps hold (StatCaps floors, scalar clamp, per-target caps untouched);
--   * Watch choices only for Watch officers, only on police runs (OB-G-16);
--   * OB-G-15: Phoenix / Recall / Bind meaningful uses are real events (a
--     hostile save, a completed escape under threat, a completed arrest),
--     weighted inside the unchanged rolling caps; the gates are reachable.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Services = require("./lib/Services")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Mastery = Runtime.require(Shared .. "Config/Mastery047")
	local Spells = Runtime.require(Shared .. "Config/Spells")
	local Statuses = Runtime.require(Shared .. "Config/Statuses")
	local Progression = Runtime.require(Shared .. "Config/Progression03")
	local Text = Runtime.require(Shared .. "Util/Text")
	local Rules = Runtime.require(Shared .. "Util/MasteryRules")
	local MasteryUse = Runtime.require(Server .. "Util/MasteryUse")
	local ProgressRules = Runtime.require(Server .. "Util/ProgressRules")
	local fixture = serde.decode("json", fs.readFile("tests/fixtures/Mastery047G.json"))

	local function adaptedChoices(): { any }
		local list = {}
		for _, record in Mastery.Records do
			for _, choice in record.choices do
				if choice.adapted then
					table.insert(list, choice)
				end
			end
		end
		return list
	end

	local function eff(choiceId: string): (any, any)
		local spell = Spells[Mastery.RecordOfChoice[choiceId].spell]
		return Rules.effective(spell, choiceId, false), spell
	end

	-- Every numeric / boolean leaf of a definition: path -> value.
	local function leaves(t: any, prefix: string, out: { [string]: any })
		for k, v in t do
			local path = if prefix == "" then tostring(k) else `{prefix}.{k}`
			if type(v) == "table" then
				leaves(v, path, out)
			elseif type(v) == "number" or type(v) == "boolean" then
				out[path] = v
			end
		end
		return out
	end

	-- Leaves where a LOWER value is better for the caster; everything else:
	-- higher is better. New fields (nil in base) are classified by name.
	local LOWER_BETTER = {
		manaScale = true,
		cooldownScale = true,
		channelSeconds = true,
		regenPause = true,
		interval = true, -- ward.interval
		cooldown = true, -- retaliate.cooldown
		healTaken = true, -- a lower heal multiplier on the burned target
	}
	local NEW_BETTER = { graceHits = true, hidden = true }
	local NEW_WORSE = { rewindHealCut = true, revealed = true, channelReveal = true, scanRadius = true }
	local NEUTRAL = { gravity = true } -- Fire Bomb: shape of the same arc

	local function lastKey(path: string): string
		return string.match(path, "([%w_]+)$") or path
	end

	-- (better, worse) counts of what the choice changed.
	local function tradeoff(choiceId: string): (number, number)
		local d, base = eff(choiceId)
		local a = leaves(base, "", {})
		local b = leaves(d, "", {})
		local better, worse = 0, 0
		for path, value in b do
			local key = lastKey(path)
			local old = a[path]
			if path == "masteryChoice" or NEUTRAL[key] then
				continue
			end
			if old == nil then
				if key == "healTaken" then
					old = Statuses.Burn.healTaken
				elseif string.find(key, "Scale$") then
					old = 1
				elseif NEW_BETTER[key] then
					better += 1
					continue
				elseif NEW_WORSE[key] then
					worse += 1
					continue
				else
					error(`{choiceId}: unclassified new field {path}`)
				end
			end
			if type(value) == "number" and value ~= old then
				local up = value > old
				if LOWER_BETTER[key] then
					up = not up
				end
				if up then
					better += 1
				else
					worse += 1
				end
			end
		end
		return better, worse
	end

	describe("0.47 G FA-0.47-13 | count reconciliation", function()
		it("every bible choice is accounted for exactly once; none is blocked", function()
			local n = { live = 0, adapted = 0, blocked = 0 }
			local ordinary, watch, seen = 0, 0, {}
			for _, row in fixture do
				for _, bible in row.choices do
					expect(seen[bible.id]).toBeNil()
					seen[bible.id] = true
					local class = Rules.accounting(bible.id)
					n[class] += 1
					expect(`{bible.id}:{class}`).toBe(`{bible.id}:{if bible.adapted then "adapted" else "live"}`)
					if Mastery.RecordOfChoice[bible.id].watch then
						watch += 1
					else
						ordinary += 1
					end
				end
			end
			expect(n.blocked).toBe(0)
			expect(n.live + n.adapted).toBe(ordinary + watch)
			expect(watch).toBe(4) -- Bind + Siren Light, two choices each
			expect(n.adapted).toBeAtLeast(53)
		end)

		it("adapted choices keep the bible id and name and record the bible modifiers", function()
			local byId = {}
			for _, row in fixture do
				for _, bible in row.choices do
					byId[bible.id] = bible
				end
			end
			for _, choice in adaptedChoices() do
				local bible = byId[choice.id]
				expect(bible ~= nil).toBe(true)
				for key, value in bible.modifiers do
					expect(`{choice.id}.{key}={choice.adapted.from[key]}`).toBe(`{choice.id}.{key}={value}`)
				end
				for key in choice.adapted.from do
					expect(bible.modifiers[key] ~= nil).toBe(true)
				end
				expect(#choice.adapted.reason).toBeAtLeast(10)
				expect(#choice.adapted.cost).toBeAtLeast(5)
				expect(#choice.name).toBeAtLeast(1)
			end
			-- a choice that is not adapted runs the bible modifiers exactly
			for _, record in Mastery.Records do
				for _, choice in record.choices do
					if not choice.adapted then
						for key, value in byId[choice.id].modifiers do
							expect(choice.modifiers[key]).toBe(value)
						end
					end
				end
			end
		end)
	end)

	describe("0.47 G FA-0.47-13 | each adaptation is a real parameter of its spell", function()
		-- Where each target field is read: a handler, the pipeline or the client
		-- (Night Eyes' glow range is drawn by the client only).
		local SOURCES = {
			"src/server/Services/Common/SpellService.luau",
			"src/server/Services/Common/StatusService.luau",
			"src/client/Controllers/Common/StatusEffectsController.luau",
		}
		for _, name in fs.readDir("src/server/Spells") do
			table.insert(SOURCES, `src/server/Spells/{name}`)
		end
		local text = {}
		for _, path in SOURCES do
			table.insert(text, fs.readFile(path))
		end
		local all = table.concat(text, "\n")

		it("every applied key changes the effective definition, and the handler reads that field", function()
			for _, choice in adaptedChoices() do
				local applied, why = Rules.resolve(choice.id)
				expect(`{choice.id}:{why or "ok"}`).toBe(`{choice.id}:ok`)
				local d, base = eff(choice.id)
				expect(d ~= base).toBe(true)
				for _, entry in applied do
					if entry.key ~= "max_mana_saved_unchanged" then
						local root = string.match(entry.target, "^[%a]+") :: string
						local field = string.match(entry.target, "^[%a]+%.([%a]+)")
						expect(`{choice.id}:{root}:{string.find(all, `%.{root}[^%w]`) ~= nil}`).toBe(
							`{choice.id}:{root}:true`
						)
						if field and root ~= "statuses" then
							expect(`{choice.id}:{field}:{string.find(all, field, 1, true) ~= nil}`).toBe(
								`{choice.id}:{field}:true`
							)
						end
					end
				end
				-- the base definition is never changed
				expect(base.masteryChoice).toBeNil()
			end
		end)

		it("fields that existed on the spell are the ones changed (or a documented built field)", function()
			local BUILT = {
				rewindHealCut = true,
				rebirth = true,
				graceHits = true,
				channelReveal = true,
				scanRadius = true,
				manaScale = true,
				cooldownScale = true,
				damageScale = true,
				directScale = true,
			}
			for _, choice in adaptedChoices() do
				local d, base = eff(choice.id)
				for key, value in d do
					if base[key] == nil and key ~= "masteryChoice" then
						expect(`{choice.id}:{key}:{BUILT[key] == true}`).toBe(`{choice.id}:{key}:true`)
						expect(value ~= nil).toBe(true)
					end
				end
			end
		end)
	end)

	describe("0.47 G FA-0.47-13 | trade-offs, variety, caps", function()
		it("every adapted choice makes something better and something worse", function()
			for _, choice in adaptedChoices() do
				local better, worse = tradeoff(choice.id)
				expect(`{choice.id} better:{better >= 1}`).toBe(`{choice.id} better:true`)
				expect(`{choice.id} worse:{worse >= 1}`).toBe(`{choice.id} worse:true`)
			end
		end)

		it("adaptations vary by school, and cooldown cuts stay a minority", function()
			local bySchool: { [string]: { [string]: boolean } } = {}
			local countBySchool: { [string]: number } = {}
			local cooldownCuts, total = 0, 0
			local shapes: { [string]: boolean } = {}
			for _, choice in adaptedChoices() do
				local record = Mastery.RecordOfChoice[choice.id]
				local school = if record.school == "" then "Watch" else record.school
				bySchool[school] = bySchool[school] or {}
				countBySchool[school] = (countBySchool[school] or 0) + 1
				local keys = {}
				for key, value in choice.modifiers do
					bySchool[school][key] = true
					table.insert(keys, key)
					if key == "cooldown_pct" and value < 0 then
						cooldownCuts += 1
					end
				end
				table.sort(keys)
				shapes[table.concat(keys, "+")] = true
				total += 1
			end
			for school, keys in bySchool do
				local distinct = 0
				for _ in keys do
					distinct += 1
				end
				expect(`{school}:{distinct >= math.min(3, countBySchool[school] + 1)}`).toBe(`{school}:true`)
			end
			expect(cooldownCuts / total).toBeAtMost(0.2)
			local shapeCount = 0
			for _ in shapes do
				shapeCount += 1
			end
			expect(shapeCount).toBeAtLeast(math.floor(total / 2))
		end)

		it("caps hold: bounded steps, scalars clamped, per-target caps untouched", function()
			for _, choice in adaptedChoices() do
				for key, value in choice.modifiers do
					if string.sub(key, -4) == "_pct" then
						expect(math.abs(value)).toBeAtMost(Rules.MaxPct)
					elseif string.sub(key, -3) == "_pp" then
						expect(math.abs(value)).toBeAtMost(5)
					elseif string.sub(key, -4) == "_add" and not string.find(key, "seconds", 1, true) then
						expect(math.abs(value)).toBeAtMost(1) -- one more ward star / ally / grace hit
					elseif string.find(key, "seconds", 1, true) then
						expect(math.abs(value)).toBeAtMost(5)
					end
				end
				local d, base = eff(choice.id)
				for _, field in { "manaScale", "cooldownScale", "damageScale", "directScale" } do
					if d[field] then
						expect(d[field]).toBeAtLeast(Rules.ScaleMin)
						expect(d[field]).toBeAtMost(Rules.ScaleMax)
					end
				end
				expect(d.perTargetCap).toBe(base.perTargetCap)
				if base.wake then
					expect(d.wake.cap).toBe(base.wake.cap)
				end
				if d.casterSpeed then
					expect(d.casterSpeed).toBeAtMost(1)
				end
				if d.selfSlow then
					expect(d.selfSlow).toBeAtMost(1)
				end
				if base.delay then
					expect(d.delay).toBe(base.delay) -- an explicit warning is never shortened
				end
				if base.tickInterval then
					expect(d.tickInterval).toBe(base.tickInterval)
				end
			end
			-- the StatCaps floor still binds mastery x gear
			expect(Rules.costMultiplier(0.72, 0.85, "cooldown")).toBeNear(0.70)
		end)

		it("Fire Bomb Broad Fuse keeps the arc (speed^2 / gravity) and flies longer", function()
			local d, base = eff("GDE.Mastery.FireBomb.B")
			expect(d.speed ^ 2 / d.gravity).toBeNear(
				base.speed ^ 2 / base.gravity,
				0.05 * base.speed ^ 2 / base.gravity
			)
			expect(d.speed / d.gravity).toBeAtLeast(base.speed / base.gravity * 1.05)
			expect(d.impactRadius).toBeAtLeast(base.impactRadius)
		end)

		it("Ignite Scorch Mark: a stronger per-application healing cut on Burn only", function()
			local d = eff("GDE.Mastery.Ignite.B")
			local burn = d.statuses[1]
			expect(burn.id).toBe("Burn")
			expect(burn.healTaken).toBeNear(Statuses.Burn.healTaken - 0.05)
			expect(Statuses.Burn.healTaken).toBe(0.5) -- the status default is unchanged
		end)

		it("Overcharge Quick Charge keeps the free casts (max mana saved unchanged)", function()
			local d, base = eff("GDE.Mastery.Overcharge.B")
			expect(d.freeCasts).toBe(base.freeCasts)
			expect(d.regenPause).toBeAtLeast(base.regenPause)
		end)
	end)

	describe("0.47 G FA-0.47-13 | the handlers run the adapted fields", function()
		local function fakeWorld(): any
			local env, fakes = Services.engine(Runtime)
			local w: any = { applied = {}, removed = {}, reports = {}, channels = {}, deferred = {}, notes = {} }
			w.fakes = fakes
			local status: any = {}
			function status:Apply(h, id, options)
				table.insert(w.applied, { h = h, id = id, options = options })
				return true
			end
			function status:Remove(h, id)
				table.insert(w.removed, { h = h, id = id })
			end
			local ContextFake = {
				rootOf = function(h)
					return h.root
				end,
				report = function(_ctx, player, spell, kind, target, at)
					table.insert(w.reports, { player = player, spell = spell, kind = kind, target = target, at = at })
				end,
			}
			local fakeTask = {
				defer = function(fn, ...)
					table.insert(w.deferred, { fn = fn, args = table.pack(...) })
				end,
				spawn = function(fn, ...)
					fn(...)
				end,
				delay = function() end,
			}
			w.load = function(path: string): any
				return Runtime.loadFresh(Server .. path, {
					game = env.game,
					workspace = env.workspace,
					task = fakeTask,
					__modules = { Context = ContextFake, Spells = Spells, Text = Text },
				})
			end
			w.ctx = {
				Status = status,
				fx = function() end,
				notify = function(_, text)
					table.insert(w.notes, text)
				end,
				startChannel = function(player, channel)
					w.channels[player] = channel
				end,
			}
			function w.player(id: number, police: boolean?): any
				local p = Services.player(id, fakes.Players)
				local humanoid: any =
					{ Health = 100, MaxHealth = 100, root = { Position = Runtime.Vector3.new(id, 0, 0) } }
				local character = {
					humanoid = humanoid,
					FindFirstChildOfClass = function()
						return humanoid
					end,
				}
				humanoid.Parent = character
				p.Character = character
				p.humanoid = humanoid
				p.police = police
				table.insert(fakes.Players.list, p)
				return p
			end
			return w
		end

		it("Phoenix: the equipped choice sets revive health and what follows; only a hostile save counts", function()
			local w = fakeWorld()
			local SingleUse = w.load("Spells/SingleUse")
			local preventer
			local triggered = {}
			local equipped = "GDE.Mastery.PhoenixRebirth.A"
			w.ctx.Combat = {
				AddDeathPreventer = function(_, fn)
					preventer = fn
				end,
			}
			w.ctx.PlayerState = {
				HasSpell = function()
					return true
				end,
			}
			w.ctx.Inventory = {
				ConsumeEquippedSpell = function()
					return true
				end,
			}
			w.ctx.resolve = function(_, spell)
				return Rules.effective(spell, equipped, false)
			end
			w.ctx.triggered = function(player, spell, kind)
				table.insert(triggered, { player = player, spell = spell, kind = kind })
			end
			SingleUse.start(w.ctx)
			local p = w.player(41)
			local quiet = Rules.effective(Spells.PhoenixRebirth, equipped, false)
			expect(preventer(p.humanoid, { amount = 999, cause = "Bandit" })).toBe(quiet.reviveHealth)
			expect(quiet.reviveHealth).toBe(Spells.PhoenixRebirth.reviveHealth - 5)
			expect(#triggered).toBe(1) -- an AI's lethal hit (no source, not a fall)
			expect(triggered[1].kind).toBe("heal")
			for _, job in w.deferred do
				job.fn(table.unpack(job.args, 1, job.args.n))
			end
			expect(w.applied[1].id).toBe("Invisible")
			expect(w.applied[1].options.duration).toBe(2)
			-- not a meaningful use: a fall, or your own damage
			preventer(p.humanoid, { amount = 999, cause = "a fall" })
			preventer(p.humanoid, { amount = 999, source = p })
			expect(#triggered).toBe(1)
			-- Bright Return: more health, Revealed after rising
			equipped = "GDE.Mastery.PhoenixRebirth.B"
			w.deferred = {}
			expect(preventer(p.humanoid, { amount = 999, cause = "Bandit" })).toBe(
				Spells.PhoenixRebirth.reviveHealth + 5
			)
			for _, job in w.deferred do
				job.fn(table.unpack(job.args, 1, job.args.n))
			end
			expect(w.applied[#w.applied].id).toBe("Revealed")
		end)

		it("Recall: grace hit and reveal reach the channel; only an escape under threat counts", function()
			local w = fakeWorld()
			local SingleUse = w.load("Spells/SingleUse")
			local threat = false
			w.ctx.Raid = {
				IsInRun = function()
					return true
				end,
				Extract = function() end,
			}
			w.ctx.State = {}
			w.ctx.Inventory = {
				ConsumeEquippedSpell = function()
					return true
				end,
			}
			w.ctx.underThreat = function()
				return threat
			end
			local p = w.player(42)
			local function cast(choiceId: string?)
				local spell = Rules.effective(Spells.RecallSigil, choiceId, false)
				local ok = SingleUse.cast(w.ctx, {
					player = p,
					humanoid = p.humanoid,
					root = p.humanoid.root,
					spell = spell,
				})
				expect(ok).toBe(true)
				return w.channels[p], spell
			end
			-- Quiet Circle: longer, holds through one heavy hit
			local channel = cast("GDE.Mastery.RecallSigil.A")
			expect(channel.graceHits).toBe(1)
			expect(channel.seconds).toBeNear(Spells.RecallSigil.channelSeconds + 0.5)
			channel.finish()
			expect(#w.reports).toBe(0) -- no threat when it started: not a meaningful use
			-- Swift Circle: shorter, but you glow while channeling
			threat = true
			channel = cast("GDE.Mastery.RecallSigil.B")
			expect(channel.seconds).toBeAtMost(Spells.RecallSigil.channelSeconds - 1)
			expect(w.applied[#w.applied].id).toBe("Revealed")
			channel.finish()
			expect(#w.reports).toBe(1)
			expect(w.reports[1].kind).toBe("evade")
			-- a cancelled recall reports nothing and drops the glow
			channel = cast("GDE.Mastery.RecallSigil.B")
			channel.cancel()
			expect(#w.reports).toBe(1)
			expect(w.removed[#w.removed].id).toBe("Revealed")
		end)

		it("single-use spells never earn from the cast alone (they report themselves)", function()
			expect(MasteryUse.useClass(Spells.RecallSigil)).toBe("effect")
			expect(MasteryUse.useClass(Spells.PhoenixRebirth)).toBe("effect")
		end)

		it("Bind: a completed arrest is the meaningful use (OB-G-16)", function()
			local w = fakeWorld()
			local Police = w.load("Spells/Police")
			local officer = w.player(43, true)
			local thief = w.player(44)
			thief.humanoid.Health = 10
			thief.humanoid.root = { Position = Runtime.Vector3.new(44, 0, 0), Parent = true }
			officer.humanoid.root = { Position = Runtime.Vector3.new(42, 0, 0) }
			w.ctx.State = {
				IsPolice = function(_, player)
					return player.police == true
				end,
				IsRed = function(_, player)
					return player == thief
				end,
			}
			local damaged = 0
			w.ctx.Combat = {
				ApplyDamage = function()
					damaged += 1
				end,
			}
			local spell = Rules.effective(Spells.Bind, "GDE.Mastery.Bind.A", false)
			local ok = Police.cast(
				w.ctx,
				{ player = officer, humanoid = officer.humanoid, root = officer.humanoid.root, spell = spell }
			)
			expect(ok).toBe(true)
			local channel = w.channels[officer]
			expect(channel.seconds).toBeNear(Spells.Bind.channelSeconds - 0.3)
			expect(#w.reports).toBe(0) -- starting the bind is not a use
			channel.finish()
			expect(damaged).toBe(1)
			expect(#w.reports).toBe(1)
			expect(w.reports[1].kind).toBe("control")
		end)
	end)

	describe("0.47 G FA-0.47-13 | OB-G-15 gates are reachable, never free", function()
		it("single-event records: a lower gate and a use weight, recorded against the bible gate", function()
			for _, spellId in { "PhoenixRebirth", "RecallSigil", "Bind" } do
				local record = Mastery.BySpell[spellId]
				expect(record.adapted ~= nil).toBe(true)
				expect(record.adapted.minRank).toBeAtLeast(record.minRank)
				expect(record.useWeight).toBeAtLeast(2)
				-- one weighted use never exceeds the 0.46 per-spell window cap
				expect(record.useWeight * Progression.MasteryPerUse).toBeAtMost(Progression.MasterySpellCap)
				expect(record.minRank).toBeAtLeast(2)
			end
		end)

		it("Phoenix / Recall: three real uses in separate windows reach the gate, two do not", function()
			for _, spellId in { "PhoenixRebirth", "RecallSigil" } do
				local record = Mastery.BySpell[spellId]
				local need = Progression.MasteryRanks[record.minRank]
				local log, xp = {}, 0
				for i = 1, 2 do
					xp += ProgressRules.masteryGain(
						log,
						spellId,
						i * Progression.MasteryWindowSeconds,
						record.useWeight
					)
				end
				expect(xp < need).toBe(true)
				xp += ProgressRules.masteryGain(log, spellId, 3 * Progression.MasteryWindowSeconds, record.useWeight)
				expect(xp).toBeAtLeast(need)
				-- spam inside one window is capped (no farm)
				local burst, total = {}, 0
				for _ = 1, 10 do
					total += ProgressRules.masteryGain(burst, spellId, 0, record.useWeight)
				end
				expect(total).toBe(Progression.MasterySpellCap)
			end
		end)

		it("the weight changes nothing for ordinary spells", function()
			expect(ProgressRules.masteryGain({}, "Fireball", 0)).toBe(Progression.MasteryPerUse)
			expect(ProgressRules.masteryGain({}, "Fireball", 0, nil)).toBe(Progression.MasteryPerUse)
		end)
	end)
end
