--!strict
-- Gear traits (UPDATE_0.2 WP2): what a wand, trinket or armor does beyond
-- its tier. An item template names its trait (`trait = "OakWand"`); an item
-- INSTANCE may carry its own `trait` (rerolled at the Enchanting Table,
-- WP5), which wins. GearService adds up the traits of everything equipped
-- using the rules in Config/GearStats.
--
--   slot : which kind of gear it belongs to (Enchanting rerolls within slot + tier)
--   tier : the tier it belongs to
--   mods : stat changes, keys from Config/GearStats

export type Trait = {
	displayName: string,
	description: string,
	slot: "Wand" | "Trinket" | "Armor",
	tier: number,
	mods: { [string]: any },
	boss: string?, -- 0.47 E (FA-0.47-06): a boss piece trait (Config/BossGear047; never rerolled)
	crafted: boolean?, -- 0.47 F: a crafted piece's fixed trait (Config/CraftedGear047F; never rerolled)
	school: string?, -- 0.47 F: its spell modifiers act only on spells of this element (Util/Modifiers)
}

local Traits: { [string]: Trait } = {
	-- Wands (§2.1)
	OakWand = {
		displayName = "Long Reach",
		description = "+15% projectile range",
		slot = "Wand",
		tier = 1,
		mods = { projectileRange = 1.15 },
	},
	WillowWand = {
		displayName = "Thrifty",
		description = "-10% mana cost",
		slot = "Wand",
		tier = 1,
		mods = { manaCost = 0.9 },
	},
	ApprenticeFocus = {
		displayName = "Focus",
		description = "+10 max mana",
		slot = "Wand",
		tier = 1,
		mods = { maxMana = 10 },
	},
	EmberStaff = {
		displayName = "Kindling",
		description = "Fire spells also burn 6 dmg/s for 3s",
		slot = "Wand",
		tier = 2,
		mods = { fireBurnDps = 6, fireBurnSeconds = 3 },
	},
	FrostbiteWand = {
		displayName = "Frostbite",
		description = "Slows from Frost spells are 20% stronger",
		slot = "Wand",
		tier = 2,
		mods = { frostSlowBonus = 0.2 },
	},
	QuickwoodWand = {
		displayName = "Quick",
		description = "-10% cooldowns",
		slot = "Wand",
		tier = 2,
		mods = { cooldown = 0.9 },
	},
	HealersBranch = {
		displayName = "Mending",
		description = "Heals +25%",
		slot = "Wand",
		tier = 2,
		mods = { healPower = 1.25 },
	},
	StormcallerRod = {
		displayName = "Conductor",
		description = "Storm chains hit +1 target",
		slot = "Wand",
		tier = 3,
		mods = { chainJumps = 1 },
	},
	ShadowthornWand = {
		displayName = "Ambush",
		description = "+30% damage on your first spell within 3s of turning Red or leaving invisibility",
		slot = "Wand",
		tier = 3,
		mods = { ambush = 0.3 },
	},
	Bonewand = {
		displayName = "Soul Drinker",
		description = "Killing a player or guard restores 15 mana",
		slot = "Wand",
		tier = 3,
		mods = { killMana = 15 },
	},
	ArchmagesStaff = {
		displayName = "Archmage",
		description = "+15% spell damage",
		slot = "Wand",
		tier = 4,
		mods = { spellDamage = 1.15 },
	},
	VoidScepter = {
		displayName = "Void",
		description = "Your spells ignore the first shield they hit",
		slot = "Wand",
		tier = 4,
		mods = { ignoreShield = true },
	},

	-- Trinkets (§2.2)
	ThiefsRing = {
		displayName = "Light Touch",
		description = "Break-ins take 15% less time",
		slot = "Trinket",
		tier = 1,
		mods = { breakInTime = 0.85 },
	},
	CatsEyeRing = {
		displayName = "Cat's Eye",
		description = "Containers within 15 studs glow",
		slot = "Trinket",
		tier = 1,
		mods = { containerSense = 15 },
	},
	RabbitsFoot = {
		displayName = "Lucky",
		description = "+3% chance of Pristine condition",
		slot = "Trinket",
		tier = 1,
		mods = { pristineChance = 0.03 },
	},
	FeatherCharm = {
		displayName = "Featherweight",
		description = "No fall damage",
		slot = "Trinket",
		tier = 1,
		mods = { noFallDamage = true },
	},
	QuickFingersRing = {
		displayName = "Quick Fingers",
		description = "Containers search 15% faster",
		slot = "Trinket",
		tier = 2,
		mods = { searchTime = 0.85 },
	},
	ManaPearl = {
		displayName = "Deep Well",
		description = "+15 max mana",
		slot = "Trinket",
		tier = 2,
		mods = { maxMana = 15 },
	},
	WardStone = {
		displayName = "Warding",
		description = "Regenerate 1 armor plate every 30s out of combat",
		slot = "Trinket",
		tier = 2,
		mods = { plateRegen = 30 },
	},
	MerchantsCoin = {
		displayName = "Haggler",
		description = "+5% sell price",
		slot = "Trinket",
		tier = 2,
		mods = { sellPrice = 1.05 },
	},
	RunnersAnklet = {
		displayName = "Swift",
		description = "+8% walk speed",
		slot = "Trinket",
		tier = 2,
		mods = { walkSpeed = 1.08 },
	},
	-- 0.47 C02: retuned (inert since 0.45 removed the Ghost timer). A wider
	-- container glow than Cat's Eye; it changes nothing about Ghost or Red
	-- time. [DEFAULT] (0.47 autonomous design)
	GhostLantern = {
		displayName = "Spirit Light",
		description = "Containers within 25 studs glow",
		slot = "Trinket",
		tier = 3,
		mods = { containerSense = 25 },
	},
	LuckyClover = {
		displayName = "Fortune",
		description = "+25% chance for Epic/Legendary rarity rolls",
		slot = "Trinket",
		tier = 3,
		mods = { rareLuck = 0.25 },
	},
	StormBottleCharm = {
		displayName = "Tailwind",
		description = "Broom speed +10%",
		slot = "Trinket",
		tier = 3,
		mods = { broomSpeed = 1.1 },
	},
	PhoenixCharm = {
		displayName = "Last Stand",
		description = "Once per run, a lethal hit leaves you at 1 HP",
		slot = "Trinket",
		tier = 4,
		mods = { lastStand = true },
	},
	CollectorsMonocle = {
		displayName = "Appraiser",
		description = "See the rarity color of items inside containers before searching",
		slot = "Trinket",
		tier = 4,
		mods = { monocle = true },
	},

	-- Armor (§2.3)
	ShadowCloak = {
		displayName = "Shadowed",
		description = "Break-ins 20% faster",
		slot = "Armor",
		tier = 1,
		mods = { breakInTime = 0.8 },
	},
	RunnersGarb = {
		displayName = "Light",
		description = "+8% walk speed",
		slot = "Armor",
		tier = 1,
		mods = { walkSpeed = 1.08 },
	},
	PaddedVest = {
		displayName = "Heavy",
		description = "-10% walk speed",
		slot = "Armor",
		tier = 1,
		mods = { walkSpeed = 0.9 },
	},
	Firewoven = {
		displayName = "Firewoven",
		description = "Burn damage -50%",
		slot = "Armor",
		tier = 2,
		mods = { burnTaken = 0.5 },
	},
	Frostweave = {
		displayName = "Frostweave",
		description = "Slows on you -50%",
		slot = "Armor",
		tier = 2,
		mods = { slowResist = 0.5 },
	},
	ThiefsLeathers = {
		displayName = "Nimble",
		description = "Containers search 15% faster",
		slot = "Armor",
		tier = 2,
		mods = { searchTime = 0.85 },
	},
	Stormguard = {
		displayName = "Grounded",
		description = "Storm damage -30%",
		slot = "Armor",
		tier = 3,
		mods = { stormTaken = 0.7 },
	},
	-- 0.47 C02: retuned (inert since 0.45). Quieter break-ins, casts and
	-- footsteps (NoiseService; capped by Config/StatCaps noiseReduction). It
	-- does not shorten Red or reward idling as a Ghost. [DEFAULT] (0.47
	-- autonomous design)
	Nightshade = {
		displayName = "Muffled",
		description = "Your break-ins, spells and footsteps make 15% less noise",
		slot = "Armor",
		tier = 3,
		mods = { noiseReduction = 0.15 },
	},
	WardensPlate = {
		displayName = "Bulwark",
		description = "-15% walk speed",
		slot = "Armor",
		tier = 3,
		mods = { walkSpeed = 0.85 },
	},
	Celestial = {
		displayName = "Celestial",
		description = "+20 max mana",
		slot = "Armor",
		tier = 4,
		mods = { maxMana = 20 },
	},
	PhoenixRaiment = {
		displayName = "Rekindle",
		description = "Heal 15 HP each time a plate breaks",
		slot = "Armor",
		tier = 4,
		mods = { plateBreakHeal = 15 },
	},
	Shadowmaster = {
		displayName = "Shadowmaster",
		description = "Break-ins 30% faster, containers 20% faster",
		slot = "Armor",
		tier = 4,
		mods = { breakInTime = 0.7, searchTime = 0.8 },
	},
}

