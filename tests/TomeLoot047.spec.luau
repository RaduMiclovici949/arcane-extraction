--!strict
-- 0.47 Chapter B part of FA-0.47-01 (dual spell acquisition): where Research
-- tomes drop (Config/LootTables pool "ResearchTome", Util/LootRoll minTier
-- bands) and that the rates keep research the reliable route.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local LootRoll = Runtime.require("ServerScriptService/Server/Util/LootRoll")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Spells = Runtime.require(Shared .. "Config/Spells")
	local Items = Runtime.require(Shared .. "Config/Items")
	local FeatureFlags = Runtime.require(Shared .. "Util/FeatureFlags")

	-- 0.47 H release: the research-tome drops roll with SpellLearning047 (the
	-- FA-0.47-01 learning change) and the Chapter A tomes with Spells047; both
	-- are on in the Gameplay profile, off in Release (tests/Release047H.spec).
	local function withTomeFlags(fn: () -> ())
		FeatureFlags._set("SpellLearning047", true)
		FeatureFlags._set("Spells047", true)
		local ok, problem = pcall(fn)
		FeatureFlags._set("SpellLearning047", nil)
		FeatureFlags._set("Spells047", nil)
		if not ok then
			error(problem, 0)
		end
	end

	-- secure, high-risk sources allowed to give the next tier
	local RISKY =
		{ Safe = true, VaultSafe = true, ChiefStrongbox = true, BuriedTreasure = true, SmugglersLockbox = true }

	-- every (container, region tier) -> ResearchTome candidates
	local function reach(): { [number]: { [string]: { string } } }
		local out: { [number]: { [string]: { string } } } = {}
		for regionTier = 1, 4 do
			out[regionTier] = {}
			for containerType, base in LootTables.Containers do
				local container = LootRoll.forRegion(base, regionTier)
				for _, extra in container.extras or {} do
					if extra.pool == "ResearchTome" then
						out[regionTier][containerType] =
							LootRoll.poolCandidates("ResearchTome", extra.minTier or 1, extra.maxTier or 4)
					end
				end
			end
		end
		return out
	end

	describe("FA-0.47-01 | Research tome loot sources (Chapter B)", function()
		it("every Research spell's tome has at least one live loot source", function()
			local found: { [string]: boolean } = {}
			for _, byContainer in reach() do
				for _, list in byContainer do
					for _, templateId in list do
						found[templateId] = true
					end
				end
			end
			for id, spell in Spells do
				if spell.source == "Research" then
					expect(`{id} {found[`Spell_{id}`] == true}`).toBe(`{id} true`)
				end
			end
		end)
		it(
			"regional identity: a region's scholarly sources give its own tier; only risky sources give the next",
			function()
				for regionTier, byContainer in reach() do
					for containerType, list in byContainer do
						for _, templateId in list do
							local tier = Items[templateId].tier
							if RISKY[containerType] then
								expect(`{containerType}@{regionTier} {tier}`).toBe(
									`{containerType}@{regionTier} {math.min(4, regionTier + 1)}`
								)
							else
								expect(`{containerType}@{regionTier} {tier}`).toBe(
									`{containerType}@{regionTier} {regionTier}`
								)
							end
						end
					end
				end
			end
		)
		it("loot-exclusive and shop tomes never enter the Research pool", function()
			for _, templateId in LootRoll.poolCandidates("ResearchTome", 1, 4) do
				expect(Spells[Items[templateId].spellId].source).toBe("Research")
			end
		end)
		-- tier 1 has a single, cheap Research spell (Hollowmere scholarly sources
		-- give that one); the per-spell cap matters where research is an investment
		it("rates stay low: <= 6 % per search, and any single tier 2+ spell < 0.5 % per search", function()
			for regionTier, byContainer in reach() do
				for containerType, list in byContainer do
					local chance = 0
					for _, extra in LootTables.Containers[containerType].extras do
						if extra.pool == "ResearchTome" then
							chance = extra.chance
						end
					end
					expect(chance <= 0.06).toBe(true)
					local tier = Items[list[1]].tier
					expect(`{containerType}@{regionTier} {tier == 1 or chance / #list < 0.005}`).toBe(
						`{containerType}@{regionTier} true`
					)
				end
			end
		end)
		it("a seeded run of 4000 Silverport lectern searches gives only tier 2 Research tomes at about 4 %", function()
			withTomeFlags(function()
				local rng = Runtime.Random.new(4701)
				local tomes = 0
				for _ = 1, 4000 do
					for _, templateId in LootRoll.roll("Lectern", rng, 0, 0, nil, 2) do
						local template = Items[templateId]
						if template.dropPool == "ResearchTome" then
							tomes += 1
							expect(template.tier).toBe(2)
						end
					end
				end
				expect(tomes > 4000 * 0.025 and tomes < 4000 * 0.055).toBe(true)
			end)
		end)
	end)
end
