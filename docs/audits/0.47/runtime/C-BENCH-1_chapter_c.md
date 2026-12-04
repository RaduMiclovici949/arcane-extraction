# C-BENCH-1: Chapter C benchmark (items, gear, economy, seams), Studio 2026-12-04

Build: `integration/update-0.47` merged C lanes (items ebdcb7b, economy, gear 5712416, seams). Flags on in Studio only: GearProgression, RareProvenance, EconomyVendors (all default off). Mock saves; every action through real remotes; materials obtained by real salvage at real stations. Checks: StyLua/Selene/luau-lsp clean, Lune 1006/1006. Output: no errors (only Studio DataStore/plugin noise).

## Results (raw)

- Socket: H.2 rune into T2 Ember Staff -> "A runestone fits only gear of its own tier." nothing changed; S.2 -> "Mintward Reach Runestone is set into Ember Staff.", rs=GDE.Runestone.S.2, gold -100, S.2 consumed, H.2 kept.
- Gear score equipped: socketed 3 vs plain 2 (+1 per socket).
- Unsocket: "The runestone crumbles as it leaves the socket.", rs nil, gold unchanged.
- Ghost Lantern equipped -> ContainerSense = 25.
- Appraise Epic Mana Pearl {mana=6}: "Appraised Mana Pearl for 10 gold.", report rarity Epic, fee 10, tradable true, merchantValue nil (gear never sells); item unchanged (r, s.mana=6).
- Rare flex: grant Val_TidecallerCrown -> RareFlex "Holder of the Divine Tidecaller's Crown (#E45DBF0E)" = pv.n E45DBF0E; nameplate TextLabel shows it; ShowRareFlex false -> nil; true -> back.
- Vendor047 Tavern: rotation-out offers "That's out of stock until the next delivery." (Ember Staff, Draught, Mana Pearl, Frostbite); in-stock robes with 0 Cloth -> "Not enough Cloth for this offer.", gold unchanged. Successful buy NOT proven in Studio (Tavern salvage gives no materials; needs Neighborhood salvage or material hook).
- Not yet: reroll (needs Neighborhood Enchanting Table), Nightshade noise (Map), masterwork (Neighborhood WS L2), cursed gear (after seams merge), announcement privacy (Map).
- Neighborhood: Cottage -> Townhouse, built EnchantingTable + WandWorkshop. Reroll without mats: "Rerolling needs 10 Essence, 2 Gem and 1000 gold." no change. With mats, at table, 3 rerolls of Epic Mana Pearl {mana6}: {crit3,damage3} / {speed3,healing3} / {search4,mana2}; total always 6, each <=6 (Epic cap), r Epic kept, trait nil, same uid; -3000 gold, -30 Essence, -6 Gem. Salvage at Workshop works (Silk Scarf -> 1 Gem 2 Cloth; Dried Mandrake -> Essence).
- Seam found: ShopService/ShopRotation stock uses os.time(), not Clock.now(), so DebugTimeOffset can't move the vendor rotation in Studio (0.46 behaviour; note only).
- Vendor buy (Tavern, in-stock window): salvage at Workbench, Armor_FirewovenRobe -> "Bought Firewoven Robe for 1100 gold. It's in your stash." gold -1100, Cloth 5->1, Essence 8->6 (one transaction).
- Cursed gear (GDE.Equipment.0061 Mintward Gatherer Brooch, real catalogue template): first equip refused "…is cursed: -8 max mana while equipped. Equip it again to accept the curse."; second equip accepted, MaxMana 100 -> 92; unequip -> 100; purify at Tavern: -400 gold, Essence -3, Bone -3, "The curse is lifted. The item is otherwise unchanged.", same uid, cleansed = true; re-equip MaxMana 100.

## Not run in Studio (covered by Lune tests)
- Nightshade noise -15 % and announcement privacy (map runs); masterwork projects (Neighborhood Workshop L2 + chronicle quest); cursed/runestone loot drops at 2 % (seeded LootRoll tests); boss pools (interface only, Chapter E).
- Shop rotation uses os.time(), so DebugTimeOffset cannot move vendor stock in Studio (0.46 behaviour, noted).

## Follow-up attempt (Nightshade in a map)
- A Ghost's cast is refused, so it makes no noise; noise comes only from accepted casts and break-ins.
- Gear can't be changed mid-run ("Can't equip: that isn't in your bag.").
- A break-in needs a lockpick in the bag ("You need a Lockpick (shop or loot)."), and the Studio grant hook only fills the stash.
- A Studio proof of the noise difference therefore needs a Tavern-packed run (lockpick + Nightshade Cloak packed). It is still open for H; the formula is pinned by the Gear047 tests.
- Seam for H: a Studio hook that grants into the run bag would make in-run item checks scriptable.
