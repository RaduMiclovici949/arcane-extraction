--!strict
-- Player-facing English text for 0.3 systems (Update 0.3 WP8), in one place
-- so it can be localized later. Read through Shared/Util/Text. Keys are
-- stable; {name} placeholders are filled by Text.format. Older (0.2/0.25)
-- strings still live in their modules and move here as they are touched.

return table.freeze({
	Version = 1,
	en = table.freeze({
		["Onboarding.Identity"] = "Your lineage is revealed. Check who you are!",
		["Onboarding.ChoosePath"] = "Choose your Arcane Path (it's free the first time).",
		["Onboarding.ClaimKit"] = "Claim your free starter kit at the Tavern.",
		["Onboarding.JoinMap"] = "Head to the map board and set out for Hollowmere.",
		["Onboarding.FirstLoot"] = "Search a public container. Breaking into homes makes you Red!",
		["Onboarding.Extract"] = "Reach an extraction point and hold still for 8 seconds.",
		["Onboarding.Done"] = "You know the basics. Try a contract on the board!",
		["Onboarding.Skipped"] = "Tutorial skipped. You can always reclaim the free kit at the Tavern.",
		["Contracts.Complete"] = "Contract complete: +{gold} gold.",
		["Sigils.None"] = "You have no Restoration Sigils.",
		["Sigils.Restored"] = "Your Restoration Sigil restored {count} item(s).",
		["Admission.RegionClosed"] = "That region isn't open yet.",
	}),
})
