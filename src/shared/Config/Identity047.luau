--!strict
-- 0.47 G01 (lane G-identity): lineage evolution, dual identity and the Path
-- journeys. Data only; rules in Shared/Util/LineageEvolution, DualLineage and
-- PathJourneys; runtime in IdentityService (Identity047 flag). Sources:
-- MASTER_BIBLE §3 identity contract, founder design lock A1 / A2 / A3, founder
-- amendment D04, GDE-G06. Lore text: Config/IdentityLore047.
--
-- Evolution (A1, approved ladder): same family only, one step at a time, from
--   the ACTIVE lineage. Ascension rank I / II / III / V / VII / X unlocks the
--   family's Uncommon / Rare / Epic / Legendary / Mythical / Divine form. The
--   player confirms in the hub; the prior identity stays in the Essence
--   Archive; a full archive holds the evolved form as the pending claim. An
--   already-owned next form becomes active free of charge once and is never
--   granted twice; owning a form never skips a rank.
-- Dual identity (A2 + D04; live in 0.47 G-dual, save v32 Identity.Secondary,
--   DualLineage047 flag): free at Ascension V, different families, primary
--   100 %, secondary numeric effects x 0.5 applied once before the shared caps;
--   binary effects disabled; both lineages count in EffectivePower (the dual
--   term below, OB-G-65). Premium early access (A3, OB-G-66) is a MOCK
--   entitlement only (Config/Products DualEarlyAccess, Monetization flag): it
--   removes the rank V gate and nothing else. Going live is gated by A24.
-- Path journeys (GDE-G06): optional, one per Path, read only verified facts
--   (owned Path, its Field Notes research, mastery levels, the district story
--   finale and the Grandmaster Oath quest); the Grandmaster title is paid once
--   (ReceiptService + a permanent marker unlock). Power 0.

local Paths = require(script.Parent.Paths)

export type Step = { rarity: string, rank: number }

local titles: { [string]: string } = {}
for _, path in Paths.List do
	-- the bible quest reward names (D QUESTS seam "title reward '<Path> Grandmaster'")
	titles[`TitlePath{path.id}Grandmaster`] = `{path.id} Grandmaster`
end

return table.freeze({
	Evolution = table.freeze({
		-- founder A1: I/II/III/V/VII/X -> Uncommon/Rare/Epic/Legendary/Mythical/Divine
		Ladder = table.freeze({
			table.freeze({ rarity = "Uncommon", rank = 1 }),
			table.freeze({ rarity = "Rare", rank = 2 }),
			table.freeze({ rarity = "Epic", rank = 3 }),
			table.freeze({ rarity = "Legendary", rank = 5 }),
			table.freeze({ rarity = "Mythical", rank = 7 }),
			table.freeze({ rarity = "Divine", rank = 10 }),
		} :: { Step }),
		-- receipt evolve:<target lineage> = the free activation of that form was used
		ReceiptKind = "Evolution", -- [DEFAULT] (0.47 autonomous design)
		-- 0.47 H (OB-G-63, design register 235): the evolution is confirmed at a
		-- magical location, the Wizard's Tavern School Archive (station
		-- "SchoolArchive", TavernBuilderService), within Reach studs; the
		-- confirmation plays a ceremony cue there (a greybox ring of the new
		-- form's rarity colour for CueSeconds, FA-0.47-08; the per-family
		-- rarity visuals are 0.5 art, OB-H-50). [DEFAULT] (0.47 autonomous design)
		Ceremony = table.freeze({
			Place = "Tavern",
			Station = "SchoolArchive",
			Reach = 14,
			CueSeconds = 4,
		}),
	}),
	Dual = table.freeze({
		UnlockRank = 5, -- founder A2: free secondary at Ascension V
		Coefficient = 0.5, -- founder A2: secondary numeric effects at 50 %
		PrimaryCoefficient = 1, -- founder A2: primary at 100 %
		-- founder A3: "mock" = only the mock entitlement exists (no real product,
		-- no receipt callback, no prompt); live sales wait for A24 (OB-G-66)
		PaidEarlyAccess = "mock",
		EarlyAccessEntitlement = "DualEarlyAccess", -- Entitlements.Owned id (Config/Products)
		SourcePrefix = "race2:", -- modifier source of the secondary (Util/Modifiers)
		-- OB-G-65 EffectivePower dual term: identity x (1 + ScoreWeight x share),
		-- share = sum over the secondary's x0.5 effects of value / that stat's
		-- reference cap (StatCaps per-stat max; DamageAdditiveCap for damage
		-- stats), at most ScoreShareCap. Every secondary adds +1.6 % (Common
		-- Storm) to +17 % (Divine); never above +25 %.
		ScoreWeight = 0.25, -- [DEFAULT] (0.47 autonomous design)
		ScoreShareCap = 1, -- [DEFAULT] (0.47 autonomous design)
	}),
	Journeys = table.freeze({
		Levels = table.freeze({ 10, 25 }), -- mastery steps; 25 = the Oath's own requirement [DEFAULT]
		ReceiptKind = "PathJourney", -- [DEFAULT] (0.47 autonomous design)
	}),
	Titles = table.freeze(titles),
})
