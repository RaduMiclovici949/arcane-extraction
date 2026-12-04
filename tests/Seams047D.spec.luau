--!strict
-- 0.47 D seams (docs/audits/0.47/D/SEAMS.md): the four Chapter D lanes as
-- one chapter. Quest givers are the roster NPCs (desk only as fallback), the
-- finale secret gates read the exploration lane's discovery record through
-- one predicate, explored sites carry the anchors the quest and NPC lanes
-- snap to, quest rewards credit faction standing inside their own receipt
-- claim, NPC rapport reads standing, and rumors point at explored secrets.

local fs = require("@lune/fs")
local Roblox = require("@lune/roblox")
local Services = require("./lib/Services")
local Sockets = require("./lib/Sockets")
local Saves = require("./fixtures/Saves")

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

-- The region as MapBuilderService builds it: AuthoredWorld, then the batch
-- with the already-built world as the obstacle source.
local function buildRegion(Runtime: any, regionId: string): (any, any, { [string]: { any } })
	local authoredTags: { [string]: { any } } = {}
	if regionId == "H" then
		authoredTags.Channel = {}
		for _, id in { "H.G1", "H.G3", "H.G6" } do
			local gate = Roblox.Instance.new("Part")
			gate:SetAttribute("GateId", id)
			table.insert(authoredTags.Channel, gate)
		end
	end
	local authored = loadWorld(Runtime, "AuthoredWorld", authoredTags).region(regionId).root
	local tags: { [string]: { any } } = { Building = {} }
	for _, name in HOSTS do
		local host = Roblox.Instance.new("Model")
		host.Name = name
		table.insert(tags.Building, host)
	end
	local World = loadWorld(Runtime, "ExploreWorld", tags)
	return World, World.region(regionId, authored), tags, authored
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Quests047 = Runtime.require(Shared .. "Config/Quests047")
	local Rules = Runtime.require(Shared .. "Util/QuestRules047")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local ExploreRules = Runtime.require(Shared .. "Util/ExploreRules")
	local MapTags = Runtime.require(Shared .. "Util/MapTags")
	local Factions = Runtime.require(Shared .. "Config/Factions")
	local Features = Runtime.require(Shared .. "Config/Features")
	local FeatureFlags = Runtime.require(Shared .. "Util/FeatureFlags")
	local Secrets = Runtime.require(Shared .. "Config/Secrets")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Roster = Runtime.require(Server .. "Config/NpcRoster047")
	local Trails = Runtime.require(Server .. "Config/TreasureTrails")
	local NpcRoster047 = Runtime.require(Server .. "Util/NpcRoster047")
	local NpcRapport = Runtime.require(Server .. "Util/NpcRapport")
	local Catalog = Runtime.require(Server .. "Util/AuthoredCatalog")
	local LegacyQuests = Runtime.require(Shared .. "Config/Quests")
	local FactionCredit = Runtime.require(Server .. "Util/FactionCredit")
	local Runtime047 = Runtime.require(Server .. "Util/Quests047Runtime")
	local SaveMigrations = Runtime.require(Server .. "Util/SaveMigrations")
	local TreasureHunt = Runtime.require(Server .. "Util/TreasureHunt")

	-- the two finales whose gate was outside the D03 batch (0.47 E OB-D-01 built it)
	local FORMER_SEAM_FINALES = { ["GDE.Quest.S.D06.4"] = true, ["GDE.Quest.M.D06.4"] = true }

	local function src(path: string): string
		return fs.readFile(path)
	end

	describe("0.47 D seams | quest givers are the roster NPCs", function()
		it("every new quest's giver is a roster NPC that serves quests under that id", function()
			for _, def in Quests047.List do
				local npc = Roster.ById[def.giver]
				expect(`{def.id} {npc ~= nil}`).toBe(`{def.id} true`)
				expect(npc.name).toBe(def.giverName)
			end
			-- the NPC body is a Quests station whose Giver = its bible id
			local npcService = src("src/server/Services/Common/NpcService.luau")
			expect(string.find(npcService, 'root:SetAttribute("Giver", id)', 1, true) ~= nil).toBe(true)
			expect(string.find(npcService, 'model:SetAttribute("NpcId", id)', 1, true) ~= nil).toBe(true)
		end)

		it("the NPC serves while on duty with the roster on; the desk only otherwise", function()
			expect(Rules.giverMode(true, true)).toBe("npc")
			expect(Rules.giverMode(true, false)).toBe("desk") -- absent or resting
			expect(Rules.giverMode(false, true)).toBe("desk") -- roster flag off
			expect(Rules.giverMode(false, false)).toBe("desk")
			expect(Rules.deskAnchor(Quests047.ById["GDE.Quest.H.D01.1"])).toBe("H.D01.public-intake")
			-- QuestService routes offer and turn-in through that rule, nothing else
			local quests = src("src/server/Services/Common/QuestService.luau")
			expect(string.find(quests, "QuestRules047.giverMode(", 1, true) ~= nil).toBe(true)
			expect(string.find(quests, 'isEnabled("NpcRoster047")', 1, true) ~= nil).toBe(true)
			expect(Strings.en["Quest.Quest047GiverOnDuty"] ~= nil).toBe(true)
		end)

		it("the journal waypoint points at the giver once the quest is ready to hand in", function()
			local def = Quests047.ById["GDE.Quest.H.D01.1"]
			local save: any = { Quests = { Done = {}, Authored = {} } }
			local player: any = { UserId = 9 }
			local runtime = Runtime047.new({}, {
				holds = function()
					return true
				end,
				grant = function() end,
			})
			expect(runtime.issue(player, save, def.id, "inst-1", {})).toBe(true)
			local function row(): any
				for _, entry in
					runtime.list(player, save, {}, function()
						return false
					end, function(d: any)
						return d.giver
					end)
				do
					if entry.id == def.id then
						return entry
					end
				end
				return nil
			end
			-- a step is open: the waypoint is that step's prop
			expect(row().nextAnchor).toBe(`{def.steps[1].id}@9`)
			-- every step done: back to the giver NPC (QuestController resolves NpcId)
			save.Quests.Authored[def.id].matched[def.steps[1].id] = "done"
			local ready = row()
			expect(ready.nextAnchor).toBe(def.giver)
			expect(ready.nextLabel).toBe(`Return to {def.giverName}`)
			local controller = src("src/client/Controllers/Common/QuestController.luau")
			expect(string.find(controller, "GetTagged(MapTags.Npc)", 1, true) ~= nil).toBe(true)
			expect(string.find(controller, 'GetAttribute("NpcId") == anchorId', 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.47 D seams | finale secret gates read the exploration record", function()
		it("8 gated finales; every gate is an explored secret, offered once it is found", function()
			local gated, seams = 0, {}
			for _, def in Quests047.List do
				if def.secrets then
					gated += 1
					for _, secret in Rules.secretSeams(def) do
						table.insert(seams, `{def.id}:{secret}`)
					end
				end
			end
			expect(gated).toBe(8)
			-- 0.47 E OB-D-01: S.D06 and M.D06 are explored, so no gate is a seam
			expect(table.concat(seams, ",")).toBe("")
			local save: any = { Quests = { Done = {}, Authored = {} } }
			local always = {
				secretRevealed = function()
					return true
				end,
			}
			local never = {
				secretRevealed = function()
					return false
				end,
			}
			local offered = 0
			for _, def in Quests047.List do
				if def.secrets then
					for _, prerequisite in def.prerequisites do
						save.Quests.Done[prerequisite] = 1
					end
					expect(`{def.id} {Rules.available(def, save, never)}`).toBe(`{def.id} false`)
					if Rules.available(def, save, always) then
						offered += 1
					end
				end
			end
			expect(offered).toBe(8)
			for id in FORMER_SEAM_FINALES do
				local ok, reason = Rules.available(Quests047.ById[id], save, always)
				expect(`{id} {ok} {reason}`).toBe(`{id} true nil`)
			end
		end)

		it("the regional chronicles that waited on a seam finale only wait on the finale itself", function()
			local waiting = {}
			for _, def in Quests047.List do
				for _, prerequisite in def.prerequisites do
					if FORMER_SEAM_FINALES[prerequisite] then
						table.insert(waiting, def.id)
					end
				end
			end
			table.sort(waiting)
			expect(table.concat(waiting, ",")).toBe("GDE.Quest.Region.M.2,GDE.Quest.Region.S.2")
			for _, id in waiting do
				expect(#Rules.secretSeams(Quests047.ById[id])).toBe(0)
			end
		end)

		it("one discovery predicate: the exploration claim counts, nothing else for a GDE secret", function()
			local id = "GDE.Secret.H.D01.1"
			expect(ExploreRules.discovered({ Receipts = {}, Quests = {} }, id)).toBe(false)
			-- Atlas alone is not the exploration record (no copy, no shortcut)
			expect(ExploreRules.discovered({ Progress = { Atlas = { [id] = 1 } } }, id)).toBe(false)
			expect(ExploreRules.discovered({ Receipts = { [ExploreRules.receiptKey(id)] = { At = 1 } } }, id)).toBe(
				true
			)
			-- the durable claim survives receipt pruning (FD46-03)
			expect(ExploreRules.discovered({ Quests = { ItemClaims = { [ExploreRules.claimKey(id)] = true } } }, id)).toBe(
				true
			)
			-- a legacy catalog secret keeps its Atlas record
			expect(ExploreRules.discovered({ Progress = { Atlas = { ["SEC.H.01"] = 1 } } }, "SEC.H.01")).toBe(true)
			-- the quest gate reads it; the old Puzzles copy is gone
			local quests = src("src/server/Services/Common/QuestService.luau")
			expect(string.find(quests, "ExploreRules.discovered(data, secretId)", 1, true) ~= nil).toBe(true)
			expect(string.find(quests, "Progress.Puzzles", 1, true)).toBeNil()
		end)

		it("the real ReceiptService claim the exploration lane writes opens the finale", function()
			FeatureFlags._set("Factions047", false)
			local env = Services.engine(Runtime)
			local data: any = { Receipts = {}, Quests = { Done = {}, Authored = {} } }
			local receipts = Services.load(Runtime, Server .. "Services/Common/ReceiptService", env, {
				Net = Services.net(),
				FeatureFlags = FeatureFlags,
			})
			receipts:Init({
				DataService = {
					GetData = function()
						return data
					end,
				},
			})
			local player = Services.player(11, nil)
			local def = Quests047.ById["GDE.Quest.H.D01.4"]
			for _, prerequisite in def.prerequisites do
				data.Quests.Done[prerequisite] = 1
			end
			local ctx = {
				secretRevealed = function(secretId: string): boolean
					return ExploreRules.discovered(data, secretId)
				end,
			}
			expect(Rules.available(def, data, ctx)).toBe(false)
			expect(receipts:Claim(player, ExploreRules.receiptKey("GDE.Secret.H.D01.1"), "Secret", function() end)).toBe(
				"committed"
			)
			expect(Rules.available(def, data, ctx)).toBe(true)
			FeatureFlags._set("Factions047", nil)
		end)
	end)

	describe("0.47 D seams | explored sites carry the anchors both lanes snap to", function()
		it("every site gets <site>, <site>.entry and <site>.work Anchor parts (same tag + attribute)", function()
			expect(MapTags.Anchor).toBe("Anchor")
			-- the readers use the same tag and attribute
			for _, path in
				{
					"src/server/Services/Map/DistrictQuestService.luau",
					"src/server/Services/Common/NpcService.luau",
				}
			do
				local source = src(path)
				expect(string.find(source, "GetTagged(MapTags.Anchor)", 1, true) ~= nil).toBe(true)
				expect(string.find(source, 'GetAttribute("Anchor")', 1, true) ~= nil).toBe(true)
			end
			for _, regionId in { "H", "S", "M", "A" } do
				local _, _, tags = buildRegion(Runtime, regionId)
				local have: { [string]: number } = {}
				for _, part in tags[MapTags.Anchor] or {} do
					local id = part:GetAttribute("Anchor")
					have[id] = (have[id] or 0) + 1
				end
				for _, site in Exploration.Sites do
					if site.region == regionId then
						for _, id in { site.id, site.id .. ".entry", site.id .. ".work" } do
							expect(`{id} {have[id]}`).toBe(`{id} 1`)
						end
					end
				end
			end
		end)

		it("quest props on an explored site stay clear of every building and on walkable ground", function()
			local legacy = Sockets.legacyFootprints(Runtime)
			for _, regionId in { "H", "S", "M", "A" } do
				local World, _, tags, authored = buildRegion(Runtime, regionId)
				local others = World.obstacles(regionId, { authored })
				for _, f in if regionId == "H" then legacy else {} do
					table.insert(others, f)
				end
				for _, part in tags[MapTags.Anchor] or {} do
					local site = Exploration.SiteById[part:GetAttribute("Anchor")]
					if site then
						local archive = part:GetAttribute("ArchiveOffset")
						local bounds = World.bounds(site)
						for _, box in World.questEnvelope(site, part.CFrame - Roblox.Vector3.new(0, 0.5, 0), archive) do
							for _, other in others do
								if World.overlaps(box, other) then
									expect(`{site.id} quest props overlap`).toBe("")
								end
							end
							expect(box.minX >= bounds.minX and box.maxX <= bounds.maxX).toBe(true)
							expect(box.minZ >= bounds.minZ and box.maxZ <= bounds.maxZ).toBe(true)
						end
					end
				end
			end
		end)

		it("every quest step on an explored site has its anchor; the NPC derived markers give way", function()
			local explored = 0
			for _, def in Quests047.List do
				for _, step in def.steps do
					if Exploration.SiteById[step.site] then
						explored += 1
					end
				end
			end
			expect(explored > 0).toBe(true)
			-- NPC anchors the batch binds are never derived (no duplicate id)
			local World = loadWorld(Runtime, "ExploreWorld", {})
			local bound: { [string]: any } = {}
			for _, derived in Roster.Anchors do
				bound[derived.base] = Roblox.Vector3.new(0, 0, 0)
			end
			local boundByExplore = 0
			for _, site in Exploration.Sites do
				for _, anchor in World.siteAnchors(site) do
					bound[anchor.id] = anchor.at.Position
					if Roster.Anchors[anchor.id] then
						boundByExplore += 1
					end
				end
			end
			expect(boundByExplore > 0).toBe(true)
			for id in NpcRoster047.derive(bound) do
				local site = string.match(id, "^(GDE%.Site%.%u%.D%d%d%.%d)%.")
				expect(`{id} {site ~= nil and Exploration.SiteById[site] ~= nil}`).toBe(`{id} false`)
			end
		end)

		it("DistrictQuestService lays props out in the anchor's frame (archive offset honoured)", function()
			local source = src("src/server/Services/Map/DistrictQuestService.luau")
			expect(string.find(source, "placed.CFrame.Rotation", 1, true) ~= nil).toBe(true)
			expect(string.find(source, 'GetAttribute("ArchiveOffset")', 1, true) ~= nil).toBe(true)
			expect(string.find(source, "base + Vector3.new", 1, true)).toBeNil()
		end)
	end)

	describe("0.47 D seams | quest rewards credit standing inside their own claim", function()
		local function harness(factionsOn: boolean)
			FeatureFlags._set("ProgressExtras", true)
			FeatureFlags._set("Factions047", factionsOn)
			local env, fakes = Services.engine(Runtime)
			local player = Services.player(47, fakes.Players)
			table.insert(fakes.Players.list, player)
			local data: any = Saves.ByVersion[28]()
			SaveMigrations.run(data)
			data.Quests.Authored = data.Quests.Authored or {}
			data.Gold = 0
			local registry: any = {
				DataService = {
					GetData = function()
						return data
					end,
					OnLoaded = function() end,
				},
			}
			local modules = { Net = Services.net(), FeatureFlags = FeatureFlags }
			registry.ReceiptService = Services.load(Runtime, Server .. "Services/Common/ReceiptService", env, modules)
			registry.ProgressExtrasService =
				Services.load(Runtime, Server .. "Services/Common/ProgressExtrasService", env, modules)
			registry.ReceiptService:Init(registry)
			registry.ProgressExtrasService:Init(registry)
			-- the same grant QuestService wires: gold, XP, then standing (FactionCredit.applyQuest)
			local runtime = Runtime047.new(registry.ReceiptService, {
				holds = function()
					return true
				end,
				grant = function(p: any, _save: any, def: any)
					data.Gold += def.reward.gold
					FactionCredit.applyQuest(registry.ProgressExtrasService, p, def)
				end,
			})
			local function finish(id: string): string
				local def = Quests047.ById[id]
				data.Quests.Authored[id] = Rules.new(player.UserId, def, `i-{id}`, 0)
				for _, step in def.steps do
					data.Quests.Authored[id].matched[step.id] = "done"
					if step.evidence then
						data.Quests.Authored[id].evidence[step.id] = `permit-{step.id}` -- held (holds = true)
					end
				end
				return runtime.turnIn(player, data, id)
			end
			return data, finish
		end
		local function done()
			FeatureFlags._set("ProgressExtras", nil)
			FeatureFlags._set("Factions047", nil)
		end
		local function firstWith(predicate: (any) -> boolean): any
			for _, def in Quests047.List do
				if predicate(def) then
					return def
				end
			end
			error("no quest")
		end
		local function stepWith(def: any, rule: any): boolean
			for _, step in def.steps do
				if rule.kinds[step.kind] or rule.verbs[step.verb] then
					return true
				end
			end
			return false
		end

		it("district +2, finale +5 to the quest region; record work Scholar, route work Explorer", function()
			local data, finish = harness(true)
			local rep = data.Extras.Reputation
			expect(finish("GDE.Quest.H.D01.1")).toBe("committed") -- weigh (identify): regional only
			expect(rep.RegionH).toBe(2)
			expect(rep.Explorer).toBeNil()
			expect(finish("GDE.Quest.H.D01.2")).toBe("committed") -- guide (route): + Explorer
			expect(rep.RegionH).toBe(4)
			expect(rep.Explorer).toBe(Factions.Quest047.Explorer.points)
			local scholarly = firstWith(function(def)
				return def.kind == "District"
					and stepWith(def, Factions.Quest047.Scholar)
					and not stepWith(def, Factions.Quest047.Explorer)
			end)
			local before = rep[`Region{scholarly.region}`] or 0
			expect(finish(scholarly.id)).toBe("committed")
			expect(rep.Scholar).toBe(Factions.Quest047.Scholar.points)
			expect(rep[`Region{scholarly.region}`]).toBe(before + 2)
			local finale = Quests047.ById["GDE.Quest.S.D01.4"]
			expect(finish(finale.id)).toBe("committed")
			expect(rep.RegionS >= 5).toBe(true)
			-- a chronicle is record work: region +5 and Scholar
			local scholar = rep.Scholar
			expect(finish("GDE.Quest.Region.A.1")).toBe("committed")
			expect(rep.RegionA).toBe(5)
			expect(rep.Scholar).toBe(scholar + Factions.Quest047.Scholar.points)
			-- a Path trial is not regional
			local path = firstWith(function(def)
				return def.kind == "Path"
			end)
			local regional = {}
			for key, value in rep do
				regional[key] = value
			end
			expect(finish(path.id)).toBe("committed")
			for _, item in FactionCredit.forQuest(path) do
				expect(string.sub(item.key, 1, 6) ~= "Region").toBe(true)
			end
			-- once per quest: even with the completion record lost, the receipt
			-- stops a second payment (repair path), standing included
			local snapshot = rep.RegionH
			data.Quests.Done["GDE.Quest.H.D01.1"] = nil
			expect(finish("GDE.Quest.H.D01.1")).toBe("duplicate")
			expect(rep.RegionH).toBe(snapshot)
			done()
		end)

		it("every new quest credits something valid; nothing while Factions047 is off", function()
			for _, def in Quests047.List do
				for _, item in FactionCredit.forQuest(def) do
					expect(Factions.LazyKeys[item.key]).toBe(true)
					expect(item.points > 0).toBe(true)
				end
			end
			local data, finish = harness(false)
			expect(finish("GDE.Quest.H.D01.2")).toBe("committed")
			expect(data.Gold).toBe(Quests047.ById["GDE.Quest.H.D01.2"].reward.gold)
			expect(data.Extras.Reputation.RegionH).toBeNil()
			expect(data.Extras.Reputation.Explorer).toBeNil()
			done()
		end)

		it("a refused standing rolls the whole claim back (no gold, no receipt)", function()
			local data, finish = harness(true)
			data.Extras.Reputation = nil -- the owner refuses every credit
			expect(finish("GDE.Quest.H.D01.1")).toBe("rejected")
			expect(data.Gold).toBe(0)
			expect(data.Quests.Done["GDE.Quest.H.D01.1"]).toBeNil()
			expect(data.Receipts[Rules.claimKey("GDE.Quest.H.D01.1")]).toBeNil()
			done()
		end)
	end)

	describe("0.47 D seams | NPC rapport and rumors", function()
		local npc = Roster.ById["GDE.NPC.H.D01.1"]
		local quests = NpcRapport.questIndex(Catalog.Quests, LegacyQuests.ById, Quests047.ById)
		local function noReceipt(_key: string): boolean
			return false
		end

		it("finishing a quest the roster NPC gave makes it trusted", function()
			local data = { Quests = { Done = { ["GDE.Quest.H.D01.1"] = 1 } } }
			local facts = NpcRapport.facts(npc, data, quests, nil, noReceipt, false)
			expect(facts.questsWithNpc).toBe(1)
			expect(NpcRapport.tier(facts)).toBe("trusted")
		end)

		it("regional standing warms the NPC only with Factions047 (Familiar / Trusted)", function()
			local function tierAt(points: number, on: boolean): string
				local data = { Quests = { Done = {} }, Extras = { Reputation = { RegionH = points } } }
				return NpcRapport.tier(NpcRapport.facts(npc, data, quests, nil, noReceipt, false, on))
			end
			expect(tierAt(19, true)).toBe("stranger")
			expect(tierAt(20, true)).toBe("acquainted")
			expect(tierAt(60, true)).toBe("trusted")
			expect(tierAt(60, false)).toBe("stranger")
			-- another region's standing does not count
			local other = { Quests = { Done = {} }, Extras = { Reputation = { RegionS = 120 } } }
			expect(NpcRapport.tier(NpcRapport.facts(npc, other, quests, nil, noReceipt, false, true))).toBe("stranger")
		end)

		it("a rumor whose target is an explored secret points at it, the trail stays its fallback", function()
			local all: { [string]: boolean } = {}
			local withoutExplored: { [string]: boolean } = {}
			for id in Secrets.ById do
				all[id] = true
				if not Exploration.SecretById[id] then
					withoutExplored[id] = true
				end
			end
			local toSecret = 0
			for _, rumor in Roster.Rumors do
				local live = NpcRapport.resolve(rumor.target, { secrets = all, trails = Trails.Trails })
				local unbuilt = NpcRapport.resolve(rumor.target, { secrets = withoutExplored, trails = Trails.Trails })
				expect(unbuilt ~= nil and unbuilt.kind == "trail").toBe(true)
				if Exploration.SecretById[rumor.target] then
					toSecret += 1
					expect(live.kind).toBe("secret")
					expect(live.id).toBe(rumor.target)
					expect(live.trail).toBe(unbuilt.id)
				else
					expect(live.kind).toBe("trail")
				end
			end
			expect(toSecret).toBe(40) -- every rumor target is an explored secret (0.47 E OB-D-01)
			-- NpcService offers an explored secret only where its batch is built
			local npcService = src("src/server/Services/Common/NpcService.luau")
			expect(string.find(npcService, 'isEnabled("Exploration047")', 1, true) ~= nil).toBe(true)
		end)

		it("the secret target is spent by the discovery claim or by its fallback trail", function()
			local target = NpcRapport.resolve(
				"GDE.Secret.H.D01.1",
				{ secrets = { ["GDE.Secret.H.D01.1"] = true }, trails = Trails.Trails }
			)
			local base = { Quests = { Done = {} } }
			expect(NpcRapport.facts(npc, base, quests, target, noReceipt, false).targetDone).toBe(false)
			local claimed = { Quests = { Done = {}, ItemClaims = { ["CLAIM.GDE.Secret.H.D01.1"] = true } } }
			expect(NpcRapport.facts(npc, claimed, quests, target, noReceipt, false).targetDone).toBe(true)
			local trailKey = TreasureHunt.trailReceipt(target.trail)
			expect(NpcRapport.facts(npc, base, quests, target, function(key: string): boolean
				return key == trailKey
			end, false).targetDone).toBe(true)
		end)
	end)

	describe("0.47 D seams | flags", function()
		it("the four D flags stay as merged (version only moves forward)", function()
			expect(Features.Version).toBeAtLeast(26)
			for _, name in { "NpcRoster047", "Quests047", "Exploration047", "Factions047" } do
				expect(Features.Flags[name].default).toBe(false)
				expect(Features.Profiles.Gameplay[name]).toBe(true)
			end
		end)
	end)
end
