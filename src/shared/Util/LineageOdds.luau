--!strict
-- 0.48 final corrections (A08 / M12.3 disclosure): the exact chance of every
-- outcome of a lineage roll, for the player-facing odds rows. A roll picks a
-- rarity by its odds (Config/Lineages premiumOdds / gameplayOdds), then one
-- lineage of that rarity uniformly (server Util/IdentityRules.rollLineage),
-- so each lineage's chance is its rarity's odds divided by the lineages of
-- that rarity. Rarities with 0 % are left out (free rolls never give
-- Mythical / Divine).

local Lineages = require(script.Parent.Parent.Config.Lineages)
local Rarity = require(script.Parent.Parent.Config.Rarity)

local LineageOdds = {}

export type Row = { rarity: string, percent: number, each: number, names: { string } }

function LineageOdds.rows(premium: boolean): { Row }
	local byRarity: { [string]: Row } = {}
	for _, lineage in Lineages.List do
		local odds = if premium then lineage.premiumOdds else lineage.gameplayOdds
		if odds > 0 then
			local row = byRarity[lineage.rarity]
			if not row then
				row = { rarity = lineage.rarity, percent = odds, each = 0, names = {} }
				byRarity[lineage.rarity] = row
			end
			table.insert(row.names, lineage.displayName)
		end
	end
	local out: { Row } = {}
	for _, rarity in Rarity.Order do
		local row = byRarity[rarity]
		if row then
			row.each = row.percent / #row.names
			table.insert(out, row)
		end
	end
	return out
end

-- "1.43" (two decimals; the exact value is percent / count).
function LineageOdds.format(percent: number): string
	return string.format("%.2f", percent)
end

return LineageOdds
