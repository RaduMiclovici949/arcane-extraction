--!strict
-- 0.47 E closure OB-E-22, narrowed by founder FA-0.47-07: appraisal is a
-- special moment for a FEW mysterious finds, never a chore after every run.
-- Only the items below spawn unidentified (`u = true` until appraised:
-- Shared/Util/Identification, AppraisalService). Everything else is always
-- identified on discovery: equipment of any rarity, boss rewards, Perfect
-- Echoes, secret artifacts / relics, the FD46-02 jackpot collectibles,
-- brooms, lenses and all ordinary loot (tests/Custody047E enforces it).
--
-- Selection (bible Chapters/0.47C/Data/Items_1500.json): items marked
-- `appraisal.unidentified_at_spawn = true` WHOSE AUTHORED ACQUISITION is a
-- concealed / hidden / sealed find behind a puzzle or clue chain (the
-- bible's own mystery wording), minus the founder's always-identified
-- categories (so not The Index of Missing Names: a secret relic). Each id:
--   TheUnbrokenTownSeal         "sealed municipal archive cabinet after its access puzzle"
--   PortraitoftheEmptyChair     "a concealed frame compartment in the manor"
--   TheCanalThatNeverWas        "a concealed canal survey chamber"
--   TheBallroominaBottle        "a concealed estate display safe after clue chain"
--   TheBookofUnwrittenFootnotes "a restricted-stack clue chain"
--   ThePetitionNeverAnswered    "a hidden historical court cabinet"
--   TheMirroroftheAbsentCourt   "after an eligible hidden mirror passage puzzle"
--   TheLastUnbrokenMap          "an archival map compartment through evidence investigation"
-- Every one has a live source (Config/SpecialLoot047): the Mirror its rare
-- A.D04.06 cache roll; the other seven their bible puzzle cache, the
-- concealed find at their site's socket after the trigger secret is solved
-- (0.47 E closure OB-E-24, Services/Map/PuzzleCacheService).

local ids: { string } = {
	"GDE.Item.TheUnbrokenTownSeal",
	"GDE.Item.PortraitoftheEmptyChair",
	"GDE.Item.TheCanalThatNeverWas",
	"GDE.Item.TheBallroominaBottle",
	"GDE.Item.TheBookofUnwrittenFootnotes",
	"GDE.Item.ThePetitionNeverAnswered",
	"GDE.Item.TheMirroroftheAbsentCourt",
	"GDE.Item.TheLastUnbrokenMap",
}

local set: { [string]: boolean } = {}
for _, id in ids do
	set[id] = true
end

return table.freeze({
	Ids = table.freeze(ids),
	Set = table.freeze(set),
	-- bible `appraisal.fee_candidate`: 20 / 40 / 60 / 80 gold for tiers 1-4
	FeePerTier = 20,
	-- display category by template kind ("Unidentified Mythical relic")
	Categories = table.freeze({ Valuable = "Relic" } :: { [string]: string }),
	DefaultCategory = "Item",
})
