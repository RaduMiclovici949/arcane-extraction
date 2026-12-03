--!strict
-- Squad conveniences (0.46 WP14: FD42.23 / WS.41 / CAT.q.4 cooperative quest
-- credit, FD42.54.a loot requests, M11.3 team duels). Data only.
--   CoopRange      : a squadmate is "present" for shared quest credit when
--                    alive and this close to the player who produced the
--                    evidence, at the authoritative event time [DEFAULT]
--                    (0.46 autonomous design)
--   LootRequest    : kinds a player may ask teammates for (no item ids: the
--                    client names a category only) and the per-player cooldown
--                    [DEFAULT] (0.46 autonomous design)
--   TeamDuelSizes  : 1v1 plus squad-vs-squad 2v2 / 3v3 at the Dueling Grounds

return table.freeze({
	CoopRange = 150,
	LootRequest = table.freeze({
		Kinds = table.freeze({
			Healing = "healing",
			Mana = "mana",
			Armor = "armor plates",
			Wand = "a wand",
			Robe = "a robe",
			Trinket = "a trinket",
			Spell = "a spell tome",
			Tool = "a lockpick or tool",
			Bag = "bag space",
		}),
		CooldownSeconds = 10,
		ShowSeconds = 20,
	}),
	TeamDuelSizes = table.freeze({ 2, 3 }),
})