-- 0.47 E closure (FA-0.47-06): the 32 boss piece traits and their Witnessed
-- variants. Their mechanics are not stat mods: BossGearService runs them
-- (Config/BossGear047 trigger + effects, Util/BossGearRules).
local BossGear047 = require(script.Parent.BossGear047)
for id, def in BossGear047.Traits do
	assert(Traits[id] == nil, `Boss trait {id} collides with a gear trait`)
	Traits[id] = {
		displayName = def.displayName,
		description = def.description,
		slot = def.slot,
		tier = def.tier,
		mods = {},
		boss = def.boss,
	}
end

-- 0.47 F (lane F-items): the fixed traits of the crafted equipment
-- (Config/CraftedGear047F, bible values); never offered by a reroll.
local CraftedGear047F = require(script.Parent.CraftedGear047F)
for id, def in CraftedGear047F do
	assert(Traits[id] == nil, `Crafted trait {id} collides with a gear trait`)
	Traits[id] = {
		displayName = def.displayName,
		description = def.description,
		slot = def.slot,
		tier = def.tier,
		mods = table.clone(def.mods),
		crafted = true,
		school = def.school,
	}
end

local GearStats = require(script.Parent.GearStats)
for id, trait in Traits do
	for key in trait.mods do
		assert(GearStats.Rules[key], `Trait {id} uses unknown stat {key}`)
	end
	table.freeze(trait.mods)
	table.freeze(trait)
end

return table.freeze(Traits)
