--!strict
-- 0.47 G01 (lane G-identity): identity, Path and Ascension. Pins invariants:
-- every bible lineage / Path resolves to the unchanged runtime catalogue; the
-- XP requirement curve is not the +2 % XP bonus; lineage evolution follows the
-- founder A1 ladder through IdentityService (free activation once, never a
-- duplicate, never a rank skip, prior identity kept); dual identity rules
-- (A2 + D04) stay inside the shared caps and count in EffectivePower; Path
-- journeys read only real facts and pay their title once; an Ascension reset
-- with its rank rewards is one all-or-nothing claim for every rank I-X and
-- keeps the archive, learned spells, titles and secret claims.

local Services = require("./lib/Services")

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value do
		copy[key] = deepCopy(child)
	end
	return copy
end

local function deepEqual(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not deepEqual(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

local function always(): () -> boolean
	return function()
		return true
	end
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local ServerUtil = "ServerScriptService/Server/Util/"
	local Lineages = Runtime.require(Shared .. "Config/Lineages")
	local Paths = Runtime.require(Shared .. "Config/Paths")
	local StatCaps = Runtime.require(Shared .. "Config/StatCaps")
	local GearStats = Runtime.require(Shared .. "Config/GearStats")
	local Cosmetics = Runtime.require(Shared .. "Config/Cosmetics")
	local Products = Runtime.require(Shared .. "Config/Products")
	local Progression = Runtime.require(Shared .. "Config/Progression")
	local Research047 = Runtime.require(Shared .. "Config/Research047")
	local Quests047 = Runtime.require(Shared .. "Config/Quests047")
	local Identity047 = Runtime.require(Shared .. "Config/Identity047")
	local IdentityLore047 = Runtime.require(Shared .. "Config/IdentityLore047")
	local Data = Runtime.require(Shared .. "Config/Data")
	local Levels = Runtime.require(Shared .. "Util/Levels")
	local Modifiers = Runtime.require(Shared .. "Util/Modifiers")
	local IdentityStats = Runtime.require(Shared .. "Util/IdentityStats")
	local EffectivePower = Runtime.require(Shared .. "Util/EffectivePower")
	local DualLineage = Runtime.require(Shared .. "Util/DualLineage")
	local Ascension = Runtime.require(ServerUtil .. "Ascension")
	local ProgressRules = Runtime.require(ServerUtil .. "ProgressRules")
	local IdentityRules = Runtime.require(ServerUtil .. "IdentityRules")
	local LineageEvolution = Runtime.require(ServerUtil .. "LineageEvolution")
	local PathJourneys = Runtime.require(ServerUtil .. "PathJourneys")
	local ActionXp = Runtime.require(ServerUtil .. "ActionXp")

	local function save(): any
		local data = deepCopy(Data.Template)
		data.Identity.Lineage = "Ashborn"
		data.Identity.Path = "Pyromancer"
		data.Identity.PathChosen = true
		return data
	end

	-- XP that reaches Path mastery `level`
	local function xpFor(level: number): number
		local xp = 0
		for l = 1, level - 1 do
			xp += ActionXp.pathNext(l)
		end
		return xp
	end

	describe("0.47 G01 | the bible's 49 lineages and 12 Paths resolve to the unchanged runtime", function()
		it("every lineage and Path id has its bible lore (text only) and family label", function()
			local n = 0
			for _, lineage in Lineages.List do
				local lore = IdentityLore047.Lineages[lineage.id]
				expect(`{lineage.id} {lore ~= nil}`).toBe(`{lineage.id} true`)
				expect(#lore.lore).toBeAtLeast(20)
				expect(#lore.art).toBeAtLeast(10)
				-- the bible says "Earth/Nature"; the runtime family id stays Earth
				expect(if lore.family == "Earth/Nature" then "Earth" else lore.family).toBe(lineage.family)
				n += 1
			end
			for id in IdentityLore047.Lineages do
				expect(Lineages.ById[id] ~= nil).toBe(true)
			end
			expect(n).toBe(49)
			for _, path in Paths.List do
				local lore = IdentityLore047.Paths[path.id]
				expect(`{path.id} {lore ~= nil}`).toBe(`{path.id} true`)
				expect(#lore.lore).toBeAtLeast(20)
			end
			for id in IdentityLore047.Paths do
				expect(Paths.ById[id] ~= nil).toBe(true)
			end
		end)
		it("each family has exactly one lineage per rarity (the evolution chain)", function()
			for family in Lineages.Families do
				local previous = LineageEvolution.formOf(family, "Common")
				expect(previous ~= nil).toBe(true)
				for _, step in Identity047.Evolution.Ladder do
					local form = LineageEvolution.formOf(family, step.rarity)
					expect(`{family} {step.rarity} {form ~= nil}`).toBe(`{family} {step.rarity} true`)
					expect(LineageEvolution.nextOf(previous)).toBe(form)
					previous = form
				end
				expect(LineageEvolution.nextOf(previous)).toBeNil() -- Divine is the top
			end
		end)
		it("the XP growth per rank is the requirement curve, not the +2 % XP bonus", function()
			expect(Progression.XpGrowthPerAscension).toBeNear(0.1, 1e-9)
			for rank = 0, 10 do
				expect(Levels.xpToNext(20, rank)).toBe(math.floor(Levels.xpToNext(20, 0) * (1 + 0.1 * rank)))
				expect(Ascension.bonuses(rank).xpBonus).toBeNear(0.02 * rank, 1e-9)
				expect(ProgressRules.bonusMultiplier(rank, false)).toBeNear(1 + 0.02 * rank, 1e-9)
			end
		end)
	end)

	describe("0.47 G01 | lineage evolution (founder A1)", function()
		it("the ladder is I / II / III / V / VII / X for Uncommon .. Divine", function()
			local expected =
				{ Uncommon = 1, Rare = 2, Epic = 3, Legendary = 5, Mythical = 7, Divine = 10, Common = false }
			for rarity, rank in expected do
				expect(LineageEvolution.requiredRank(rarity)).toBe(if rank then rank else nil)
			end
		end)
		it("the preview is the next same-family form, gated by rank; owning a form skips no rank", function()
			local data = save()
			local p = LineageEvolution.preview(data.Identity, 0, data.Receipts)
			expect(p.target).toBe("Emberkin")
			expect(p.eligible).toBe(false)
			expect(LineageEvolution.blocked(p, "Emberkin")).toBe("rank")
			-- owning the Rare form does not make it (or Epic) the next step
			table.insert(data.Identity.Archive, { Lineage = "Cinderfolk" })
			p = LineageEvolution.preview(data.Identity, 2, data.Receipts)
			expect(p.target).toBe("Emberkin")
			expect(p.eligible).toBe(true)
			expect(p.owned).toBe(false)
			expect(LineageEvolution.blocked(p, "Cinderfolk")).toBe("stale")
			expect(LineageEvolution.blocked(p, "Emberkin")).toBeNil()
			-- the change is shown raw with its shared cap
			for _, d in p.delta do
				expect(d.after).toBeAtLeast(d.before)
				expect(d.cap ~= nil).toBe(true)
			end
			data.Identity.Lineage = "Seraphim"
			p = LineageEvolution.preview(data.Identity, 10, data.Receipts)
			expect(p.target).toBeNil()
			expect(LineageEvolution.blocked(p, "x")).toBe("top")
		end)
		it("evolving keeps the prior identity; a full archive holds the form as the pending claim", function()
			local identity = save().Identity
			expect(LineageEvolution.apply(identity, "Emberkin", 2)).toBe("evolved")
			expect(identity.Lineage).toBe("Emberkin")
			expect(IdentityRules.ownsLineage(identity, "Ashborn")).toBe(true) -- kept in the archive
			-- full archive: the active lineage is unchanged, the form waits
			local full = save().Identity
			full.Archive = { { Lineage = "Northerner" }, { Lineage = "Windborn" } }
			expect(LineageEvolution.apply(full, "Emberkin", 2)).toBe("pending")
			expect(full.Lineage).toBe("Ashborn")
			local _, pendingId = IdentityRules.pending(full)
			expect(pendingId).toBe("Emberkin")
			expect(LineageEvolution.blocked(LineageEvolution.preview(full, 1, {}), "Emberkin")).toBe("pending")
			-- a second pending claim is blocked, never replaces anything
			full.Lineage = "Human"
			expect(LineageEvolution.apply(full, "Highborn", 2)).toBe("blocked")
			-- an owned archived form becomes active, nothing is granted twice
			local owned = save().Identity
			owned.Archive = { { Lineage = "Emberkin" } }
			expect(LineageEvolution.apply(owned, "Emberkin", 2)).toBe("activated")
			expect(owned.Lineage).toBe("Emberkin")
			expect(#owned.Archive).toBe(1)
			expect(owned.Archive[1].Lineage).toBe("Ashborn")
		end)
		it("an evolved lineage's power counts in EffectivePower and stays inside the caps", function()
			local equipped = { Armor = false, Bag = false, Wand = false, Trinket = false, Spells = {} }
			local before =
				EffectivePower.snapshot(equipped, { lineage = "Ashborn", path = "Pyromancer", pathLevel = 50 })
			local after =
				EffectivePower.snapshot(equipped, { lineage = "Phoenixborn", path = "Pyromancer", pathLevel = 50 })
			expect(after.identity).toBeAtLeast(before.identity)
			expect(after.fingerprint ~= before.fingerprint).toBe(true)
			local combined = Modifiers.combine(
				IdentityStats.modifiers("Phoenixborn", "Pyromancer", 50),
				GearStats.Rules,
				StatCaps.Caps
			)
			for stat, cap in StatCaps.Caps do
				if cap.max and combined[stat] then
					expect(combined[stat]).toBeAtMost(cap.max)
				end
			end
		end)
	end)

	describe("0.47 G01 | dual identity rules (founder A2 + D04)", function()
		it("2058 ordered cross-family pairs; same lineage and same family are rejected", function()
			expect(#DualLineage.pairs()).toBe(2058)
			expect((DualLineage.pairAllowed("Ashborn", "Ashborn"))).toBe(false)
			expect((DualLineage.pairAllowed("Ashborn", "Emberkin"))).toBe(false)
			expect((DualLineage.pairAllowed("Ashborn", "Nope"))).toBe(false)
			expect((DualLineage.pairAllowed("Ashborn", "Northerner"))).toBe(true)
			expect(DualLineage.unlocked(4)).toBe(false)
			expect(DualLineage.unlocked(Identity047.Dual.UnlockRank)).toBe(true)
		end)
		it("D04: every runtime lineage effect is numeric; a binary effect would be disabled, never halved", function()
			for _, lineage in Lineages.List do
				for _, modifier in IdentityStats.modifiers(lineage.id, nil, nil) do
					expect(`{lineage.id} {modifier.stat} {DualLineage.mode(modifier.stat)}`).toBe(
						`{lineage.id} {modifier.stat} numeric`
					)
				end
			end
			expect(DualLineage.mode("ignoreShield")).toBe("disabled") -- a Flag stat
		end)
		it("the secondary applies once at x0.5 before the shared caps, for all 2058 pairs", function()
			local equipped = { Armor = false, Bag = false, Wand = false, Trinket = false, Spells = {} }
			local raised = 0
			for _, pair in DualLineage.pairs() do
				local primary, secondary = pair[1], pair[2]
				local list = DualLineage.modifiers(primary, secondary, "Battlemage", 50)
				local seen: { [string]: number } = {}
				for _, modifier in list do
					if modifier.source == `race2:{secondary}` then
						seen[modifier.stat] = (seen[modifier.stat] or 0) + 1
					end
				end
				for _, base in IdentityStats.modifiers(secondary, nil, nil) do
					expect(seen[base.stat]).toBe(1)
				end
				for _, modifier in DualLineage.secondaryModifiers(secondary) do
					local raw = 0
					for _, base in IdentityStats.modifiers(secondary, nil, nil) do
						if base.stat == modifier.stat then
							raw = base.value
						end
					end
					expect(modifier.value).toBeNear(raw * 0.5, 1e-9)
				end
				local combined, problems = Modifiers.combine(list, GearStats.Rules, StatCaps.Caps)
				expect(#problems).toBe(0)
				for stat, cap in StatCaps.Caps do
					if cap.max and combined[stat] then
						expect(combined[stat]).toBeAtMost(cap.max)
					end
				end
				-- secondary gear score: never lower, and a different build fingerprint
				local single =
					EffectivePower.snapshot(equipped, { lineage = primary, path = "Battlemage", pathLevel = 50 })
				local dual = EffectivePower.snapshot(
					equipped,
					{ lineage = primary, secondary = secondary, path = "Battlemage", pathLevel = 50 }
				)
				expect(dual.identity).toBeAtLeast(single.identity)
				expect(dual.fingerprint ~= single.fingerprint).toBe(true)
				if dual.identity > single.identity then
					raised += 1
				end
			end
			expect(raised).toBeAtLeast(7 * 42) -- every Earth (max health) secondary raises the score
			-- an invalid pair contributes nothing (fail closed)
			expect(#DualLineage.modifiers("Ashborn", "Emberkin", nil, nil)).toBe(#IdentityStats.modifiers("Ashborn"))
		end)
		it("without a secondary every snapshot is exactly as before; paid early access is mock only", function()
			local equipped = { Armor = false, Bag = false, Wand = false, Trinket = false, Spells = {} }
			local snap = EffectivePower.snapshot(equipped, { lineage = "Ashborn", path = "Pyromancer", pathLevel = 1 })
			expect(string.find(snap.fingerprint, "+", 1, true)).toBeNil()
			local tail = "|Ashborn/Pyromancer/1"
			expect(string.sub(snap.fingerprint, -#tail)).toBe(tail)
			-- 0.47 G-dual (OB-G-66): exactly the one MOCK entitlement, no real
			-- product (no product id, no power; tests/Dual047G pins the rest)
			expect(Identity047.Dual.PaidEarlyAccess).toBe("mock")
			for _, product in Products.List do
				local text = string.lower(`{product.sku} {product.grants}`)
				if string.find(text, "dual", 1, true) or string.find(text, "secondary", 1, true) then
					expect(product.sku).toBe("DualEarlyAccess")
					expect(product.kind).toBe("Entitlement")
					expect(product.power).toBeNil()
				end
			end
		end)
	end)

	describe("0.47 G01 | Path journeys (GDE-G06)", function()
		it("12 journeys; every step resolves to real content and the title is a stat-less Title", function()
			expect(#PathJourneys.List).toBe(12)
			for _, path in Paths.List do
				local journey = PathJourneys.ByPath[path.id]
				expect(journey ~= nil).toBe(true)
				local oath = Quests047.ById[`GDE.Quest.Path.{path.id}`]
				expect(oath ~= nil).toBe(true)
				local kinds = {}
				for _, step in journey.steps do
					kinds[step.kind] = (kinds[step.kind] or 0) + 1
					if step.kind == "research" then
						local research = Research047.ById[step.target]
						expect(`{path.id} {research ~= nil}`).toBe(`{path.id} true`)
						expect(research.unlock.target).toBe(`GDE.Quest.Path.{path.id}`)
					elseif step.kind == "quest" then
						expect(`{step.target} {Quests047.ById[step.target] ~= nil}`).toBe(`{step.target} true`)
					elseif step.kind == "path_level" then
						expect(step.level).toBeAtMost(oath.pathLevel)
					end
				end
				expect(kinds.quest).toBe(2) -- the district story finale and the Oath
				expect(journey.steps[#journey.steps].target).toBe(oath.id)
				local def = Cosmetics[journey.title]
				expect(def.slot).toBe("Title")
				expect(def.displayName).toBe(`{path.id} Grandmaster`)
				expect(def.stats).toBeNil()
			end
		end)
		it("each step needs its own fact; an active quest or another Path's mastery never counts", function()
			local data = save()
			local journey = PathJourneys.ByPath.Cryomancer
			expect(PathJourneys.stepDone(data, journey, journey.steps[1])).toBe(false) -- Cryomancer not owned
			data.Identity.PathXP = xpFor(30) -- Pyromancer mastery does not count for Cryomancer
			data.Identity.Paths.Cryomancer = xpFor(10)
			local done = PathJourneys.progress(data, journey)
			expect(done).toBe(2) -- owned + mastery 10
			table.insert(data.Research.Done, journey.steps[2].target)
			data.Identity.Paths.Cryomancer = xpFor(25)
			for _, step in journey.steps do
				if step.kind == "quest" then
					table.insert(data.Quests.Active, { Id = step.target, Progress = {} })
				end
			end
			done = PathJourneys.progress(data, journey)
			expect(done).toBe(4)
			expect(#PathJourneys.due(data)).toBe(0)
			for _, step in journey.steps do
				if step.kind == "quest" then
					data.Quests.Done[step.target] = 1
				end
			end
			expect(#PathJourneys.due(data)).toBe(1)
		end)
	end)

	-- IdentityService with the real ReceiptService, flags on, in the Tavern
	-- 0.47 H (OB-G-63): is the player standing at the Tavern School Archive?
	local ceremonySite = { at = true }
	local function identityWorld(flags: { [string]: boolean })
		local data = save()
		data.Ascension.Rank = 1
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(7, fakes.Players)
		table.insert(fakes.Players.list, player)
		local net = Services.net()
		local flagModule = {
			isEnabled = function(name: string)
				return flags[name] == true
			end,
		}
		local loaded: { (Player, any) -> () } = {}
		local DataService = {
			GetData = function(_, p)
				return if p == player then data else nil
			end,
			SaveAndWait = function(_, _, _, accept)
				return accept(data)
			end,
			OnLoaded = function(_, callback)
				table.insert(loaded, callback)
			end,
		}
		local Receipts = Services.load(Runtime, "ServerScriptService/Server/Services/Common/ReceiptService", env, {})
		Receipts:Init({ DataService = DataService })
		local service = Services.load(Runtime, "ServerScriptService/Server/Services/Common/IdentityService", env, {
			Net = net,
			FeatureFlags = flagModule,
			RateLimit = { new = always },
			PlaceInfo = {
				kind = function()
					return "Tavern"
				end,
			},
			-- 0.47 H (OB-G-63): the player stands at the Tavern School Archive
			StationReach = {
				nearest = function(_player, stationType: string)
					return if stationType == "SchoolArchive" and ceremonySite.at then { Position = 0 } else nil
				end,
			},
		})
		local granted: { string } = {}
		service:Init({
			DataService = DataService,
			ReceiptService = Receipts,
			RaidService = {
				OnSettle = function() end,
				OnRunEnded = function() end,
				IsInRun = function()
					return false
				end,
				IsPolice = function()
					return false
				end,
			},
			UnlockService = {
				Grant = function(_, _player, id: string)
					if data.Unlocks[id] then
						return false
					end
					data.Unlocks[id] = true
					table.insert(granted, id)
					return true
				end,
			},
		})
		service:Start()
		for _, callback in loaded do
			callback(player, data)
		end
		local function evolve(target: string)
			net.get("RequestLineageEvolve").OnServerEvent:Fire(player, target)
		end
		return service, data, player, net, evolve, granted
	end

	describe("0.47 G01 | IdentityService evolution and journey payment", function()
		local on = { Identities = true, Identity047 = true }

		it("OB-G-63: the evolution is confirmed only at the School Archive, with a ceremony cue", function()
			expect(LineageEvolution.atCeremony("Tavern", function(t)
				return t == "SchoolArchive"
			end)).toBe(true)
			expect(LineageEvolution.atCeremony("Neighborhood", function()
				return true
			end)).toBe(false)
			expect(LineageEvolution.atCeremony("Tavern", function()
				return false
			end)).toBe(false)
			local _, data, _, net, evolve = identityWorld(on)
			ceremonySite.at = false
			evolve("Emberkin") -- in the Tavern, away from the archive: refused, nothing used
			ceremonySite.at = true
			expect(data.Identity.Lineage).toBe("Ashborn")
			expect(data.Receipts["evolve:Emberkin"]).toBeNil()
			local cues = 0
			for _, sent in net.sent do
				if sent.remote == "EvolutionCeremony" then
					cues += 1
				end
			end
			expect(cues).toBe(0)
			evolve("Emberkin") -- at the archive
			expect(data.Identity.Lineage).toBe("Emberkin")
			local cue: any = nil
			for _, sent in net.sent do
				if sent.remote == "EvolutionCeremony" then
					cue = sent.args[1]
				end
			end
			expect(cue ~= nil and cue.lineage == "Emberkin" and cue.rarity == "Uncommon").toBe(true)
			expect(cue.seconds).toBe(Identity047.Evolution.Ceremony.CueSeconds)
		end)
		it("evolves once through IdentityService; the free activation is never repeated", function()
			local service, data, player, _, evolve = identityWorld(on)
			expect(player:GetAttribute("Lineage")).toBe("Ashborn")
			evolve("Emberkin")
			expect(data.Identity.Lineage).toBe("Emberkin")
			expect(IdentityRules.ownsLineage(data.Identity, "Ashborn")).toBe(true)
			expect(data.Receipts["evolve:Emberkin"] ~= nil).toBe(true)
			-- back to Ashborn (a normal paid switch), then "evolving" again is refused
			for index, entry in data.Identity.Archive do
				if entry.Lineage == "Ashborn" then
					IdentityRules.switchLineage(data.Identity, index)
				end
			end
			evolve("Emberkin")
			expect(data.Identity.Lineage).toBe("Ashborn")
			-- a stale target or a rank not reached changes nothing
			evolve("Cinderfolk")
			expect(data.Identity.Lineage).toBe("Ashborn")
			data.Identity.Lineage = "Emberkin"
			data.Identity.Archive = { { Lineage = "Ashborn" } }
			evolve("Cinderfolk") -- Rare needs rank II
			expect(data.Identity.Lineage).toBe("Emberkin")
			expect(data.Receipts["evolve:Cinderfolk"]).toBeNil()
			expect(service:GetModifiers(player)[1].source).toBe("race:Emberkin")
		end)
		it("a full archive keeps the evolved form pending; after resolving it activates for free", function()
			local _, data, _, _, evolve = identityWorld(on)
			data.Identity.Archive = { { Lineage = "Northerner" }, { Lineage = "Windborn" } }
			evolve("Emberkin")
			expect(data.Identity.Lineage).toBe("Ashborn")
			expect(data.Receipts["evolve:Emberkin"]).toBeNil() -- the free activation is still available
			local _, pendingId = IdentityRules.pending(data.Identity)
			expect(pendingId).toBe("Emberkin")
			expect(IdentityRules.resolvePending(data.Identity, 2)).toBe(true) -- replaces Windborn (player's choice)
			evolve("Emberkin")
			expect(data.Identity.Lineage).toBe("Emberkin")
			expect(data.Receipts["evolve:Emberkin"] ~= nil).toBe(true)
			expect(#data.Identity.Archive).toBe(2)
		end)
		it("flag off: no evolution and no journey payment", function()
			local service, data, player, _, evolve = identityWorld({ Identities = true })
			evolve("Emberkin")
			expect(data.Identity.Lineage).toBe("Ashborn")
			expect(service:EvaluateJourneys(player)).toBe(0)
		end)
		it("a completed journey pays its title once; pruned receipts and Ascension never re-pay", function()
			local service, data, player, net, _, granted = identityWorld(on)
			local journey = PathJourneys.ByPath.Pyromancer
			expect(service:EvaluateJourneys(player)).toBe(0)
			data.Identity.PathXP = xpFor(25)
			table.insert(data.Research.Done, journey.steps[2].target)
			for _, step in journey.steps do
				if step.kind == "quest" then
					data.Quests.Done[step.target] = 1
				end
			end
			expect(service:EvaluateJourneys(player)).toBe(1)
			expect(data.Unlocks["Cosmetic_TitlePathPyromancerGrandmaster"]).toBe(true)
			expect(data.Unlocks["PathJourney_Pyromancer"]).toBe(true)
			expect(service:EvaluateJourneys(player)).toBe(0)
			data.Receipts = {}
			expect(service:EvaluateJourneys(player)).toBe(0)
			data.Level = 100
			Ascension.apply(data, 5000)
			expect(service:EvaluateJourneys(player)).toBe(0)
			expect(#granted).toBe(2)
			service:SendSnapshot(player)
			local sent = net.sent[#net.sent]
			expect(sent.remote).toBe("IdentitySnapshot")
			expect(#sent.args[1].journeys).toBe(12)
			expect(sent.args[1].evolution.target).toBe("Emberkin")
		end)
	end)

	-- AscensionService with the real ReceiptService; rank rewards through fakes
	-- that use receipts like the real owners do
	local function ascensionWorld(failTicket: boolean?)
		local data = deepCopy(Data.Template)
		data.Identity.Lineage = "Hillfolk"
		data.Identity.Archive = { { Lineage = "Drakari" }, { Lineage = "Celestian", Pending = true } }
		data.Spellbook.Learned = { FrostBolt = 100, Fireball = 200 }
		data.Unlocks = { Cosmetic_TitleLorekeeper = true, Collection_X_25 = true }
		data.Progress.Atlas = { ["GDE.Secret.H.D01.1"] = 300 }
		data.Grimoire = { ["GDE.Item.TheUnbrokenTownSeal"] = true }
		data.Quests.Done = { ["GDE.Quest.Path.Pyromancer"] = 400 }
		data.Level = 100
		data.Gold = 5000
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(9, fakes.Players)
		local net = Services.net()
		local DataService = {
			GetData = function()
				return data
			end,
			Refresh = function() end,
			SaveNow = function() end,
		}
		local Receipts = Services.load(Runtime, "ServerScriptService/Server/Services/Common/ReceiptService", env, {})
		Receipts:Init({ DataService = DataService })
		local service = Services.load(Runtime, "ServerScriptService/Server/Services/Common/AscensionService", env, {
			Net = net,
			RateLimit = { new = always },
			FeatureFlags = {
				isEnabled = function(name: string)
					return name == "Ascension"
				end,
			},
		})
		local registry = {
			DataService = DataService,
			ReceiptService = Receipts,
			RaidService = { OnSettle = function() end },
			ProgressionService = {
				GrantShards = function(_, p, key: string, amount: number)
					return Receipts:Claim(p, `shards:{key}`, "Reward", function(d: any)
						d.Entitlements.Balances.AetherShards = (d.Entitlements.Balances.AetherShards or 0) + amount
					end) == "committed"
				end,
				Refresh = function() end,
			},
			UnlockService = {
				Grant = function(_, _p, id: string)
					data.Unlocks[id] = true
					return true
				end,
			},
			IdentityService = {
				GrantTicket = function(_, p, key: string)
					if failTicket then
						error("server stopped mid-reset")
					end
					return Receipts:Claim(p, `ticket:{key}`, "Reward", function(d: any)
						d.Identity.Tickets += 1
					end) == "committed"
				end,
			},
			InventoryService = { Refresh = function() end },
		}
		service:Init(registry)
		service:Start()
		local function ascend(): boolean
			local before = data.Ascension.Rank
			net.get("RequestAscension").OnServerEvent:Fire(player, "Preview")
			local token
			for i = #net.sent, 1, -1 do
				if net.sent[i].remote == "AscensionPreview" then
					token = net.sent[i].args[1].token
					break
				end
			end
			net.get("RequestAscension").OnServerEvent:Fire(player, "Confirm", token)
			return data.Ascension.Rank == before + 1
		end
		return service, data, ascend, net, player
	end

	describe("0.47 G01 | Ascension reset: atomic, every rank, archived rights kept", function()
		it("an interrupted reset leaves the save exactly as it was (no rank, no reward, no receipt)", function()
			local _, data, ascend = ascensionWorld(true)
			local before = deepCopy(data)
			expect(ascend()).toBe(false)
			expect(deepEqual(data, before)).toBe(true)
			expect(data.Receipts["ascend:1"]).toBeNil()
			expect(data.Receipts["shards:asc1"]).toBeNil()
		end)
		it("ranks I-X each reset once with their rewards; identities, spells, titles and secrets survive", function()
			local _, data, ascend = ascensionWorld(false)
			local resetGroups = {
				Gold = true,
				Stash = true,
				Packed = true,
				Recovery = true,
				Equipped = true,
				Level = true,
				XP = true,
				OwnedBrooms = true,
				House = true,
				Property = true,
				Sigils = true,
				Professions = true,
				-- changed only by the rank rewards / the reset record:
				Receipts = true,
				Entitlements = true,
				Identity = true,
				Unlocks = true,
				Ascension = true,
			}
			for rank = 1, 10 do
				data.Level = 100
				local before = deepCopy(data)
				expect(ascend()).toBe(true)
				expect(data.Ascension.Rank).toBe(rank)
				for key, value in before do
					if not resetGroups[key] then
						expect(`{key} {deepEqual(value, data[key])}`).toBe(`{key} true`)
					end
				end
				-- the Essence Archive (incl. the pending claim) and the identity are kept
				expect(deepEqual(data.Identity.Archive, before.Identity.Archive)).toBe(true)
				expect(data.Identity.Lineage).toBe("Hillfolk")
				expect(data.Identity.Tickets).toBe(before.Identity.Tickets + 1)
				for id in before.Unlocks do
					expect(data.Unlocks[id]).toBe(true)
				end
				expect(data.Unlocks[`Cosmetic_TitleAscendant{rank}`]).toBe(true)
				expect(data.Entitlements.Balances.AetherShards).toBe(rank * Progression.ShardsPerAscension)
				expect(data.Receipts[`ascend:{rank}`] ~= nil).toBe(true)
				expect(data.Gold).toBe(0)
				expect(data.Level).toBe(1)
			end
			expect(deepEqual(data.Spellbook.Learned, { FrostBolt = 100, Fireball = 200 })).toBe(true)
			expect(data.Progress.Atlas["GDE.Secret.H.D01.1"]).toBe(300)
			data.Level = 100
			expect(ascend()).toBe(false) -- no rank beyond X
			expect(data.Identity.Tickets).toBe(10)
		end)
		it("a confirm without a fresh preview token changes nothing", function()
			local _, data, _, net, player = ascensionWorld(false)
			local before = deepCopy(data)
			net.get("RequestAscension").OnServerEvent:Fire(player, "Confirm", "forged")
			expect(deepEqual(data, before)).toBe(true)
		end)
	end)
end
