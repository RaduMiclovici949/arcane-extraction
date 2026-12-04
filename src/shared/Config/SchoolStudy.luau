--!strict
-- 0.47A (A02/A04/SP04) schools of magic: the one-time School Starter choice
-- and public school study at the Tavern's School Archive. Rules in
-- Shared/Util/SchoolStudy; owners: SpellbookService (`Spellbook.Starter`),
-- SchoolStudyService (`Study`).
--
-- School Starter [DEFAULT] (0.47 autonomous design): every wizard picks a
-- school once. The free Starter Kit's spell then follows that school, so a
-- Storm wizard's kit gives Spark where it gave Fireball. The kit still gives
-- exactly one free bound tome (no extra repeatable tome, no extra slot).
-- Choosing Frost swaps the two legacy starters, so the separate Frost Bolt
-- claim gives Fireball instead and nobody holds two copies of one spell.
-- Never choosing keeps the 0.46 kit exactly (Fireball).
--
-- Public study [DEFAULT]: no property needed. A Research spell can be studied
-- at the Archive once you know any spell of its school, your level reaches
-- the tier's lesson level, and you have extracted from a region of at least
-- that tier. It costs the research recipe's materials, a little more gold
-- and more time than a home Arcane Library (a house stays the faster route).
-- One study at a time; the first tome is delivered once, and the spell is
-- learned, so later copies come from the Spellbook's replacement prices.
--
-- Founder FA-0.47-10: public facilities never replace property ownership.
-- The Archive teaches tiers 1-2 only; tier 3-4 research spells are studied
-- in your own home Arcane Library (or learned from a looted tome, FA-0.47-01).

export type School = { id: string, starter: string, blurb: string }

return table.freeze({
	Schools = table.freeze({
		table.freeze({ id = "Fire", starter = "Fireball", blurb = "SchoolStudy.FireBlurb" }),
		table.freeze({ id = "Frost", starter = "FrostBolt", blurb = "SchoolStudy.FrostBlurb" }),
		table.freeze({ id = "Storm", starter = "Spark", blurb = "SchoolStudy.StormBlurb" }),
		table.freeze({ id = "Arcane", starter = "AetherDart", blurb = "SchoolStudy.ArcaneBlurb" }),
		table.freeze({ id = "Shadow", starter = "ShadowBolt", blurb = "SchoolStudy.ShadowBlurb" }),
		table.freeze({ id = "Earth", starter = "StoneShard", blurb = "SchoolStudy.EarthBlurb" }),
		table.freeze({ id = "Light", starter = "Sunlance", blurb = "SchoolStudy.LightBlurb" }),
	} :: { School }),

	-- The kit spell everyone had before 0.47, and the separate free claim's.
	LegacyKitSpell = "Fireball",
	LegacyClaimSpell = "FrostBolt",

	-- SP04 school journeys: lesson level per spell tier.
	LessonLevel = table.freeze({ 1, 10, 35, 60 }),
	-- Extraction proof: tier N study needs an extraction from a tier >= N
	-- region, from tier 2 up (tier 1 lessons are open to everyone).
	ProofFromTier = 2,

	-- FA-0.47-10: the highest spell tier the public Archive teaches.
	PublicMaxTier = 2,

	-- Public study compared to the same home research recipe.
	GoldFactor = 1.25,
	TimeFactor = 1.5,
})
