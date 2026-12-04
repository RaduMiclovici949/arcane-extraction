--!strict
-- 0.47 H (OB-H-02, FA-0.47-06): the final cross-system reconciliation of boss
-- rewards. Pure over the REAL runtime config (loaded through tests/lib/Runtime):
-- every boss reward (signature pool entries, Witness Seal, challenge title,
-- jackpot collectible) with every place in the game's config that names it,
-- classified by role. Used by tools/audit/h047.luau (writes
-- docs/audits/0.47/H/BOSS_RECONCILIATION.md) and tests/Obligations047H.spec.
--
-- A reference is one of the ROLES below; anything else is a finding (a second
-- source, an orphan, a consumer of another boss's material ...). `findings`
-- lists every broken invariant; the spec requires none.

local Reconcile = {}

export type Ref = { module: string, path: string, role: string }
export type Reward = {
	boss: string,
	item: string,
	kind: string, -- Items template kind ("Echo" = the jackpot collectible, no template row needed)
	part: string, -- Focus | Wardcoat | Core | Plate | Diorama | Trophy | Emblem | Echo | Seal
	weight: number?,
	challengeOnly: boolean,
	refs: { Ref },
	sources: { string }, -- how it is obtained
	uses: { string }, -- what consumes / reads it
}
export type Boss = {
	id: string,
	key: string,
	name: string,
	tier: number,
	region: string,
	title: string?,
	seal: string,
	rewards: { Reward },
}
export type Report = { bosses: { Boss }, findings: { string }, scanned: { string } }

-- Config modules (ReplicatedStorage/Shared/Config/<name>) scanned for references.
-- Items / Strings / Layouts are not reward paths (templates, text, geometry);
-- Crafting merges Recipes047F (scanned once, at its source).
Reconcile.Scan = {
	"AcquisitionSources",
	"Achievements",
	"BossGear047",
	"BossMaterials047",
	"BossPools",
	"BossSignaturePools",
	"Bosses047",
	"Caravans047",
	"Collections047",
	"Contracts",
	"Cosmetics",
	"CraftedGear047F",
	"DeepExpeditions",
	"DistrictPoolItems",
	"Encounters",
	"Endgame047",
	"Events",
	"Events047",
	"Furniture047",
	"GearProjects",
	"Grimoire",
	"Jackpots",
	"LootTables",
	"MaterialSinks047",
	"Mastery047",
	"QuestCrafts047",
	"Quests",
	"Quests047",
	"Recipes047F",
	"Research",
	"Research047",
	"Restoration047",
	"SchoolStudy",
	"Secrets",
	"Sets",
	"Shops",
	"SpecialLoot047",
	"Trials",
	"Unidentified047",
}

local function walk(value: any, path: string, visit: (string, string) -> (), seen: { [any]: boolean })
	if type(value) ~= "table" or seen[value] then
		return
	end
	seen[value] = true
	for k, v in value do
		local here = if type(k) == "string" then `{path}.{k}` else `{path}[{tostring(k)}]`
		if type(k) == "string" then
			visit(k, here)
		end
		if type(v) == "string" then
			visit(v, here)
		elseif type(v) == "table" then
			walk(v, here, visit, seen)
		end
	end
end

local function sorted<T>(list: { T }, key: (T) -> string): { T }
	table.sort(list, function(a, b)
		return key(a) < key(b)
	end)
	return list
end

-- Builds the report from the runtime (tests/lib/Runtime, initialised).
function Reconcile.build(Runtime: any): Report
	local Config = "ReplicatedStorage/Shared/Config/"
	local function cfg(name: string): any
		return Runtime.require(Config .. name)
	end
	local Items = cfg("Items")
	local BossGear = cfg("BossGear047")
	local BossMaterials = cfg("BossMaterials047")
	local Pools = cfg("BossSignaturePools")
	local Bosses = cfg("Bosses047")
	local Encounters = cfg("Encounters")
	local Regions = cfg("Regions")
	local Recipes = cfg("Recipes047F")
	local Cosmetics = cfg("Cosmetics")
	local Grimoire = cfg("Grimoire")
	local BossPools = cfg("BossPools")
	local findings: { string } = {}
	local function find(text: string)
		table.insert(findings, text)
	end

	-- every reward id -> its reward row
	local byItem: { [string]: Reward } = {}
	local bosses: { Boss } = {}
	for _, pool in Pools do
		local entry = BossGear.ByBoss[pool.boss]
		if not entry then
			find(`{pool.id}: boss {pool.boss} has no BossGear047 entry (no pieces / seal)`)
			continue
		end
		local def = Bosses.ById[pool.boss] or (Encounters.ById and Encounters.ById[pool.boss])
		local region = string.match(pool.boss, "^([HSMA])%.") or (def and def.region) or "?"
		local title = (Bosses.ById[pool.boss] and Bosses.ById[pool.boss].title) or Bosses.InheritedTitles[pool.boss]
		local boss: Boss = {
			id = pool.boss,
			key = entry.key,
			name = if def and def.displayName then def.displayName else entry.key,
			tier = entry.tier,
			region = region,
			title = title,
			seal = BossGear.Seals[pool.boss],
			rewards = {},
		}
		table.insert(bosses, boss)
		for _, e in pool.entries do
			local template = Items[e.item]
			local part = "Echo"
			if template then
				local name: string = template.displayName or ""
				part = if template.kind == "Wand"
					then "Focus"
					elseif template.kind == "Armor" then "Wardcoat"
					elseif string.find(name, "Core Fragment$") then "Core"
					elseif string.find(name, "Inscribed Plate$") then "Plate"
					elseif string.find(name, "Diorama$") then "Diorama"
					elseif string.find(name, "Trophy$") then "Trophy"
					elseif string.find(name, "Emblem$") then "Emblem"
					else "Echo"
			end
			local reward: Reward = {
				boss = pool.boss,
				item = e.item,
				kind = if template then template.kind else "Echo",
				part = part,
				weight = if e.excluded then nil else e.weight,
				challengeOnly = e.requiresChallenge == true,
				refs = {},
				sources = {},
				uses = {},
			}
			if byItem[e.item] then
				find(`{e.item}: in two boss pools ({byItem[e.item].boss}, {pool.boss})`)
			end
			byItem[e.item] = reward
			table.insert(boss.rewards, reward)
		end
		local seal: Reward = {
			boss = pool.boss,
			item = boss.seal,
			kind = Items[boss.seal] and Items[boss.seal].kind or "?",
			part = "Seal",
			challengeOnly = true,
			refs = {},
			sources = {},
			uses = {},
		}
		byItem[boss.seal] = seal
		table.insert(boss.rewards, seal)
	end
	sorted(bosses, function(b)
		return b.id
	end)

	-- every reference in the scanned config
	for _, name in Reconcile.Scan do
		walk(cfg(name), name, function(text: string, path: string)
			local reward = byItem[text]
			if reward then
				table.insert(reward.refs, { module = name, path = path, role = "?" })
			end
		end, {})
	end

	local recipeById: { [string]: any } = {}
	for _, row in Recipes.List do
		recipeById[row.id] = row
	end
	local function recipeOf(path: string): any
		local index = tonumber(string.match(path, "^Recipes047F%.List%[(%d+)%]"))
		return index and Recipes.List[index]
	end
	local regionTier: { [string]: number } = {}
	for _, region in Regions.List or {} do
		regionTier[region.id] = region.tier
	end

	-- classify each reference; an unknown one is a finding
	for _, boss in bosses do
		for _, reward in boss.rewards do
			for _, ref in reward.refs do
				local m, p = ref.module, ref.path
				local role: string? = nil
				if m == "BossSignaturePools" then
					role = if reward.part == "Echo"
						then "metadata: signature pool row (weight empty: the jackpot share)"
						else "source: signature roll"
				elseif m == "BossPools" and string.find(p, "%.Signature") then
					role = "metadata: BossPools.Signature index (the same signature pool)"
				elseif
					m == "SpecialLoot047"
					and reward.part == "Echo"
					and string.find(p, "^SpecialLoot047%.ById%.")
				then
					role = "source: boss jackpot share (FD46-02)"
				elseif m == "BossMaterials047" then
					role = "metadata: boss material (commission)"
				elseif m == "BossGear047" and reward.part == "Seal" then
					role = "use: Witness attunement (same boss)"
				elseif m == "Grimoire" then
					role = "record: Grimoire entry"
				elseif m == "Collections047" then
					role = "record: regional collection entry"
				elseif m == "AcquisitionSources" then
					role = "metadata: acquisition source"
				elseif m == "Furniture047" and (reward.part == "Diorama" or reward.part == "Trophy") then
					role = "use: display furniture"
				elseif m == "Recipes047F" then
					local row = recipeOf(p)
					if string.find(p, "^Recipes047F%.LiveOutputs%.") then
						role = "metadata: live recipe output"
					elseif row and string.find(p, "%.output$") then
						role = `source: boss forge {row.id}`
						if row.boss ~= reward.boss then
							find(`{reward.item}: forged by {row.id} of boss {row.boss}`)
						end
					elseif row and (string.find(p, "%.valuables%.") or string.find(p, "%.forge$")) then
						role = `use: recipe {row.id}`
						if row.boss ~= reward.boss then
							find(`{reward.item} ({reward.boss}): consumed by {row.id} (boss {tostring(row.boss)})`)
						end
					end
				elseif m == "GearProjects" and (reward.part == "Core" or reward.part == "Plate") then
					role = "use: masterwork project component"
				elseif m == "MaterialSinks047" and (reward.part == "Core" or reward.part == "Plate") then
					role = "use: material service commission"
				end
				if role then
					ref.role = role
					local bucket = if string.sub(role, 1, 7) == "source:" then reward.sources else reward.uses
					local label = string.gsub(role, "^%a+: ", "")
					if not table.find(bucket, label) then
						table.insert(bucket, label)
					end
				else
					ref.role = "UNCLASSIFIED"
					find(`{reward.item} ({reward.part}, {reward.boss}): unexpected reference {m} {p}`)
				end
			end
			if reward.part == "Seal" then
				table.insert(reward.sources, "boss challenge (same activity claim, once per challenger)")
			end
			if reward.part == "Focus" or reward.part == "Wardcoat" then
				table.insert(reward.uses, `equip: trait {BossGear.Pieces[boss.id][reward.part]}`)
			end
		end
	end

	-- invariants per boss
	local titles: { [string]: string } = {}
	for _, boss in bosses do
		local parts: { [string]: Reward } = {}
		for _, reward in boss.rewards do
			if parts[reward.part] then
				find(`{boss.id}: two {reward.part} rewards ({parts[reward.part].item}, {reward.item})`)
			end
			parts[reward.part] = reward
			local template = Items[reward.item]
			if reward.part ~= "Echo" and not template then
				find(`{reward.item}: no Items template`)
			end
			if template and template.sourcePending then
				find(`{reward.item}: still sourcePending`)
			end
			-- no orphan: every reward has a source
			if #reward.sources == 0 and reward.part ~= "Echo" then
				find(`{reward.item} ({reward.part}): no source (orphan)`)
			end
			if reward.part == "Echo" and not table.find(reward.sources, "boss jackpot share (FD46-02)") then
				find(`{reward.item}: the Perfect Echo is not in the boss jackpot`)
			end
			-- no double reward path: one roll source; pieces may also be forged from their own boss's materials
			local rolls = 0
			for _, s in reward.sources do
				if s == "signature roll" or s == "boss jackpot share (FD46-02)" then
					rolls += 1
				elseif string.sub(s, 1, 10) == "boss forge" then
					if reward.part ~= "Focus" and reward.part ~= "Wardcoat" then
						find(`{reward.item}: forged although it is a {reward.part}`)
					end
				elseif reward.part ~= "Seal" then
					find(`{reward.item}: unexpected source {s}`)
				end
			end
			if rolls > 1 then
				find(`{reward.item}: {rolls} roll sources (double reward path)`)
			end
			-- crafting use: every material has a consumer of its own boss
			if reward.part == "Core" or reward.part == "Plate" then
				if template and template.materialId ~= nil then
					find(`{reward.item}: a Materials counter ({template.materialId}), not a distinct boss material`)
				end
				local consumed = false
				for _, u in reward.uses do
					if string.sub(u, 1, 6) == "recipe" or u == "masterwork project component" then
						consumed = true
					end
				end
				if not consumed then
					find(`{reward.item} ({boss.id} {reward.part}): no crafting use`)
				end
			end
			-- gear progression: a boss piece is a tier-matched piece of its boss's region
			if (reward.part == "Focus" or reward.part == "Wardcoat") and template then
				if template.tier ~= boss.tier then
					find(`{reward.item}: tier {template.tier} but boss tier {boss.tier}`)
				end
				if regionTier[boss.region] and regionTier[boss.region] ~= boss.tier then
					find(`{boss.id}: tier {boss.tier} outside its region tier {regionTier[boss.region]}`)
				end
			end
			if reward.part == "Seal" then
				if not template or template.kind ~= "Material" or BossGear.SealBoss[reward.item] ~= boss.id then
					find(`{reward.item}: not this boss's Witness Seal material`)
				end
				for _, u in reward.uses do
					if u ~= "Witness attunement (same boss)" and u ~= "Grimoire entry" then
						find(`{reward.item}: the Seal has another use ({u})`)
					end
				end
			end
			if reward.part == "Trophy" and not reward.challengeOnly then
				find(`{reward.item}: the Witness Trophy is not challenge-only`)
			end
		end
		for _, need in { "Focus", "Wardcoat", "Core", "Plate", "Trophy", "Seal", "Echo" } do
			if not parts[need] then
				find(`{boss.id}: no {need} reward`)
			end
		end
		-- challenge incentives: a distinct title per boss that exists
		if not boss.title or not Cosmetics[boss.title] then
			find(`{boss.id}: challenge title {tostring(boss.title)} is not a cosmetic`)
		elseif titles[boss.title] then
			find(`{boss.id}: challenge title {boss.title} shared with {titles[boss.title]}`)
		else
			titles[boss.title] = boss.id
		end
	end
	local _ = Grimoire
	local _ = BossPools
	local _ = recipeById
	for _, boss in bosses do
		for _, reward in boss.rewards do
			table.sort(reward.sources)
			table.sort(reward.uses)
		end
	end
	local scanned = table.clone(Reconcile.Scan)
	return { bosses = bosses, findings = findings, scanned = scanned }
end

-- The markdown body (between the generated markers of BOSS_RECONCILIATION.md).
function Reconcile.markdown(report: Report): string
	local out = {}
	local function line(s: string)
		table.insert(out, s)
	end
	line("_Generated by `tools/audit/h047.luau` (`tools/audit/BossReconcile047.luau`) from the runtime config._")
	line("")
	line(`Bosses: **{#report.bosses}**. Findings: **{#report.findings}**.`)
	line("")
	for _, f in report.findings do
		line(`- FINDING: {f}`)
	end
	if #report.findings > 0 then
		line("")
	end
	line("| Boss | Tier | Challenge title | Reward | Part | Weight /10000 | Sources | Uses |")
	line("|---|---|---|---|---|---|---|---|")
	for _, boss in report.bosses do
		for _, r in boss.rewards do
			local weight = if r.part == "Seal"
				then "guaranteed (challenge)"
				elseif r.weight then tostring(r.weight) .. (if r.challengeOnly then " (challenge only)" else "")
				else "jackpot share"
			line(
				`| {boss.id} {boss.key} | {boss.tier} | {boss.title or "-"} | \`{r.item}\` | {r.part} | {weight} | {table.concat(
					r.sources,
					"; "
				)} | {table.concat(r.uses, "; ")} |`
			)
		end
	end
	line("")
	line(`Scanned config modules ({#report.scanned}): {table.concat(report.scanned, ", ")}.`)
	return table.concat(out, "\n")
end

return Reconcile
