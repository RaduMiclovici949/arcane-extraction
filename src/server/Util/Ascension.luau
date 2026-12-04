--!strict
-- Ascension rules (Update 0.3 WP7, A02, A18, A21, F01). Pure, unit-tested.
-- Real resets on player data need the founder's approval of the
-- irreversible migration (flag Ascension stays off); this module gives the
-- exact preview and the dry-run result on a COPY.
--
-- Ranks 1..10 (A18): +1 percentage point max HP and max MP and +2% additive
-- wizard XP per rank (inside the shared caps). Ranks are enabled in stages.
-- Reset groups (economy spec + A02/A21): ordinary gold, ordinary items,
-- wizard level/XP, house tier bought with gold. Preserved: identity,
-- Grimoire knowledge, unlocks/cosmetics, quests history, paid rights and
-- capacity, owned brooms flagged paid, chest OWNERSHIP (not contents),
-- Aether Shards, stats, receipts, settlements, sigil credits.
-- Blocked while: in a run, pending settlements, active market listings.
--
-- F01: the first eligible successful extraction after reaching a rank is
-- recorded once per rank, only for runs ADMITTED at that rank (a run
-- admitted before the reset doesn't count after it).

local Ascension = {}

Ascension.MaxRank = 10
Ascension.EnabledRanks = 10 -- 0.46 FD42.52.b: ranks I-X playable (Ascension flag still gates resets)
Ascension.MinLevel = 100

-- 0.46: "Neighborhood" = back to Willowbrook (FDL R8.12); the plot, chests and buildings move with it.
Ascension.Reset = table.freeze({
	"Gold",
	"Stash",
	"Packed",
	"Recovery",
	"Equipped",
	"Level",
	"XP",
	"HouseTier",
	"OwnedBrooms",
	"Neighborhood",
})
Ascension.Preserve = table.freeze({
	"Identity",
	"Grimoire",
	"Unlocks",
	"Cosmetics",
	"Quests",
	"Contracts",
	"Stats",
	"Receipts",
	"Settlements",
	"Sigils",
	"OwnedBrooms (paid)",
	"Chest ownership",
	"AetherShards",
	"Professions (xp: no power, 0.47 F)",
})

function Ascension.bonuses(rank: number): { maxHealthPct: number, maxManaPct: number, xpBonus: number }
	local r = math.clamp(math.floor(rank), 0, Ascension.MaxRank)
	return { maxHealthPct = 0.01 * r, maxManaPct = 0.01 * r, xpBonus = 0.02 * r }
end

-- Why this save can't ascend now (nil = it can).
function Ascension.blocked(data: any, activeListings: number): string?
	local rank = data.Ascension and data.Ascension.Rank or 0
	if rank >= math.min(Ascension.MaxRank, Ascension.EnabledRanks) then
		return "no further rank is enabled yet"
	elseif (data.Level or 1) < Ascension.MinLevel then
		return `reach wizard level {Ascension.MinLevel} first`
	elseif data.Run then
		return "finish your expedition first"
	elseif data.Settlements and #data.Settlements > 0 then
		return "a previous run is still settling"
	elseif activeListings > 0 then
		return "cancel your market listings first"
	end
	return nil
end

-- Exact preview: what is lost and kept, from the real numbers.
function Ascension.preview(data: any): { lose: { [string]: any }, keep: { string }, nextRank: number }
	local stashCount = #(data.Stash or {})
	local equipped = 0
	for key, slot in data.Equipped or {} do
		if key == "Spells" then
			for _, item in slot do
				if item then
					equipped += 1
				end
			end
		elseif slot then
			equipped += 1
		end
	end
	return {
		lose = {
			Gold = data.Gold or 0,
			StashItems = stashCount,
			PackedItems = #(data.Packed or {}),
			RecoveryItems = if type(data.Recovery) == "table" then #(data.Recovery.Inbox or {}) else 0,
			EquippedItems = equipped,
			Level = data.Level or 1,
			HouseTier = data.House and data.House.Tier or 0,
			Neighborhood = data.Property and data.Property.Neighborhood or "Willowbrook",
		},
		keep = table.clone(Ascension.Preserve) :: { string },
		nextRank = (data.Ascension and data.Ascension.Rank or 0) + 1,
	}
end

-- Applies the reset to `data` (call on a COPY for a dry run). The rank and
-- the reset lineage id go up together; nothing preserved is touched.
function Ascension.apply(data: any, now: number)
	data.Gold = 0
	data.Stash = {}
	data.Packed = {}
	data.Recovery = { Inbox = {} }
	for key, slot in data.Equipped do
		if key == "Spells" then
			for i in slot do
				slot[i] = false
			end
		else
			data.Equipped[key] = false
		end
	end
	data.Level = 1
	data.XP = 0
	data.OwnedBrooms = {} -- A02: gold-funded broom unlocks reset (paid ones would be entitlements)
	if data.House then
		data.House.Tier = 0
	end
	-- FDL R8.12 (0.46): neighborhood access resets; the whole plot returns to Willowbrook
	if data.Property then
		data.Property.Neighborhood = "Willowbrook"
	end
	-- FB.15 (0.46): gold-bought Restoration Sigils reset; paid / earned ones stay
	if data.Sigils and data.Sigils.Bought then
		for i = #data.Sigils.Bought, 1, -1 do
			if data.Sigils.Bought[i].Gold then
				table.remove(data.Sigils.Bought, i)
				data.Sigils.Credits = math.max(0, data.Sigils.Credits - 1)
			end
		end
		if data.Sigils.Credits == 0 then
			data.Sigils.Armed = false
		end
	end
	-- A21: chest OWNERSHIP survives; ordinary stored contents reset
	if data.Property and data.Property.Chests then
		for _, chest in data.Property.Chests do
			chest.Items = {}
		end
	end
	-- 0.47 F professions: crops in progress are ordinary goods (reset); xp is kept
	if type(data.Professions) == "table" then
		data.Professions.Garden = {}
	end
	data.Ascension.Rank += 1
	data.Ascension.Lineage += 1
	data.Ascension.AscendedAt = now
	data.Ascension.ResetReceipts = data.Ascension.ResetReceipts or {}
	data.Ascension.ResetReceipts[tostring(data.Ascension.Lineage)] = { rank = data.Ascension.Rank, at = now }
end

-- F01: record the first eligible successful extraction for the current
-- rank. Returns true if a proof was recorded now.
function Ascension.recordProof(
	record: any,
	admittedRank: number?,
	admittedLineage: number?,
	outcome: string,
	runId: string,
	now: number
): boolean
	local rank = record.Rank
	if rank < 1 or outcome ~= "Extracted" then
		return false
	end
	if admittedRank ~= rank or admittedLineage ~= record.Lineage then
		return false -- admitted before this reset: not eligible
	end
	local key = tostring(rank)
	if record.Proofs[key] then
		return false
	end
	record.Proofs[key] = { RunId = runId, At = now, Lineage = record.Lineage }
	return true
end

return Ascension
