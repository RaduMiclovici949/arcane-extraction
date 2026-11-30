--!strict
-- Runs beside tests/lib/Runtime in an isolated committed 0.3 snapshot.
local serde = require("@lune/serde")
local Runtime = require("../../tests/lib/Runtime")
Runtime.init("sourcemap.json")
local shared = "ReplicatedStorage/Shared/"
local config = shared .. "Config/"
local util = shared .. "Util/"
local Combat = Runtime.require(util .. "CombatMath")
local Identity = Runtime.require(util .. "IdentityStats")
local Enhance = Runtime.require(util .. "Enhancement")
local Ascension = Runtime.require("ServerScriptService/Server/Util/Ascension")
local Caps = Runtime.require(config .. "StatCaps")
local Player = Runtime.require(config .. "Player")
local Spells = Runtime.require(config .. "Spells")
local Lineages = Runtime.require(config .. "Lineages")
local Paths = Runtime.require(config .. "Paths")

local function identity(lineage, path, mastery, rank)
	local values = Ascension.bonuses(rank)
	for _, modifier in Identity.modifiers(lineage, path, mastery) do
		values[modifier.stat] = (values[modifier.stat] or 0) + modifier.value
	end
	for stat, cap in Caps.Caps do
		if values[stat] then
			values[stat] = math.clamp(values[stat], cap.min, cap.max)
		end
	end
	return values
end

local function evaluate(stats, defense, tier, targetTier, enhanced, slots, optimize)
	local spells = {}
	for id, spell in Spells do
		-- Single-hit direct model. Status, multi-hit, beam/zone and summons excluded.
		if
			spell.tier <= tier
			and spell.source ~= "Issued"
			and spell.manaCost > 0
			and spell.kind == "Projectile"
			and (spell.damage or 0) > 0
		then
			local cost = spell.manaCost
			if spell.element == "Arcane" then
				cost *= 1 - (stats.arcaneManaDiscount or 0)
			end
			local damage = Combat.damage({
				base = spell.damage,
				wandMultiplier = Enhance.wandMultiplier(Caps.WandMultiplier[tier], enhanced),
				additive = Combat.additiveDamage(stats, spell.element),
				critChance = stats.critChance,
				canCrit = true,
				-- Burn resistance is not an ordinary direct-hit resistance.
				resistance = defense.directResistance,
			})
			table.insert(spells, { id = id, damage = damage, cost = cost, cooldown = spell.cooldown })
		end
	end
	table.sort(spells, function(a, b)
		if optimize then
			local scoreA, scoreB = a.damage / math.max(a.cooldown, 0.5), b.damage / math.max(b.cooldown, 0.5)
			if scoreA ~= scoreB then
				return scoreA > scoreB
			end
		elseif (a.id == "Fireball") ~= (b.id == "Fireball") then
			return a.id == "Fireball"
		end
		return a.id < b.id
	end)
	local requestedSlots = slots
	slots = math.min(slots, #spells)
	assert(slots > 0)
	local manaMax = Player.MaxMana * (1 + (stats.maxManaPct or 0))
	local health = Player.MaxHealth * (1 + (defense.stats.maxHealthPct or 0))
	local armor = Player.PlateHealth * targetTier + Enhance.armorBuffer(targetTier, defense.enhanced)
	local shield = defense.shield and Spells.ArcaneWard.absorb * (1 + (defense.stats.shieldBonus or 0)) or 0
	local effectiveHealth = health + armor + shield
	local remaining, mana, total, spent, nextCast, kill = effectiveHealth, manaMax, 0, 0, 0, nil
	local last = table.create(slots, -math.huge)
	-- 0.1s grid, half-second candidate command cadence, expected 65% landed hits.
	for tick = 0, 600 do
		local now = tick / 10
		if tick > 0 then
			mana = math.min(manaMax, mana + Player.ManaRegenPerSecond / 10)
		end
		if not kill and now >= nextCast then
			for i = 1, slots do
				local spell = spells[i]
				if now - last[i] >= spell.cooldown and mana >= spell.cost then
					mana -= spell.cost
					spent += spell.cost
					last[i], nextCast = now, now + 0.5
					total += spell.damage * 0.65
					remaining -= spell.damage * 0.65
					if remaining <= 0 then
						kill = now
					end
					break
				end
			end
		end
		if kill then
			break
		end
	end
	return {
		requestedSlots = requestedSlots,
		usableSlots = slots,
		ttk = kill,
		censored = kill == nil,
		dealt = total,
		manaSpent = spent,
		effectiveHealth = effectiveHealth,
		expectedDps = total / math.max(kill or 60, 0.5),
		healPer100 = Combat.healing(100, stats.healBonus),
	}
end

local baseline = identity(Lineages.List[1].id, Paths.List[1].id, 1, 0)
local defender = { stats = baseline, directResistance = 0, enhanced = 0, shield = false }
local samples, extremes, paired = 0, {}, {}
for _, lineage in Lineages.List do
	for _, path in Paths.List do
		for tier = 1, 4 do
			local ordinary = evaluate(identity(lineage.id, path.id, 1, 0), defender, tier, tier, 0, 2, false)
			local free = evaluate(identity(lineage.id, path.id, 50, 10), defender, tier, tier, 5, 4, true)
			local paid = evaluate(identity(lineage.id, path.id, 50, 10), defender, tier, tier, 5, 6, true)
			samples += 3
			if free.ttk and paid.ttk and free.ttk > 0 then
				table.insert(paired, {
					lineage = lineage.id,
					path = path.id,
					tier = tier,
					freeTtk = free.ttk,
					paidTtk = paid.ttk,
					gain = (free.ttk - paid.ttk) / free.ttk,
				})
			end
			if tier == 4 and paid.ttk and ordinary.ttk then
				table.insert(extremes, {
					lineage = lineage.id,
					path = path.id,
					ordinary = ordinary,
					optimized = paid,
				})
			end
		end
	end
end
table.sort(paired, function(a, b)
	return a.gain > b.gain
end)
table.sort(extremes, function(a, b)
	return a.optimized.ttk < b.optimized.ttk
end)
local freeGear = { stats = baseline, directResistance = 0, enhanced = 0, shield = false }
local protected = {
	stats = identity(Lineages.List[#Lineages.List].id, Paths.List[1].id, 50, 10),
	directResistance = Caps.ResistanceCap,
	enhanced = 5,
	shield = true,
}
print(serde.encode("json", {
	rows = samples,
	identities = #Lineages.List,
	paths = #Paths.List,
	model = "committed pure combat formulas; candidate fixed cadence, expected hits/crit and preloaded protection; not live combat",
	topSlotGains = { table.unpack(paired, 1, 5) },
	fastestT4 = { table.unpack(extremes, 1, 5) },
	unequal = {
		lowToHigh = evaluate(baseline, protected, 1, 4, 0, 2, false),
		highToLow = evaluate(baseline, freeGear, 4, 1, 5, 6, true),
	},
}))
