--!strict
-- 0.48 WP09 accessibility data (flag Access048). Rules: Shared/Util/AccessRules.
-- Every number is [DEFAULT] (0.48 autonomous design) unless noted.

local Access = {}

-- PX06-49: independent volume groups. Each is a SoundGroup under
-- SoundService.AccessAudio (client, Util/AudioGroups); its volume is the
-- player's `Volume_<group>` setting.
Access.AudioGroups = table.freeze({ "Music", "Ambience", "Combat", "UI" })

-- Config/Feedback.Sounds slot prefix -> group. A slot not listed is "UI".
Access.SlotGroups = table.freeze({
	School = "Combat",
	Spell = "Combat",
	Tell = "Combat",
	Boss = "Combat",
	Hazard = "Combat",
	Event = "Ambience",
	Broom = "Ambience",
	Gather = "Ambience",
	Waygate = "Ambience",
	Craft = "UI",
	Enchant = "UI",
	Appraise = "UI",
	Research = "UI",
	Profession = "UI",
	Loot = "UI",
	Music = "Music",
})

-- PX06-43: Roblox's platform text size preference -> UI scale floor. The
-- player's own "Text and UI scale" still wins when it is larger.
Access.PlatformTextScale = table.freeze({
	Medium = 1,
	Large = 1.15,
	Larger = 1.3,
	Largest = 1.4,
})

-- PX06-55: reading pace multiplies how long timed, non-essential text stays
-- (captions, fixture clues). Essential instructions never time out at all.
Access.ReadingPace = table.freeze({ Standard = 1, Relaxed = 1.75, Extended = 2.5 })
Access.ReadSecondsPerWord = 0.3 -- a floor for long text: 200 words a minute
Access.ReadMinSeconds = 3

-- PX06-44: high contrast floors (text stroke and panel backgrounds).
Access.Contrast = table.freeze({ textStroke = 0.2, panelTransparency = 0.08 })

-- PX06-65: low-end presentation. At or below this Roblox graphics quality
-- level (1..10) decorative effects step down one level automatically
-- (Full -> Reduced -> Minimal) while "Adapt effects to this device" is on.
-- Critical cues are never reduced (FeedbackRules).
Access.LowEndQuality = 3
Access.EffectSteps = table.freeze({ "Full", "Reduced", "Minimal" })

-- PX06-68: device categories for the friction hook (WP12). Coarse on purpose.
Access.PhoneMaxAxis = 500 -- min viewport axis at or below this on touch = phone

-- PX06-34: four item quick slots, separate from spell slots. Each holds a
-- consumable EFFECT (the server picks the weakest scroll of it in the bag,
-- as the 0.46 Heal / Mend buttons did); "None" = empty slot.
Access.QuickEffects = table.freeze({ "None", "Heal", "Plate", "Mana", "Haste", "NaturalCleanse" })
Access.QuickSlots = 4

-- PX06-36: a consequential tap (Drop) needs a second tap within this window.
Access.ConfirmWindow = 3

-- PX06-42: readable fonts. Every Font used in src must be one of these
-- (tests/Access048); a decorative font may be added only for headings.
Access.ReadableFonts = table.freeze({ "Gotham", "GothamMedium", "GothamBold", "GothamBlack" })

-- PX06-52: one term per mechanic. `avoid` words must not appear in player
-- text (Config/Strings + Strings048) except the keys listed in `known`:
-- deviations that predate 0.48, kept for the Ui lane's copy pass (each is a
-- seam in docs/audits/0.48/ACCESS.md, never a new one).
Access.Glossary = table.freeze({
	table.freeze({
		term = "Waygate",
		avoid = table.freeze({ "portal", "extraction point", "exit gate", "extract point" }),
		known = table.freeze({ "Onboarding.Extract" }),
	}),
	table.freeze({
		term = "Arcane Watch / Watch",
		avoid = table.freeze({ "cops", "policeman", "policemen" }),
		known = table.freeze({}),
	}),
	table.freeze({
		term = "Red (crime status)",
		avoid = table.freeze({ "criminal status", "outlaw", "wanted status" }),
		known = table.freeze({}),
	}),
	table.freeze({
		term = "health",
		avoid = table.freeze({ "hit points", "hitpoints" }),
		known = table.freeze({}),
	}),
	table.freeze({
		term = "mana",
		avoid = table.freeze({ "magic points", "magicka" }),
		known = table.freeze({}),
	}),
	table.freeze({
		term = "stash",
		avoid = table.freeze({ "backpack", "storage chest" }),
		known = table.freeze({}),
	}),
	table.freeze({
		term = "Dodge",
		avoid = table.freeze({ "dash roll", "evade roll" }),
		known = table.freeze({}),
	}),
	table.freeze({
		term = "gear score",
		avoid = table.freeze({ "power score", "power level" }),
		known = table.freeze({}),
	}),
})

return table.freeze(Access)
