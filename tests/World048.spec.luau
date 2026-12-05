--!strict
-- 0.48 WP05 reactive magical world + NPC personality + route density
-- (PX03-031..050, PX03-071..090, PX05-31..40; flag World048). Doc:
-- docs/audits/0.48/WORLD.md. Covers: every line bound to a real NPC id and a
-- real Strings key, essential Tavern services fixed at their workplaces, no
-- reward / permission / schedule effect anywhere in the new modules,
-- frequency caps, greeting suppression, verified reactions once, the
-- lineage review list, the presentation rules, the route-density audit, the
-- familiar exclusion (PX03-088) and flag-off parity.

local fs = require("@lune/fs")
local serde = require("@lune/serde")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local V = Runtime.Vector3
	local Services = require("./lib/Services")
	local Lines = Runtime.require(Shared .. "Config/NpcLines048")
	local Rules = Runtime.require(Shared .. "Util/NpcLineRules")
	local World048 = Runtime.require(Shared .. "Config/World048")
	local Moments = Runtime.require(Shared .. "Config/WorldMoments048")
	local WorldRules = Runtime.require(Shared .. "Util/WorldRules")
	local RouteDensity = Runtime.require(Shared .. "Util/RouteDensity")
	local Strings = Runtime.require(Shared .. "Config/Strings").en
	local Feedback = Runtime.require(Shared .. "Config/Feedback")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Lineages = Runtime.require(Shared .. "Config/Lineages")
	local MapTags = Runtime.require(Shared .. "Util/MapTags")
	local Hollowmere = Runtime.require(Shared .. "Config/Layouts/Hollowmere")
	local Roster = Runtime.require(Server .. "Config/NpcRoster047")
	local Content = Runtime.require(Server .. "Util/AuthoredNpcContent")
	local NpcRoster047 = Runtime.require(Server .. "Util/NpcRoster047")
	local NpcRoutine = Runtime.require(Server .. "Util/NpcRoutine")
	local NpcServices = Services.load(
		Runtime,
		Server .. "Util/AuthoredNpcServices",
		Services.engine(Runtime, {
			CollectionService = {
				GetTagged = function()
					return {}
				end,
				GetInstanceAddedSignal = function()
					return Services.signal()
				end,
				AddTag = function() end,
			},
		}),
		{ Net = Services.net() }
	)

	local catalogNpcs = serde.decode("json", fs.readFile("content/0.4.2/catalog/npcs.json"))
	local anchors = serde.decode("json", fs.readFile("content/0.4.2/catalog/anchors.json"))
	local anchorById: { [string]: any } = {}
	for _, a in anchors do
		anchorById[a.id] = a
	end
	local realIds: { [string]: boolean } = {}
	local catalogById: { [string]: any } = {}
	for _, npc in catalogNpcs do
		realIds[npc.id] = true
		catalogById[npc.id] = npc
	end
	for id in Roster.ById do
		realIds[id] = true
	end

	local NEW_SOURCES = {
		"src/shared/Config/NpcLines048.luau",
		"src/shared/Config/World048.luau",
		"src/shared/Config/WorldMoments048.luau",
		"src/shared/Util/NpcLineRules.luau",
		"src/shared/Util/WorldRules.luau",
		"src/shared/Util/RouteDensity.luau",
		"src/server/Services/Common/NpcLineService.luau",
		"src/server/Services/Common/WorldMomentService.luau",
		"src/client/Controllers/Common/NpcLineController.luau",
		"src/client/Controllers/Common/WorldReactionController.luau",
		"src/client/Controllers/Common/WorldAmbienceController.luau",
		"src/client/Util/WorldProps.luau",
	}
	local GATED = {
		"src/server/Services/Common/NpcLineService.luau",
		"src/server/Services/Common/WorldMomentService.luau",
		"src/client/Controllers/Common/NpcLineController.luau",
		"src/client/Controllers/Common/WorldReactionController.luau",
		"src/client/Controllers/Common/WorldAmbienceController.luau",
	}

	local function has(key: string?): boolean
		return type(key) == "string" and type(Strings[key]) == "string" and Strings[key] ~= ""
	end

	local function facts(over: { [string]: any }?): any
		local f = { quest = 0, district = 0, boss = 0, discovery = 0, extraction = 0, grimoire = 0 }
		for k, v in over or {} do
			f[k] = v
		end
		return f
	end

	local function context(over: { [string]: any }?): any
		local c = { combat = false, near = {} }
		for k, v in over or {} do
			c[k] = v
		end
		return c
	end

	local function hours(): { string }
		local out = {}
		for h = 0, 23 do
			for _, m in { "00", "30" } do
				table.insert(out, string.format("%02d:%s", h, m))
			end
		end
		return out
	end

	describe("0.48 WP05 | every line is bound to a real NPC and a real string", function()
		it("all 180 line sets belong to real runtime NPC ids (101 catalog + 79 roster)", function()
			local n = 0
			for id, set in Lines.Sets do
				n += 1
				if not realIds[id] then
					error(`line set for unknown NPC {id}`)
				end
				expect(has(set.routine)).toBe(true)
				if set.success ~= nil then
					expect(has(set.success)).toBe(true)
				end
				expect(Lines.Voices[set.voice] ~= nil).toBe(true)
				expect(set.region ~= nil and Lines.Ambient[set.region] ~= nil).toBe(true)
			end
			expect(n).toBe(180)
		end)
		it("every voice, joke, mishap, rivalry, ambient and lineage key exists in Config/Strings", function()
			for _, voice in Lines.Voices do
				for _, key in voice do
					expect(has(key)).toBe(true)
				end
			end
			for id, steps in Lines.Jokes do
				expect(realIds[id]).toBe(true)
				for _, key in steps do
					expect(has(key)).toBe(true)
				end
			end
			for id, key in Lines.Mishaps do
				expect(realIds[id]).toBe(true)
				expect(has(key)).toBe(true)
				expect(Feedback.Motifs[Lines.Sets[id].mishap] ~= nil).toBe(true)
			end
			for _, rivalry in Lines.Rivalries do
				expect(realIds[rivalry.a] and realIds[rivalry.b]).toBe(true)
				expect(has(rivalry.lines[1]) and has(rivalry.lines[2])).toBe(true)
			end
			for _, region in Lines.Ambient do
				for _, key in region do
					expect(has(key)).toBe(true)
				end
			end
			for _, entry in Lines.Lineage do
				for _, key in entry do
					expect(has(key)).toBe(true)
				end
			end
			for _, lineage in Lineages.List do
				expect(has(`World.Family.{lineage.family}`)).toBe(true)
			end
		end)
		it("the 46 vignettes stand at real catalog anchors and have a title", function()
			expect(#Moments.List).toBe(46)
			for _, m in Moments.List do
				expect(anchorById[m.anchor] ~= nil).toBe(true)
				expect(anchorById[m.anchor].site).toBe(m.site)
				expect(has(m.title)).toBe(true)
				expect(Feedback.Motifs[m.motif] ~= nil).toBe(true)
				expect(Moments.ById[m.id]).toBe(Moments.ByAnchor[m.anchor])
				if m.react then
					expect(World048.Reactions[m.react] ~= nil).toBe(true)
				end
			end
		end)
		it("every presentation key and motif the controllers use exists", function()
			for kind, def in World048.Reactions do
				expect(Feedback.Motifs[def.motif] ~= nil).toBe(true)
				expect(kind ~= "").toBe(true)
			end
			for kind, def in World048.FixtureLooks do
				expect(Feedback.Motifs[def.motif] ~= nil).toBe(true)
				expect(def.done == nil or Feedback.Motifs[def.done] ~= nil).toBe(true)
				expect(has(`World.Fixture.{kind}`)).toBe(true)
			end
			for _, v in World048.Viewpoints do
				expect(has(`World.Viewpoint.{v.id}`)).toBe(true)
			end
			for kind, def in World048.Underground do
				expect(has(`World.Underground.{kind}`)).toBe(true)
				expect(Feedback.Motifs[def.motif] ~= nil).toBe(true)
			end
			for place, def in World048.Phenomena do
				expect(has(`World.Phenomenon.{place}`)).toBe(true)
				expect(Feedback.Motifs[def.motif] ~= nil).toBe(true)
			end
			for weather, def in World048.Weather do
				expect(has(`World.Weather.{weather}`)).toBe(true)
				expect(Feedback.Motifs[def.motif] ~= nil).toBe(true)
			end
			for _, def in World048.Rare do
				expect(has(`World.Rare.{def.id}`)).toBe(true)
				expect(Feedback.Motifs[def.motif] ~= nil).toBe(true)
			end
			for _, def in World048.Wildlife do
				expect(Feedback.Motifs[def.motif] ~= nil).toBe(true)
			end
			for _, key in
				{
					"World.Door.Greet1",
					"World.Door.Greet2",
					"World.Reveal.Solved",
					"World.Reveal.Repaired",
					"World.Reveal.Grounded",
				}
			do
				expect(has(key)).toBe(true)
			end
		end)
	end)

	describe("0.48 WP05 | essential Tavern services stay at their workplaces", function()
		local tavern = fs.readFile("src/server/Services/Tavern/TavernBuilderService.luau")
		it("every essential NPC keeps one anchored work row at a Tavern anchor at every hour", function()
			expect(#Roster.Essential).toBe(12)
			for _, id in Roster.Essential do
				local record = NpcRoster047.anchored(Content[id])
				expect(next(record.routes)).toBeNil()
				expect(#record.schedule).toBe(1)
				expect(anchorById[record.workAnchor] ~= nil).toBe(true)
				expect(anchorById[record.workAnchor].site).toBe("TAVERN")
				local bound = { [record.workAnchor] = true }
				for _, hhmm in hours() do
					local d = NpcRoutine.decide(record.schedule, hhmm, bound, false, record.shelter, nil)
					expect(d.anchor).toBe(record.workAnchor)
					expect(d.activity).toBe("work")
				end
				expect(NpcRoutine.decide(record.schedule, "02:00", bound, true, record.shelter, nil).anchor).toBe(
					record.workAnchor
				)
			end
		end)
		it("each essential NPC's service rides on the NPC and is open whenever it works (always)", function()
			local roles = NpcServices.Roles
			for _, id in Roster.Essential do
				local npc = catalogById[id]
				expect(npc ~= nil and npc.home == "TAVERN").toBe(true)
				local served = roles.stations[npc.role] ~= nil
					or roles.buyers[npc.role] ~= nil
					or roles.smiths[npc.role] ~= nil
					or roles.healers[npc.role] ~= nil
					or roles.watch[npc.role] ~= nil
					or roles.duties[npc.role] ~= nil
				expect(served).toBe(true)
			end
			-- AuthoredNpcServices.bind: the service pad / prompt is welded to the NPC
			-- and open exactly while Activity == "work" (true at every hour above)
			local binder = fs.readFile("src/server/Util/AuthoredNpcServices.luau")
			expect(string.find(binder, 'model:GetAttribute("Activity") == "work"', 1, true) ~= nil).toBe(true)
			expect(string.find(binder, "weld.Part0, weld.Part1, weld.Parent = root, pad, pad", 1, true) ~= nil).toBe(
				true
			)
			-- the Tavern's own stations stay built in the hall
			for _, station in
				{ "Shop", "Stash", "Quartermaster", "MapBoard", "Quests", "Workbench", "TravelNeighborhood" }
			do
				expect(string.find(tavern, `"{station}"`, 1, true) ~= nil).toBe(true)
			end
		end)
		it("the World modules can never move an NPC or change a schedule, service or quest", function()
			for _, path in NEW_SOURCES do
				local source = fs.readFile(path)
				for _, token in
					{
						'SetAttribute("Activity"',
						'SetAttribute("NpcId"',
						'SetAttribute("Essential"',
						'SetAttribute("ServiceOpen"',
						"MoveTo(",
						"Navigator",
						"NpcRoutine",
						"PivotTo(",
						":SetSchedule",
						"QuestService",
						":Accept(",
					}
				do
					if string.find(source, token, 1, true) then
						error(`{path} uses {token}`)
					end
				end
			end
			local npcService = fs.readFile("src/server/Services/Common/NpcService.luau")
			expect(string.find(npcService, "local talkHook: TalkHook? = nil", 1, true) ~= nil).toBe(true)
			-- the hook only runs after NpcService chose its line; with no hook the 0.47 Notify path is unchanged
			expect(
				string.find(npcService, 'Notify:FireClient(player, `{displayName}: {line}`, "info")', 1, true) ~= nil
			).toBe(true)
		end)
	end)

	describe("0.48 WP05 | lines and ambience never grant, open or permit anything", function()
		it("no new module touches items, gold, receipts, unlocks, saves or doors, or sends a request", function()
			for _, path in NEW_SOURCES do
				local source = fs.readFile(path)
				for _, token in
					{
						":Claim(",
						":Grant",
						":Deliver(",
						"AddGold",
						":Transact(",
						"ReceiptService",
						"InventoryService",
						"UnlockService",
						"PurchaseService",
						"ProgressionService",
						":Discover(",
						":FireServer(",
						"OnServerEvent",
						"CanCollide = true",
						'SetAttribute("Solved"',
						'SetAttribute("Open"',
						'SetAttribute("Broken"',
						'SetAttribute("Repaired"',
						"HiddenUntilSolved",
						"UpdateData",
						"SetData",
					}
				do
					if string.find(source, token, 1, true) then
						error(`{path} uses {token}`)
					end
				end
			end
		end)
		it("world props never collide, block queries or take a consequential tag", function()
			local source = fs.readFile("src/server/Services/Common/WorldMomentService.luau")
			expect(string.find(source, "part.CanCollide = false", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "part.CanQuery = false", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "part.CanTouch = false", 1, true) ~= nil).toBe(true)
			for _, tag in { "MagicFixture", "Container", "Destructible", "Station", "Building" } do
				if string.find(source, `AddTag(part, MapTags.{tag})`, 1, true) then
					error(`world prop tagged {tag}`)
				end
			end
			-- Tavern decorations are never stations
			local tavern = fs.readFile("src/server/Services/Tavern/TavernBuilderService.luau")
			for name in World048.TavernTags do
				expect(string.find(tavern, `station({string.lower(name)},`, 1, true)).toBeNil()
			end
			expect(MapTags.WorldReactive).toBe("WorldReactive")
			expect(MapTags.WorldVignette).toBe("WorldVignette")
		end)
		it("a line pick carries only text: no reward, item, gold or permission field", function()
			local session = Rules.newSession()
			local allowed = {
				kind = true,
				npc = true,
				key = true,
				text = true,
				values = true,
				partner = true,
				partnerKey = true,
				motif = true,
			}
			local now = 1000
			for id in Lines.Sets do
				local p = Rules.ambient(
					Lines,
					id,
					facts({ lineage = "Thornwick" }),
					context({ near = { [id] = true } }),
					session,
					now
				)
				now += 1000
				if p then
					for field in p do
						expect(allowed[field]).toBe(true)
					end
				end
			end
		end)
	end)

	describe("0.48 WP05 | greeting suppression and verified reactions (PX03-071..073, 080)", function()
		local id = "T.N1"
		local existing = { "Service line A.", "Service line B.", "Welcome to the hearth." }
		it("first talk greets, a quick repeat steps through service lines, a revisit gets a short welcome", function()
			local s = Rules.newSession()
			local first = Rules.talk(Lines, id, facts(), s, 0, existing, false)
			expect(first.kind).toBe("greeting")
			expect(first.text).toBe("Welcome to the hearth.")
			local second = Rules.talk(Lines, id, facts(), s, 10, existing, false)
			expect(second.kind).toBe("service")
			expect(second.text).toBe("Service line A.")
			local third = Rules.talk(Lines, id, facts(), s, 20, existing, false)
			expect(third.text).toBe("Service line B.")
			local fourth = Rules.talk(Lines, id, facts(), s, 30, existing, false)
			expect(fourth.text).toBe("Service line A.") -- the greeting is never repeated
			local back = Rules.talk(Lines, id, facts(), s, 30 + Rules.Caps.RevisitSeconds, existing, false)
			expect(back.kind).toBe("welcome")
			expect(has(back.key)).toBe(true)
		end)
		it("a returning player with a finished quest from this NPC or district is recognised", function()
			local s = Rules.newSession()
			local p = Rules.talk(Lines, id, facts({ district = 2 }), s, 0, existing, false)
			expect(p.kind).toBe("returning")
			expect(has(p.key)).toBe(true)
		end)
		it("quest, danger and law lines are never replaced (blocked = keep NpcService's line)", function()
			local s = Rules.newSession()
			expect(Rules.talk(Lines, id, facts(), s, 0, existing, true)).toBeNil()
			expect(Rules.talk(Lines, "Not.A.Real.Npc", facts(), s, 0, existing, false)).toBeNil()
		end)
		it("a verified accomplishment is acknowledged once, only when the saved counter rose", function()
			local s = Rules.newSession()
			Rules.talk(Lines, id, facts({ boss = 3 }), s, 0, existing, false) -- baseline: 3 bosses before this session
			expect(Rules.talk(Lines, id, facts({ boss = 3 }), s, 5, existing, false).kind).toBe("service")
			local react = Rules.talk(Lines, id, facts({ boss = 4 }), s, 10, existing, false)
			local reacts = Lines.Sets[id].reacts
			if table.find(reacts, "boss") then
				expect(react.kind).toBe("reaction")
				expect(has(react.key)).toBe(true)
			end
			-- another NPC does not repeat the same acknowledgement
			local other = "T.N3"
			Rules.talk(Lines, other, facts({ boss = 4 }), s, 11, existing, false)
			local again = Rules.talk(Lines, other, facts({ boss = 4 }), s, 12, existing, false)
			expect(again.kind ~= "reaction").toBe(true)
		end)
	end)

	describe("0.48 WP05 | ambient frequency caps (PX03-075..079, PX05-38..40)", function()
		local id = "T.N1"
		it("one line per player per PlayerGap, per NPC per NpcGap, none in combat or right after a talk", function()
			local s = Rules.newSession()
			expect(Rules.ambient(Lines, id, facts(), context({ combat = true }), s, 0)).toBeNil()
			local p = Rules.ambient(Lines, id, facts(), context(), s, 0)
			expect(p ~= nil).toBe(true)
			expect(Rules.ambient(Lines, "T.N3", facts(), context(), s, Rules.Caps.PlayerGap - 1)).toBeNil()
			expect(Rules.ambient(Lines, id, facts(), context(), s, Rules.Caps.PlayerGap + 1)).toBeNil() -- NpcGap
			expect(Rules.ambient(Lines, "T.N3", facts(), context(), s, Rules.Caps.PlayerGap + 1) ~= nil).toBe(true)
			Rules.talk(Lines, "T.N4", facts(), s, 500, { "Hello." }, false)
			expect(Rules.ambient(Lines, "T.N4", facts(), context(), s, 500 + Rules.Caps.TalkQuiet - 1)).toBeNil()
		end)
		it("never more than SessionMax ambient lines a session, never the same line twice in a row", function()
			local s = Rules.newSession()
			local n, now, last = 0, 0, nil
			for _ = 1, 400 do
				now += Rules.Caps.NpcGap
				local p = Rules.ambient(Lines, id, facts(), context(), s, now)
				if p then
					n += 1
					if last ~= nil then
						expect(p.key ~= last).toBe(true)
					end
					last = p.key
				end
			end
			expect(n).toBe(Rules.Caps.SessionMax)
		end)
		it("running jokes advance at most 3 steps, JokeGap apart; dignified NPCs never joke or mishap", function()
			local count = 0
			for jokeId, steps in Lines.Jokes do
				count += 1
				expect(#steps).toBeAtMost(3)
				expect(Lines.Sets[jokeId].dignified).toBe(false)
			end
			expect(count).toBeAtMost(6)
			for mishapId in Lines.Mishaps do
				expect(Lines.Sets[mishapId].dignified).toBe(false)
			end
			for _, r in Lines.Rivalries do
				expect(Lines.Sets[r.a].dignified or Lines.Sets[r.b].dignified).toBe(false)
			end
			local s = Rules.newSession()
			local jokes, now = 0, 0
			for _ = 1, 60 do
				now += Rules.Caps.NpcGap
				local p = Rules.ambient(Lines, "T.N1", facts(), context(), s, now)
				if p and p.kind == "joke" then
					jokes += 1
				end
			end
			expect(jokes).toBeAtMost(#Lines.Jokes["T.N1"])
		end)
		it("a rivalry needs both NPCs near and plays once per RivalryGap; context lines play once", function()
			local r = Lines.Rivalries[1]
			local s = Rules.newSession()
			local near = { [r.a] = true, [r.b] = true }
			local p = Rules.ambient(Lines, r.a, facts(), context({ near = near }), s, 0)
			expect(p.kind).toBe("rivalry")
			expect(p.partner).toBe(r.b)
			local q = Rules.ambient(Lines, r.b, facts(), context({ near = near }), s, Rules.Caps.NpcGap)
			expect(q == nil or q.kind ~= "rivalry").toBe(true)
			local e = Rules.newSession()
			local ev = Rules.ambient(Lines, "T.N3", facts(), context({ eventKey = "Fair" }), e, 0)
			expect(ev.kind).toBe("event")
			local ev2 = Rules.ambient(Lines, "T.N5", facts(), context({ eventKey = "Fair" }), e, Rules.Caps.NpcGap)
			expect(ev2 == nil or ev2.kind ~= "event").toBe(true)
		end)
	end)

	describe("0.48 WP05 | lineage reactions: reviewed, respectful, opt-in by NPC (PX03-074)", function()
		it("only the reviewed NPCs speak about lineage, each with its own lines (founder 2026-12-05)", function()
			local reviewed = { "T.N2", "T.N5", "T.N13", "M.N02", "M.N07", "M.N17", "A.N07", "A.N19" }
			local flagged = {}
			for id, set in Lines.Sets do
				if set.lineage then
					table.insert(flagged, id)
					expect(Lines.Lineage[id] ~= nil).toBe(true)
				end
			end
			table.sort(flagged)
			table.sort(reviewed)
			expect(table.concat(flagged, ",")).toBe(table.concat(reviewed, ","))
			local seen: { [string]: string } = {}
			for id, entry in Lines.Lineage do
				for context, key in entry do
					local text = Strings[key]
					expect(string.find(text, "{lineage}", 1, true) ~= nil).toBe(true)
					-- Family speaks before a Path is chosen; Match / Cross name the Path
					expect(string.find(text, "{path}", 1, true) ~= nil).toBe(context ~= "Family")
					-- no lineage is named or singled out: the player's own name is filled in
					for _, lineage in Lineages.List do
						expect(string.find(text, lineage.displayName, 1, true)).toBeNil()
					end
					-- NPC-specific: no two NPCs share a sentence
					expect(seen[text]).toBeNil()
					seen[text] = id
				end
			end
		end)
		it("the context picks the line: no Path = Family, same element = Match, other = Cross", function()
			local entry = Lines.Lineage["T.N5"]
			local function first(f: any): any
				local s = Rules.newSession()
				local now = 0
				for _ = 1, 30 do
					now += Rules.Caps.NpcGap
					local p = Rules.ambient(Lines, "T.N5", facts(f), context(), s, now)
					if p and p.kind == "lineage" then
						return p
					end
				end
				return nil
			end
			local none = first({ lineage = "Ashborn", element = "fire" })
			expect(none.key).toBe(entry.Family)
			expect(none.values.element).toBe("fire")
			local match = first({ lineage = "Ashborn", element = "fire", path = "Pyromancer", pathMatch = true })
			expect(match.key).toBe(entry.Match)
			expect(match.values.path).toBe("Pyromancer")
			local cross = first({ lineage = "Ashborn", element = "fire", path = "Cryomancer", pathMatch = false })
			expect(cross.key).toBe(entry.Cross)
		end)
		it("a lineage line plays at most once per NPC per session, only when the player has a lineage", function()
			local s = Rules.newSession()
			local seen, now = 0, 0
			for _ = 1, 30 do
				now += Rules.Caps.NpcGap
				local p = Rules.ambient(Lines, "T.N2", facts({ lineage = "Thornwick" }), context(), s, now)
				if p and p.kind == "lineage" then
					seen += 1
					expect(p.values.lineage).toBe("Thornwick")
				end
			end
			expect(seen).toBe(1)
			local none = Rules.newSession()
			for _ = 1, 30 do
				now += Rules.Caps.NpcGap
				local p = Rules.ambient(Lines, "T.N2", facts(), context(), none, now)
				expect(p == nil or p.kind ~= "lineage").toBe(true)
			end
		end)
	end)

	describe("0.48 WP05 | magical world presentation rules (PX03-031..050, 081..090)", function()
		it("decorations react only to their element, within reach, capped and cooled down", function()
			local decor = {
				{ key = "a", react = "Ignite", at = V.new(0, 0, 0) },
				{ key = "b", react = "Freeze", at = V.new(2, 0, 0) },
				{ key = "c", react = "Ignite", at = V.new(50, 0, 0) },
			}
			local hit = WorldRules.targets(decor, "Fire", V.new(0, 0, 0), nil)
			expect(#hit).toBe(1)
			expect(hit[1].key).toBe("a")
			expect(#WorldRules.targets(decor, "Frost", V.new(0, 0, 0), nil)).toBe(1)
			expect(#WorldRules.targets(decor, "Shadow", V.new(0, 0, 0), nil)).toBe(0)
			expect(#WorldRules.targets(decor, "Fire", V.new(0, 0, 0), 50)).toBe(2)
			expect(WorldRules.reactsTo("Door", "Fire")).toBe(false) -- doors greet on approach only
			local state = WorldRules.newReacting()
			expect(WorldRules.canReact(state, "a", 0)).toBe(true)
			state.at.a = 0
			expect(WorldRules.canReact(state, "a", World048.Caps.PropCooldown - 0.1)).toBe(false)
			state.active = World048.Caps.MaxReactions
			expect(WorldRules.canReact(state, "z", 100)).toBe(false)
		end)
		it("one ambient beat at a time, BeatGap apart, none in combat or at Minimal effects", function()
			local beats = WorldRules.newBeats()
			local full = { scale = 1, motion = true }
			expect(WorldRules.canBeat(beats, 0, false, full)).toBe(true)
			expect(WorldRules.canBeat(beats, 0, true, full)).toBe(false)
			expect(WorldRules.canBeat(beats, 0, false, { scale = 0, motion = true })).toBe(false)
			WorldRules.beat(beats, 0)
			expect(WorldRules.canBeat(beats, World048.Caps.BeatGap - 1, false, full)).toBe(false)
			expect(WorldRules.canBeat(beats, World048.Caps.BeatGap, false, full)).toBe(true)
			expect(WorldRules.inCombat(nil, 0, World048.Caps.CombatQuiet - 1)).toBe(true)
			expect(WorldRules.inCombat(0, nil, World048.Caps.CombatQuiet + 1)).toBe(false)
			expect(WorldRules.motion("Spin", { scale = 1, motion = false })).toBe("Glow") -- Reduced motion
		end)
		it("vignettes play on the first visit, then at most every MomentCooldown; dusk ones at night only", function()
			local beats = WorldRules.newBeats()
			expect(WorldRules.momentReady(beats, "m", 0, false, false)).toBe(true)
			WorldRules.markMoment(beats, "m", 0)
			expect(WorldRules.momentReady(beats, "m", World048.Caps.MomentCooldown - 1, false, false)).toBe(false)
			expect(WorldRules.momentReady(beats, "m", World048.Caps.MomentCooldown, false, false)).toBe(true)
			expect(WorldRules.momentReady(beats, "n", 0, true, false)).toBe(false)
			expect(WorldRules.momentReady(beats, "n", 0, true, true)).toBe(true)
		end)
		it("rare spectacles are deterministic, uncommon and carry no reward (PX03-087)", function()
			local count = 0
			for day = 1, 500 do
				local a = WorldRules.rare(day, "H")
				expect(a == WorldRules.rare(day, "H")).toBe(true)
				if a then
					count += 1
					for field in a do
						expect(field == "id" or field == "motif" or field == "color").toBe(true)
					end
				end
			end
			expect(count).toBeAtLeast(50)
			expect(count).toBeAtMost(150)
		end)
		it("place keys, viewpoints and underground identities resolve from the real data", function()
			expect(WorldRules.placeKey("Tavern", nil, nil)).toBe("T")
			expect(WorldRules.placeKey("Map", "Map1", nil)).toBe("H")
			expect(WorldRules.placeKey("Neighborhood", nil, "M.HOME")).toBe("M.HOME")
			expect(WorldRules.layoutOf("Map1")).toBe("Hollowmere")
			for _, place in { "T", "H", "S", "M", "A", "H.HOME", "S.HOME", "M.HOME", "A.HOME" } do
				expect(World048.Phenomena[place] ~= nil).toBe(true) -- every region and all four neighborhoods
			end
			local v = World048.Viewpoints[1]
			expect(WorldRules.viewpoint("Hollowmere", v.at)).toBe(v.id)
			expect(WorldRules.viewpoint("Hollowmere", v.at - V.new(0, 30, 0))).toBeNil()
			local found = 0
			for _, b in Hollowmere.buildings do
				if b.shape == "underground" then
					found += 1
					expect(World048.Underground[b.type] ~= nil).toBe(true)
					expect(WorldRules.underground(Hollowmere, b.at + V.new(0, 1, 0))).toBe(b.type)
				end
			end
			expect(found).toBeAtLeast(1)
		end)
		it("mystery cues only near visible step markers; the discovery card follows the saved entry", function()
			local ambience = fs.readFile("src/client/Controllers/Common/WorldAmbienceController.luau")
			expect(string.find(ambience, "marker.Transparency < 1", 1, true) ~= nil).toBe(true)
			local server = fs.readFile("src/server/Services/Common/WorldMomentService.luau")
			expect(string.find(server, "AchievementService:OnDiscovered(onDiscovered)", 1, true) ~= nil).toBe(true)
			expect(string.find(server, "FixtureService:OnUsed(onFixtureUsed)", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.48 WP05 | route density (PX05-31..40)", function()
		local roads = {}
		for i, r in Hollowmere.roads do
			table.insert(roads, { from = r.from, to = r.to, width = r.width, name = World048.RoadNames[i] })
		end
		it("the audit finds the empty Hollowmere stretch and the roadside decorations fill it", function()
			expect(#World048.RoadNames).toBe(#Hollowmere.roads)
			local pois = RouteDensity.layoutPois(Hollowmere)
			local before = RouteDensity.audit(roads, pois)
			expect(#before).toBeAtLeast(1)
			local with = table.clone(pois)
			for _, r in World048.Roadside do
				table.insert(with, { at = r.at, kind = "roadside" })
			end
			expect(#RouteDensity.audit(roads, with)).toBe(0)
		end)
		it("roadside decorations stand beside their road, never on it, and add no encounter", function()
			local function distance(p: any, a: any, b: any): number
				local ab = V.new(b.X - a.X, 0, b.Z - a.Z)
				local ap = V.new(p.X - a.X, 0, p.Z - a.Z)
				local t = math.clamp(ap:Dot(ab) / ab:Dot(ab), 0, 1)
				return (ap - ab * t).Magnitude
			end
			for _, def in World048.Roadside do
				expect(def.layout).toBe("Hollowmere")
				expect(World048.RoadsideKinds[def.kind] ~= nil).toBe(true)
				local best = math.huge
				for _, r in roads do
					if r.name == def.road then
						best = math.min(best, distance(def.at, r.from, r.to))
					end
				end
				local nearest = math.huge
				for _, r in roads do
					local d = distance(def.at, r.from, r.to) - (r.width or 8) / 2
					nearest = math.min(nearest, d)
				end
				expect(best).toBeAtMost(30)
				expect(nearest > 0).toBe(true) -- off the road surface
			end
			local config = fs.readFile("src/shared/Config/World048.luau")
			for _, token in { "enemySpawns", "Encounter", "Loot" } do
				expect(string.find(config, token, 1, true)).toBeNil()
			end
		end)
		it("NPC lines never force dialogue: ambient lines need no input, talk lines only answer a prompt", function()
			local controller = fs.readFile("src/client/Controllers/Common/NpcLineController.luau")
			expect(string.find(controller, "Modal", 1, true)).toBeNil()
			expect(string.find(controller, "label.Active = false", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.48 WP05 | exclusions and flag-off parity", function()
		it("PX03-088: no familiar, companion or pet feature in the World modules", function()
			for _, path in NEW_SOURCES do
				local source = string.lower(fs.readFile(path))
				for _, word in { "familiar", "companion", "sanctuary", "minigame" } do
					-- identifiers and keys only; the generated lines are checked below
					if path ~= "src/shared/Config/NpcLines048.luau" and string.find(source, word, 1, true) then
						error(`{path} mentions {word}`)
					end
				end
			end
			for key in Strings do
				if string.sub(key, 1, 6) == "World." or string.sub(key, 1, 3) == "Ui." then
					local lower = string.lower(key)
					expect(string.find(lower, "familiar", 1, true)).toBeNil()
					expect(string.find(lower, "companion", 1, true)).toBeNil()
				end
			end
			expect(Features.Flags.Familiars).toBeNil()
		end)
		it("World048 is off by default and on in the Gameplay profile", function()
			expect(Features.Flags.World048.default).toBe(false)
			expect(Features.Profiles.Gameplay.World048).toBe(true)
		end)
		it("every World service and controller does nothing with the flag off", function()
			for _, path in GATED do
				local source = fs.readFile(path)
				expect(
					string.find(source, 'if not FeatureFlags.isEnabled("World048") then\n\t\treturn', 1, true) ~= nil
				).toBe(true)
			end
			-- the remotes are server -> client facts only (no Request handler to validate)
			local net = fs.readFile("src/shared/Net.luau")
			local start = string.find(net, "-- 0.48 World (WP05)", 1, true)
			expect(start ~= nil).toBe(true)
			expect(string.find(net, '"NpcLine"', 1, true) ~= nil).toBe(true)
			expect(string.find(net, '"WorldMoment"', 1, true) ~= nil).toBe(true)
		end)
	end)
end
