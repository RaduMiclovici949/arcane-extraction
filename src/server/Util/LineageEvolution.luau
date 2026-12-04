--!strict
-- Lineage evolution (0.47 G01, founder A1; Config/Identity047). Pure rules on
-- a save's `Identity` (owner IdentityService) plus the Ascension rank:
--   * same family only, one rarity step at a time, from the ACTIVE lineage;
--   * the next rarity needs its Ascension rank (I/II/III/V/VII/X);
--   * never automatic: the player confirms (IdentityService);
--   * the prior identity stays in the Essence Archive (it swaps into the
--     evolved form's slot); a full archive keeps the form as the pending
--     claim (Util/IdentityRules), which survives reconnect and Ascension;
--   * an already-owned next form is made active (free once, receipt
--     evolve:<target>) and never granted twice; owning a form skips no rank.
-- Power: an evolved lineage is an ordinary lineage, so its stats go through
-- IdentityStats -> GearService caps and EffectivePower like any other.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lineages = require(ReplicatedStorage.Shared.Config.Lineages)
local StatCaps = require(ReplicatedStorage.Shared.Config.StatCaps)
local Identity047 = require(ReplicatedStorage.Shared.Config.Identity047)
local IdentityStats = require(ReplicatedStorage.Shared.Util.IdentityStats)
local IdentityRules = require(script.Parent.IdentityRules)

local LineageEvolution = {}

export type Delta = { stat: string, before: number, after: number, cap: number? }
export type Preview = {
	from: string,
	target: string?, -- nil = the active lineage is its family's highest form
	rarity: string?,
	needRank: number?,
	rank: number,
	eligible: boolean, -- the rank is reached
	owned: boolean, -- the target is already active / archived / pending
	pending: boolean, -- the target is the pending archive claim
	freeUsed: boolean, -- its free activation was already used (receipt)
	delta: { Delta },
}

local rankFor: { [string]: number } = {}
for _, step in Identity047.Evolution.Ladder do
	rankFor[step.rarity] = step.rank
end
local formOf: { [string]: { [string]: string } } = {}
for _, lineage in Lineages.List do
	formOf[lineage.family] = formOf[lineage.family] or {}
	formOf[lineage.family][lineage.rarity] = lineage.id
end
-- the rarity after each one on the ladder (Common -> Uncommon -> ... -> Divine)
local nextRarity: { [string]: string } = {}
do
	local previous = "Common"
	for _, step in Identity047.Evolution.Ladder do
		nextRarity[previous] = step.rarity
		previous = step.rarity
	end
end

-- 0.47 H (OB-G-63): may an evolution be confirmed here? `placeKind` =
-- Util/PlaceInfo kind, `nearStation(type)` = the player stands within reach of
-- a Station of that type. Only at the ceremony site (Identity047.Evolution
-- .Ceremony): the Tavern School Archive.
function LineageEvolution.atCeremony(placeKind: string, nearStation: (string) -> boolean): boolean
	local ceremony = Identity047.Evolution.Ceremony
	return placeKind == ceremony.Place and nearStation(ceremony.Station)
end

function LineageEvolution.receipt(targetId: string): string
	return `evolve:{targetId}`
end

-- The family's lineage of this rarity (nil if none).
function LineageEvolution.formOf(family: string, rarity: string): string?
	local forms = formOf[family]
	return forms and forms[rarity]
end

-- The Ascension rank a rarity's evolution needs (nil = not an evolution step).
function LineageEvolution.requiredRank(rarity: string): number?
	return rankFor[rarity]
end

-- The next same-family form of a lineage, or nil at the top.
function LineageEvolution.nextOf(lineageId: string): string?
	local lineage = Lineages.ById[lineageId]
	local rarity = lineage and nextRarity[lineage.rarity]
	return if lineage and rarity then LineageEvolution.formOf(lineage.family, rarity) else nil
end

local function capOf(stat: string): number?
	local cap = StatCaps.Caps[stat]
	if cap and cap.max then
		return cap.max
	end
	for _, elementStat in StatCaps.ElementStat do
		if elementStat == stat then
			return StatCaps.DamageAdditiveCap
		end
	end
	return nil
end

-- Lineage-only stat change from `from` to `to` (raw values; `cap` = the
-- shared ceiling the combined build is clamped to).
function LineageEvolution.delta(from: string, to: string): { Delta }
	local before: { [string]: number } = {}
	for _, modifier in IdentityStats.modifiers(from, nil, nil) do
		before[modifier.stat] = modifier.value
	end
	local list: { Delta } = {}
	for _, modifier in IdentityStats.modifiers(to, nil, nil) do
		table.insert(list, {
			stat = modifier.stat,
			before = before[modifier.stat] or 0,
			after = modifier.value,
			cap = capOf(modifier.stat),
		})
	end
	return list
end

local function pendingIs(identity: any, lineageId: string): boolean
	local _, pendingId = IdentityRules.pending(identity)
	return pendingId == lineageId
end

-- What evolving would do now (nil without an active lineage).
function LineageEvolution.preview(identity: any, rank: number, receipts: { [string]: any }?): Preview?
	local from = identity and identity.Lineage
	if type(from) ~= "string" or not Lineages.ById[from] then
		return nil
	end
	local r = if type(rank) == "number" and rank == rank then math.floor(rank) else 0
	local target = LineageEvolution.nextOf(from)
	if not target then
		return {
			from = from,
			rank = r,
			eligible = false,
			owned = false,
			pending = false,
			freeUsed = false,
			delta = {},
		}
	end
	local rarity = Lineages.ById[target].rarity
	local needRank = rankFor[rarity]
	return {
		from = from,
		target = target,
		rarity = rarity,
		needRank = needRank,
		rank = r,
		eligible = r >= needRank,
		owned = IdentityRules.ownsLineage(identity, target),
		pending = pendingIs(identity, target),
		freeUsed = receipts ~= nil and receipts[LineageEvolution.receipt(target)] ~= nil,
		delta = LineageEvolution.delta(from, target),
	}
end

-- Why this evolution can't happen (nil = it can). `expected` is the target the
-- player confirmed (it must still be the previewed one).
function LineageEvolution.blocked(preview: Preview?, expected: string): string?
	if not preview or not preview.target then
		return "top"
	elseif preview.target ~= expected then
		return "stale"
	elseif not preview.eligible then
		return "rank"
	elseif preview.pending then
		return "pending"
	elseif preview.owned and preview.freeUsed then
		return "used"
	end
	return nil
end

-- Applies a confirmed evolution to `identity`. Returns
--   "activated" an owned archived form became active (the old one took its slot)
--   "evolved"   the new form was archived and made active
--   "pending"   the archive is full: the form waits as the pending claim
--   "blocked"   another pending claim must be resolved first
--   "invalid"   nothing to do (no change)
function LineageEvolution.apply(identity: any, target: string, capacity: number): string
	if not Lineages.ById[target] or identity.Lineage == target then
		return "invalid"
	end
	local function activate(): boolean
		for index, entry in identity.Archive do
			if entry.Lineage == target and not entry.Pending then
				return IdentityRules.switchLineage(identity, index)
			end
		end
		return false
	end
	if IdentityRules.ownsLineage(identity, target) then
		return if activate() then "activated" else "invalid"
	end
	local result = IdentityRules.addLineage(identity, target, capacity)
	if result == "archived" then
		return if activate() then "evolved" else "invalid"
	end
	return if result == "pending" then "pending" else "blocked"
end

return LineageEvolution
