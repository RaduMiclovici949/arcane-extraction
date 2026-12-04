--!strict
-- 0.47 E closure (docs/audits/0.47/E/SPECIAL_LOOT.md, "Closure 2"):
--   OB-E-24 the seven unidentified relics without a source get their bible
--           puzzle_cache path: the concealed find at the counted socket of
--           their authored site after the trigger secret is solved, once per
--           account, spawned unidentified (Services/Map/PuzzleCacheService)
--   OB-E-25 a secret item still lying as an owner-reserved drop when its
--           owner LEAVES is marked owed in the final save (the 90 s release
--           has no profile), and can be found again on a later run
--   OB-E-23 Config/AcquisitionSources: no stale pending row for a live source

local fs = require("@lune/fs")
local Services = require("./lib/Services")
local Sockets = require("./lib/Sockets")

return function(Runtime, Test)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Items = Runtime.require(Shared .. "Config/Items")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Unidentified = Runtime.require(Shared .. "Config/Unidentified047")
	local Special = Runtime.require(Shared .. "Config/SpecialLoot047")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local Sources = Runtime.require(Shared .. "Config/AcquisitionSources")
	local SiteCounters = Runtime.require(Shared .. "Config/SiteCounters047")
	local Gathering047 = Runtime.require(Shared .. "Config/Gathering047")
	local Restoration047 = Runtime.require(Shared .. "Config/Restoration047")
	-- 0.47 G commissions (OB-F-50): a commission source's trigger quest grants it
	local Quests047 = Runtime.require(Shared .. "Config/Quests047")
	local CommissionSources = Runtime.require("ServerScriptService/Server/Util/CommissionSources")
	local ExploreRules = Runtime.require(Shared .. "Util/ExploreRules")
	local SecretCustody = Runtime.require("ServerScriptService/Server/Util/SecretCustody")
	local SpecialLoot = Runtime.require("ServerScriptService/Server/Util/SpecialLoot047")
	local ReceiptLedger = Runtime.require("ServerScriptService/Server/Util/ReceiptLedger")

	local MIRROR = "GDE.Item.TheMirroroftheAbsentCourt"
	local SEAL = "GDE.Item.TheUnbrokenTownSeal"
	local PORTRAIT = "GDE.Item.PortraitoftheEmptyChair"
	local allOn = {
		isEnabled = function()
			return true
		end,
	}

	local sourceOf: { [string]: any } = {}
	for _, source in Sources.Sources do
		sourceOf[source.item] = source
	end
	local siteSockets: { [string]: { [string]: boolean } } = {}
	for _, site in Exploration.Sites do
		local set: { [string]: boolean } = {}
		for _, socket in site.sockets do
			set[socket.id] = true
		end
		siteSockets[site.id] = set
	end

	describe("0.47 E closure | OB-E-24 every unidentified relic has its authored source", function()
		it("the seven puzzle caches are the bible puzzle_cache rows, at a live socket of their site", function()
			local puzzles = 0
			for _, id in Unidentified.Ids do
				local row = Special.ById[id]
				expect(`{id} live {row ~= nil}`).toBe(`{id} live true`)
				local template = Items[id]
				expect(`{id} pending {template.sourcePending == true}`).toBe(`{id} pending false`)
				expect(Grimoire.ChapterOf[id]).toBe("Artifacts")
				if id == MIRROR then
					expect(row.path).toBe("Cache") -- its rare roll (probability 8e-05) after A.D04.1
					continue
				end
				puzzles += 1
				local source = sourceOf[id]
				expect(row.path).toBe("PuzzleCache")
				expect(row.acquisition).toBe(source.id)
				expect(row.source).toBe(source.socket)
				expect(row.requires).toBe(source.trigger)
				expect(source.chance).toBe(1) -- deterministic: once per character, no retry roll
				expect(source.status).toBe("bound")
				expect(Exploration.SecretById[row.requires] ~= nil).toBe(true)
				local entry = SpecialLoot.puzzleCache(row.container or row.source)
				expect(entry ~= nil and entry.id == id).toBe(true)
				if row.container then
					-- a retained legacy container stands in for the planning socket
					-- (B02 SOCKETS.csv MAPPED_SEMANTIC): the Manor Vault safe
					expect(SpecialLoot.puzzleCache(row.source)).toBeNil()
				else
					expect(`{id} {siteSockets[source.site][row.source] == true}`).toBe(`{id} true`)
				end
			end
			expect(puzzles).toBe(7)
			-- the Portrait's container is the live legacy safe of the retained Manor Vault
			local site = Exploration.SiteById["GDE.Site.H.D10.6"]
			expect(site.host).toBe("Manor Vault")
			local found = false
			for _, socket in (Sockets.enumerate(Runtime)) do
				if socket.id == Special.ById[PORTRAIT].container then
					found = socket.origin == "legacy" and socket.building == "Manor Vault"
				end
			end
			expect(found).toBe(true)
		end)

		it(
			"each one spawns unidentified (flags on); LootService asks the puzzle cache after its access rules",
			function()
				local flags = { Unidentified047 = true, RareProvenance = true }
				local Inventory = Services.load(
					Runtime,
					"ServerScriptService/Server/Services/Common/InventoryService",
					Services.engine(Runtime),
					{
						Net = Services.net(),
						FeatureFlags = {
							isEnabled = function(name: string)
								return (flags :: any)[name] == true
							end,
						},
					}
				)
				Inventory:Init({ DataService = { GetData = function() end } })
				for _, id in Unidentified.Ids do
					expect(`{id} {Inventory:CreateLoot(id).u}`).toBe(`{id} true`)
				end
				local source = fs.readFile("src/server/Services/Map/LootService.luau")
				local call = string.find(source, "PuzzleCacheService:Search(player, socketId)", 1, true)
				local gate = string.find(source, "BreakInService:IsOpen(building) then", 1, true)
				expect(call ~= nil and gate ~= nil and call > gate).toBe(true)
				for _, key in { "PuzzleCache.Opened", "PuzzleCache.Recovered", "PuzzleCache.BagFull" } do
					expect(`{key} {Strings.en[key] ~= nil}`).toBe(`{key} true`)
				end
			end
		)
	end)

	-- A real PuzzleCacheService over a fake inventory / receipts / drops.
	local function harness(data: any)
		local net = Services.net()
		local room = { slots = 10, drop = true }
		local made, drops = 0, {}
		local function holds(_, _player, id)
			for _, place in { data.Stash, data.Run.Carried } do
				for _, item in place do
					if item.id == id then
						return true
					end
				end
			end
			return false
		end
		local inventory = {
			GetFreeBagSlots = function()
				return room.slots
			end,
			CreateIntoBag = function(_, _player, id)
				made += 1
				local item = { uid = `u{made}`, id = id, u = true }
				table.insert(data.Run.Carried, item)
				return item
			end,
			HoldsTemplate = holds,
		}
		local reserved = {
			CanDrop = function()
				return room.drop
			end,
			Holds = function(_, _player, id)
				return table.find(drops, id) ~= nil
			end,
			Drop = function(_, _player, id)
				table.insert(drops, id)
				return true
			end,
		}
		local receipts = {
			Claim = function(_, _player, key, kind, apply)
				if ReceiptLedger.has(data.Receipts, key) then
					return "duplicate"
				end
				apply(data)
				ReceiptLedger.record(data.Receipts, key, kind, 1)
				return "committed"
			end,
		}
		local Puzzle = Services.load(
			Runtime,
			"ServerScriptService/Server/Services/Map/PuzzleCacheService",
			Services.engine(Runtime),
			{ Net = net, FeatureFlags = allOn }
		)
		Puzzle:Init({
			DataService = {
				GetData = function()
					return data
				end,
			},
			ReceiptService = receipts,
			InventoryService = inventory,
			ReservedDropService = reserved,
		})
		return Puzzle, room, function()
			return made
		end, drops, net
	end

	local function newData(runId: string): any
		return { Receipts = {}, Quests = { ItemClaims = {} }, Stash = {}, Run = { Id = runId, Carried = {} } }
	end

	local function solve(data: any, secretId: string)
		data.Quests.ItemClaims[ExploreRules.claimKey(secretId)] = true
	end

	describe("0.47 E closure | OB-E-24 the concealed find (real PuzzleCacheService)", function()
		local player = Services.player(7, nil)
		local seal = SpecialLoot.puzzleCache("GDE.Socket.H.D02.06")

		it("hidden until the secret is solved; then once per account, found again once per loss", function()
			local data = newData("run-1")
			local Puzzle, _, made = harness(data)
			expect(Puzzle:Search(player, "GDE.Socket.H.D02.06")).toBeNil() -- unsolved: an ordinary vault
			expect(Puzzle:Search(player, "GDE.Socket.H.D02.12")).toBeNil() -- another socket of the site
			solve(data, seal.requires)
			local found = Puzzle:Search(player, "GDE.Socket.H.D02.06")
			expect(found ~= nil and #found == 1 and found[1].id == SEAL and found[1].u == true).toBe(true)
			expect(made()).toBe(1)
			local key = SecretCustody.puzzleReceipt(seal)
			expect(key).toBe(`acq:{seal.acquisition}`)
			expect(data.Receipts[key] ~= nil).toBe(true)
			expect(data.Quests.ItemClaims[SecretCustody.puzzleClaimKey(seal)]).toBe(true)
			-- held: nothing more, ever, while it is held
			expect(Puzzle:Search(player, "GDE.Socket.H.D02.06")).toBeNil()
			-- died with it before extracting (the settlement marks the loss)
			data.Run.Carried = {}
			local marked = SecretCustody.markLost(data, { SEAL }, function()
				return false
			end)
			expect(#marked).toBe(1)
			expect(#(Puzzle:Search(player, "GDE.Socket.H.D02.06") or {})).toBe(1)
			expect(made()).toBe(2)
			expect(SecretCustody.isOwed(data, SEAL)).toBe(false)
			expect(data.Receipts[SecretCustody.reclaimKey(seal.socket, "run-1")] ~= nil).toBe(true)
			-- lost again in the same run: one recovery per socket per run
			data.Run.Carried = {}
			SecretCustody.markLost(data, { SEAL }, function()
				return false
			end)
			expect(Puzzle:Search(player, "GDE.Socket.H.D02.06")).toBeNil()
			data.Run = { Id = "run-2", Carried = {} }
			expect(#(Puzzle:Search(player, "GDE.Socket.H.D02.06") or {})).toBe(1)
			expect(made()).toBe(3)
			-- extracted, then sold: not a loss, nothing owed, nothing more
			data.Run = { Id = "run-3", Carried = {} }
			expect(Puzzle:Search(player, "GDE.Socket.H.D02.06")).toBeNil()
			expect(made()).toBe(3)
		end)

		it("the receipt-pruned case still holds once per account (durable claim)", function()
			local data = newData("run-1")
			local Puzzle, _, made = harness(data)
			solve(data, seal.requires)
			data.Quests.ItemClaims[SecretCustody.puzzleClaimKey(seal)] = true -- claimed long ago
			data.Run.Carried = {}
			expect(Puzzle:Search(player, "GDE.Socket.H.D02.06")).toBeNil()
			expect(made()).toBe(0)
		end)

		it("the Portrait is found only in the live Manor Vault safe", function()
			local data = newData("run-1")
			local Puzzle, _, made = harness(data)
			local entry = SpecialLoot.puzzleCache(Special.ById[PORTRAIT].container)
			solve(data, entry.requires)
			expect(Puzzle:Search(player, entry.socket)).toBeNil() -- the planning id is no container
			local found = Puzzle:Search(player, entry.container)
			expect(found ~= nil and found[1].id == PORTRAIT).toBe(true)
			expect(made()).toBe(1)
		end)

		it("bag full: an owner-reserved drop; neither bag nor drop: nothing is committed", function()
			local data = newData("run-1")
			local Puzzle, room, made, drops, net = harness(data)
			solve(data, seal.requires)
			room.slots, room.drop = 0, false
			expect(Puzzle:Search(player, "GDE.Socket.H.D02.06")).toBeNil()
			expect(next(data.Receipts)).toBeNil()
			local told = false
			for _, sent in net.sent do
				told = told or (sent.remote == "Notify" and sent.args[1] == Strings.en["PuzzleCache.BagFull"])
			end
			expect(told).toBe(true)
			room.drop = true
			expect(Puzzle:Search(player, "GDE.Socket.H.D02.06")).toBeNil() -- not in the bag: on the ground
			expect(made()).toBe(0)
			expect(drops[1]).toBe(SEAL)
			expect(data.Quests.ItemClaims[SecretCustody.puzzleClaimKey(seal)]).toBe(true)
			-- lying on the ground counts as held: nothing more
			room.slots = 10
			expect(Puzzle:Search(player, "GDE.Socket.H.D02.06")).toBeNil()
		end)
	end)

	describe("0.47 E closure | OB-E-25 a drop released after its owner left keeps its mark", function()
		local function custody(data: any, lying: { string })
			local releasing: any, changed: any = nil, nil
			local inventory = {
				HoldsTemplate = function(_, _player, id)
					for _, place in { data.Stash, data.Run.Carried } do
						for _, item in place do
							if item.id == id then
								return true
							end
						end
					end
					return false
				end,
				OnChanged = function(_, callback)
					changed = callback
				end,
			}
			local Custody = Services.load(
				Runtime,
				"ServerScriptService/Server/Services/Common/SecretCustodyService",
				Services.engine(Runtime),
				{}
			)
			Custody:Init({
				DataService = {
					GetData = function()
						return data
					end,
					OnReleasing = function(_, callback)
						releasing = callback
					end,
				},
				InventoryService = inventory,
				RaidService = { OnSettle = function() end },
				ReservedDropService = {
					OnReleased = function() end,
					Holds = function(_, _player, id)
						return table.find(lying, id) ~= nil
					end,
					LyingFor = function()
						return lying
					end,
				},
			})
			Custody:Start()
			return releasing, changed
		end

		it("marked in the final save; the next load can find it again; holding it again clears it", function()
			local player = Services.player(7, nil)
			local data = newData("run-1")
			local secret = Exploration.SecretById["GDE.Secret.H.D01.1"]
			local seal = SpecialLoot.puzzleCache("GDE.Socket.H.D02.06")
			local canal = SpecialLoot.puzzleCache("GDE.Socket.S.D02.06")
			solve(data, secret.id)
			solve(data, seal.requires)
			solve(data, canal.requires)
			data.Quests.ItemClaims[SecretCustody.puzzleClaimKey(seal)] = true
			table.insert(data.Stash, { uid = "s1", id = "GDE.Flex.0141" }) -- a copy is held: not lost
			local lying = { "GDE.Flex.0021", "GDE.Flex.0141", SEAL, canal.id }
			local releasing = custody(data, lying)
			expect(releasing ~= nil).toBe(true)
			releasing(player, data) -- the owner leaves; the drops still lie there
			expect(SecretCustody.isOwed(data, "GDE.Flex.0021")).toBe(true)
			expect(SecretCustody.isOwed(data, SEAL)).toBe(true)
			expect(SecretCustody.isOwed(data, "GDE.Flex.0141")).toBe(false)
			expect(SecretCustody.isOwed(data, canal.id)).toBe(false) -- never claimed: nothing to owe

			-- next load, another server, a new run: the secret and the cache give them back
			data.Run = { Id = "run-2", Carried = {} }
			local none = function()
				return false
			end
			local again = SecretCustody.reclaimable(data, secret.id, none)
			expect(table.find(again, "GDE.Flex.0021") ~= nil).toBe(true)
			local Puzzle = harness(data)
			local found = Puzzle:Search(player, "GDE.Socket.H.D02.06")
			expect(found ~= nil and found[1].id == SEAL).toBe(true)
			expect(SecretCustody.isOwed(data, SEAL)).toBe(false)
		end)

		it("the owner came back within the grace and picked it up: the mark is cleared", function()
			local player = Services.player(8, nil)
			local data = newData("run-1")
			solve(data, "GDE.Secret.H.D01.1")
			local releasing, changed = custody(data, { "GDE.Flex.0021" })
			releasing(player, data)
			expect(SecretCustody.isOwed(data, "GDE.Flex.0021")).toBe(true)
			table.insert(data.Run.Carried, { uid = "d1", id = "GDE.Flex.0021" })
			changed(player)
			expect(SecretCustody.isOwed(data, "GDE.Flex.0021")).toBe(false)
		end)
	end)

	describe("0.47 E closure | OB-E-23 AcquisitionSources reflects the live sources", function()
		it("a source is bound exactly when a runtime path grants its item from it", function()
			for _, source in Sources.Sources do
				local row = Special.ById[source.item]
				local live = false
				if row and (row.path == "PuzzleCache" or row.path == "Cache") then
					live = row.source == source.socket and (row.requires == nil or row.requires == source.trigger)
				elseif row then
					live = row.source == source.trigger
				end
				local counter = SiteCounters.ByItem[source.item]
				live = live or (counter ~= nil and counter.source == source.id)
				-- 0.47 F professions: a work source / a restoration cache overlay grants it
				local work = Gathering047.WorkById[source.trigger]
				live = live or (work ~= nil and work.source == source.id and work.item == source.item)
				local cache = source.socket and Restoration047.CacheBySocket[source.socket]
				live = live or (cache ~= nil and cache.source == source.id and cache.item == source.item)
				-- 0.47 G commissions: the authored trigger quest exists and CommissionSourceService grants it
				local grant = CommissionSources.BySource[source.id]
				live = live
					or (
						source.family == "Commission"
						and Quests047.ById[source.trigger] ~= nil
						and grant ~= nil
						and grant.item == source.item
						and grant.quest == source.trigger
					)
				expect(`{source.id} {source.status}`).toBe(`{source.id} {if live then "bound" else "pending"}`)
			end
		end)
	end)
end
