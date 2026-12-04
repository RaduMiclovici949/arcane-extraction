--!strict
-- Noncombat "rare flex" (0.47 C03, Claude autonomous design). Pure and
-- shared: RareFlexService picks the line, the nameplate shows it.
--
-- A player's rarest CERTIFIED find (an item that carries a 0.46 provenance
-- certificate, Shared/Util/Provenance) is shown under their name in safe
-- hubs only (Tavern, Neighborhood): never in an expedition map, so it never
-- marks a carrier as a target and gives no combat information. It reads the
-- existing certificate (number = Provenance.number of the uid): there is no
-- second serial authority. Opt-out: the ShowRareFlex pref (Config/Settings).

local Items = require(script.Parent.Parent.Config.Items)
local Rarity = require(script.Parent.Parent.Config.Rarity)
local ItemRules = require(script.Parent.ItemRules)
local Provenance = require(script.Parent.Provenance)
local Text = require(script.Parent.Text)

local RareFlex = {}

export type Pick = { uid: string, id: string, rarity: string, number: string, at: number }

-- Places where the flex line may show (no combat, no expedition).
RareFlex.Places = table.freeze({ Tavern = true, Neighborhood = true })

local function rank(rarity: string): number
	return table.find(Rarity.Order :: any, rarity) or 0
end

-- The rarest certified item in `items` (highest rarity, then the oldest
-- certificate, then the certificate number), or nil.
function RareFlex.best(items: { any }): Pick?
	local best: Pick? = nil
	for _, item in items do
		if type(item) == "table" and type(item.pv) == "table" and Provenance.applies(item) and not item.bound then
			local pick: Pick = {
				uid = item.uid,
				id = item.id,
				rarity = ItemRules.rarityOf(item),
				number = if type(item.pv.n) == "string" then item.pv.n else Provenance.number(item.uid),
				at = if type(item.pv.at) == "number" then item.pv.at else math.huge,
			}
			local better = best == nil
			if best then
				local a, b = rank(pick.rarity), rank(best.rarity)
				better = a > b
					or (a == b and pick.at < best.at)
					or (a == b and pick.at == best.at and pick.number < best.number)
			end
			if better then
				best = pick
			end
		end
	end
	return best
end

-- Should the flex show here? (flag on, hub place, the owner's pref on)
function RareFlex.allowed(placeKind: string, flagOn: boolean, prefOn: unknown): boolean
	return flagOn and RareFlex.Places[placeKind] == true and prefOn ~= false
end

-- The nameplate line for a pick (fixed template: no player-typed text).
function RareFlex.label(pick: Pick): string
	local template = Items[pick.id]
	return Text.format("RareFlex.Label", {
		name = if template then template.displayName else pick.id,
		rarity = pick.rarity,
		number = pick.number,
	})
end

return table.freeze(RareFlex)
