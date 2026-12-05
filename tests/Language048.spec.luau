--!strict
-- 0.48 player-experience reassessment (Language lane): during normal play a
-- player never sees an implementation identifier (docs/audits/0.48/
-- UI_ARCHITECTURE.md §1.5). Three guards:
--   (a) no Config/Strings value carries an id-shaped token (dotted ids,
--       template prefixes, raw stat keys, product SKUs, contract ids);
--   (b) the display helpers (DisplayNames, ContractText, StatNames) turn
--       EVERY config entry (items, spells, quests, contracts, NPCs, products,
--       regions, districts, factions) into words, never the id;
--   (c) client source builds no label text from obvious raw id fields.

local fs = require("@lune/fs")

local function luauFiles(dir: string, out: { string })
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

-- (c) Known leaks in files owned by another lane (lead / guidance), each
-- with the helper call that fixes it; remove the entry with the fix.
-- "path|matched text" = true.
local CLIENT_ALLOWLIST: { [string]: string } = {}

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local DisplayNames = Runtime.require(Shared .. "Util/DisplayNames")
	local ContractText = Runtime.require(Shared .. "Util/ContractText")
	local StatNames = Runtime.require(Shared .. "Util/StatNames")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Spells = Runtime.require(Shared .. "Config/Spells")
	local Quests = Runtime.require(Shared .. "Config/Quests")
	local Quests047 = Runtime.require(Shared .. "Config/Quests047")
	local Contracts = Runtime.require(Shared .. "Config/Contracts")
	local Products = Runtime.require(Shared .. "Config/Products")
	local Regions = Runtime.require(Shared .. "Config/Regions")
	local Factions = Runtime.require(Shared .. "Config/Factions")
	local GearStats = Runtime.require(Shared .. "Config/GearStats")
	local Exploration047 = Runtime.require(Shared .. "Config/Exploration047")
	local Roster = Runtime.require("ServerScriptService/Server/Config/NpcRoster047")

	-- A readable name: not the id (when the id is id-shaped), and no dotted
	-- id, underscore, or camelCase word in it. Authored proper names that
	-- read as words but contain a capital mid-word are listed here.
	local NAME_ALLOW: { [string]: true } = {}
	local function readable(text: any, id: string): string?
		if typeof(text) ~= "string" or text == "" then
			return "empty"
		end
		if DisplayNames.isIdShaped(id) and string.find(text, id, 1, true) then
			return "contains the id"
		end
		if NAME_ALLOW[text] then
			return nil
		end
		if string.find(text, "%a%.%a") or string.find(text, "_") or string.find(text, "%l%u") then
			return "id-shaped"
		end
		return nil
	end
	local function check(problems: { string }, label: string, text: any, id: string)
		local why = readable(text, id)
		if why then
			table.insert(problems, `{label} {id} -> {tostring(text)} ({why})`)
		end
	end

	describe("0.48 Language | (a) no id in Config/Strings", function()
		it("no value carries a dotted id, a template prefix, a stat key, a SKU or a contract id", function()
			-- raw tokens that must never be shown: camelCase stat keys, SKUs and
			-- contract template ids
			local raw: { [string]: true } = {}
			for key in GearStats.Rules do
				if typeof(key) == "string" and string.find(key, "%l%u") then
					raw[key] = true
				end
			end
			for _, product in Products.List do
				if DisplayNames.isIdShaped(product.sku) then
					raw[product.sku] = true
				end
			end
			for _, template in Contracts.List do
				raw[template.id] = true
			end
			local offenders = {}
			for key, value in Strings.en do
				local stripped = string.gsub(value, "{[^}]*}", "")
				if
					string.find(stripped, "%u%a*%.%u%a*%.%d+")
					or string.find(stripped, "GDE%.%u")
					or string.find(stripped, "%f[%w]%u%a+_%u")
				then
					table.insert(offenders, `{key}: {value}`)
					continue
				end
				for word in string.gmatch(stripped, "[%w%.]+") do
					word = string.gsub(word, "%.$", "")
					if raw[word] then
						table.insert(offenders, `{key}: {value} ({word})`)
						break
					end
				end
			end
			table.sort(offenders)
			expect(table.concat(offenders, "\n")).toBe("")
		end)
	end)

	describe("0.48 Language | (b) every config entry has a readable name", function()
		it("items and spells", function()
			local problems, count = {}, 0
			for id in Items do
				count += 1
				check(problems, "item", DisplayNames.item(id), id)
			end
			for id in Spells do
				count += 1
				check(problems, "spell", DisplayNames.spell(id), id)
			end
			expect(table.concat(problems, "\n")).toBe("")
			expect(count > 500).toBe(true)
		end)

		it("quests (Config/Quests, Config/Quests047) and their givers", function()
			local problems = {}
			for _, quest in Quests.List do
				check(problems, "quest", DisplayNames.quest(quest.id), quest.id)
				check(problems, "npc", DisplayNames.npc(quest.giver), quest.giver)
			end
			for _, quest in Quests047.List do
				check(problems, "quest", DisplayNames.quest(quest.id), quest.id)
				check(problems, "npc", DisplayNames.npc(quest.giver), quest.giver)
			end
			-- regional chronicle stories referenced by collections / furniture
			for _, region in Regions.List do
				for n = 1, 4 do
					local id = `GDE.Quest.Region.{region.id}.{n}`
					check(problems, "chronicle", DisplayNames.quest(id), id)
				end
			end
			expect(table.concat(problems, "\n")).toBe("")
		end)

		it("every contract: title, objective, reward and difficulty read as words", function()
			local problems = {}
			for _, template in Contracts.List do
				expect(typeof(template.title)).toBe("string")
				check(problems, "contract", DisplayNames.contract(template.id), template.id)
				check(problems, "title", ContractText.title(template), template.id)
				check(problems, "title(id)", ContractText.title(template.id), template.id)
				check(problems, "objective", ContractText.objective(template), template.id)
				check(problems, "reward", ContractText.reward(template), template.id)
				check(problems, "difficulty", ContractText.difficulty(template), template.id)
				-- an old save whose active entry stored the id as its title
				check(
					problems,
					"active",
					ContractText.progress({ Template = template.id, Title = template.id, Progress = 1 }),
					template.id
				)
			end
			expect(table.concat(problems, "\n")).toBe("")
			local w60 = Contracts.ById["W.Kills.60"]
			expect(ContractText.objective(w60)).toBe("Defeat 60 enemies on expeditions")
			expect(ContractText.reward(w60)).toBe("600 gold · 400 XP")
			expect(ContractText.difficulty(w60)).toBe("Apprentice")
			expect(ContractText.objective("D.ExtractRuns.1")).toBe("Extract from an expedition")
			-- an authored contract quest offer keeps its own title
			expect(ContractText.title({ id = "CONTRACT.029", title = "Night patrol" })).toBe("Night patrol")
			expect(ContractText.title({ id = "CONTRACT.029", title = "CONTRACT.029" })).toBe("Contract 29")
		end)

		it("the NPC roster, products, regions, districts and factions", function()
			local problems = {}
			for _, npc in Roster.Npcs do
				check(problems, "npc", DisplayNames.npc(npc.id, npc.name), npc.id)
				check(problems, "npc", DisplayNames.npc(npc.id), npc.id)
			end
			for _, product in Products.List do
				expect(DisplayNames.hasProduct(product.sku)).toBe(true)
				check(problems, "product", DisplayNames.product(product.sku), product.sku)
			end
			for _, region in Regions.List do
				check(problems, "region", DisplayNames.region(region.id), region.id)
				if region.mapId then
					check(problems, "region", DisplayNames.region(region.mapId), region.mapId)
				end
			end
			for _, district in Exploration047.Districts do
				check(problems, "district", DisplayNames.district(district), district)
				local pool = `GDE.Pool.{district}.Work`
				check(problems, "district", DisplayNames.district(pool), pool)
			end
			for _, quarter in { "NorthWest", "NorthEast", "SouthWest", "SouthEast" } do
				check(problems, "quarter", DisplayNames.district(quarter), quarter)
			end
			for _, faction in Factions.List do
				check(problems, "faction", DisplayNames.faction(faction.id), faction.id)
			end
			for _, faction in Factions.List047 or {} do
				check(problems, "faction", DisplayNames.faction(faction.id), faction.id)
			end
			expect(table.concat(problems, "\n")).toBe("")
			expect(DisplayNames.district("H.D01")).toBe("Hollowmere, district 1")
			expect(DisplayNames.product("LineageRare")).toBe("Chosen Rare lineage")
		end)

		it("stat keys read through StatNames", function()
			local problems = {}
			for key in GearStats.Rules do
				if typeof(key) == "string" then
					check(problems, "stat", StatNames.label(key), key)
				end
			end
			expect(table.concat(problems, "\n")).toBe("")
		end)

		it("unknown ids fall back to words or a plain noun, never the id", function()
			local cases: { { any } } = {
				{ DisplayNames.item, "Spell_NotARealSpell" },
				{ DisplayNames.item, "GDE.Item.0999" },
				{ DisplayNames.spell, "NoSuchSpell" },
				{ DisplayNames.quest, "GDE.Quest.H.D01.9" },
				{ DisplayNames.contract, "W.Kills.999" },
				{ DisplayNames.npc, "GDE.NPC.H.D09.4" },
				{ DisplayNames.region, "Map9" },
				{ DisplayNames.district, "Z.Q12" },
				{ DisplayNames.product, "MysteryBoxXL" },
				{ DisplayNames.faction, "NoFaction" },
			}
			local problems = {}
			for _, case in cases do
				check(problems, "fallback", case[1](case[2]), case[2])
			end
			expect(table.concat(problems, "\n")).toBe("")
			expect(DisplayNames.words("W.ExtractItems.20")).toBe("Extract items 20")
			expect(DisplayNames.words("GDE.Quest.H.D01.3")).toBe("")
		end)

		it("purchase messages: a product name and exactly one closing full stop", function()
			local Text = Runtime.require(Shared .. "Util/Text")
			local why = "Choose what your pending lineage replaces first."
			local message = Text.format(
				"Language.Purchase.CantBuy",
				{ product = DisplayNames.product("LineageRare"), why = DisplayNames.reason(why) }
			)
			expect(message).toBe("Can't buy Chosen Rare lineage: Choose what your pending lineage replaces first.")
			expect(string.find(message, "..", 1, true)).toBeNil()
			local source = fs.readFile("src/server/Services/Common/PurchaseService.luau")
			expect(string.find(source, "{sku}", 1, true)).toBeNil()
		end)
	end)

	describe("0.48 Language | (c) client labels are not built from raw ids", function()
		it("no Text.format value or interpolated label uses a raw id field", function()
			local offenders = {}
			-- raw id fields as Text.format values ("{ sku = product.sku }")
			local valuePatterns = {
				"(%w+ = [%w_]+%.sku)%f[^%w_]",
				"(%w+ = [%w_]+%.sourceId)%f[^%w_]",
				"(%w+ = [%w_]+%.Template)%f[^%w_]",
				"(%w+ = templateId)%f[^%w_]",
				"(%w+ = [%w_]+%.MapId)%f[^%w_]",
				"(%w+ = [%w_]+%.templateId)%f[^%w_]",
				"(id = id)%f[^%w_]",
			}
			-- raw id fields interpolated into backtick label text
			local labelPatterns = {
				"`[^`\n]-({[%w_]+%.sku})",
				"`[^`\n]-({[%w_]+%.Template})",
				"`[^`\n]-({[%w_]+%.sourceId})",
				"`[^`\n]-({templateId})",
				"`[^`\n]-({[%w_]+%.MapId})",
				"`[^`\n]-({[%w_]+%.templateId})",
				"`[^`\n]-({sku})",
			}
			local function flag(path: string, match: string)
				if not CLIENT_ALLOWLIST[`{path}|{match}`] then
					table.insert(offenders, `{path}: {match}`)
				end
			end
			for _, path in luauFiles("src/client", {}) do
				local source = fs.readFile(path)
				for values in string.gmatch(source, 'Text%.format%(%s*"[%w%.]+",%s*(%b{})') do
					for _, pattern in valuePatterns do
						for match in string.gmatch(values, pattern) do
							flag(path, match)
						end
					end
				end
				for _, pattern in labelPatterns do
					for match in string.gmatch(source, pattern) do
						flag(path, match)
					end
				end
			end
			table.sort(offenders)
			expect(table.concat(offenders, "\n")).toBe("")
		end)

		it("server Notify / snapshot text names products, trials and contracts, never their ids", function()
			local offenders = {}
			for _, path in luauFiles("src/server", {}) do
				local source = fs.readFile(path)
				for _, pattern in
					{
						"FireClient%([^\n]-`[^`\n]-{sku}",
						"FireClient%([^\n]-`[^`\n]-{[%w_%.]+%.kind}",
						"title = template%.title or template%.id",
						"value = template%.title or template%.id",
					}
				do
					if string.find(source, pattern) then
						table.insert(offenders, `{path}: {pattern}`)
					end
				end
			end
			expect(table.concat(offenders, "\n")).toBe("")
		end)
	end)
end
