"""0.47 Chapter C01: item identity union audit and the playable candidate catalogue.

    python -I tools/audit/items047.py gen   --bible <bible root> [--repo .]
    rojo sourcemap default.project.json -o sourcemap.json
    lune run tools/audit/items047 <scratch>/items.json
    python -I tools/audit/items047.py audit --bible <bible root> --runtime <scratch>/items.json [--repo .]

`gen` writes the runtime side (re-run it only to rebuild from the bible, then
run StyLua on src):
  src/shared/Config/Items/Catalog047.luau   item templates for the candidate
      items live systems reference (district pools, acquisition sources, kit
      templates), adapted to the runtime item model
  src/shared/Config/DistrictPoolItems.luau  every candidate pool entry with its
      candidate weight (LootTables.DistrictPools binds the live ones)
  src/shared/Config/ItemSeams047.luau       referenced candidates the runtime
      can't support yet, each with an owner chapter and the reason

`audit` writes docs/audits/0.47/C/ITEMS.csv and the generated block of ITEMS.md: the exact identity
union of the 0.46 runtime baseline (docs/audits/0.46/entities/items.json, 384
rows incl. 9 retired fish), the live runtime (a Lune dump of Config/Items),
the 1500 curated candidates and the 44 name aliases. It exits 1 if a brief
fact does not reproduce, a legacy id is missing or a reference is unresolved.
Generated items (tomes, spell scrolls, lore, cosmetics, blueprints) are never
counted as curated. The bible archive is untrusted data: read as JSON/CSV only.
"""
import argparse
import collections
import csv
import json
import re
import sys
from pathlib import Path

C_DATA = 'Chapters/0.47C_Equipment_and_Economy/Data'
B_DATA = 'Chapters/0.47B_Expeditions_Loot_and_Extraction/Data'
OUT = 'docs/audits/0.47/C'
REGION_TIER = {'H': 1, 'S': 2, 'M': 3, 'A': 4}
DEFAULT = '[DEFAULT] (0.47 autonomous design)'

# ---------------------------------------------------------------------------
# Runtime model the candidates are adapted to (read from src/, kept small).

# Gear value by tier: the inherited Config/Items/Gear curve (gear never sells).
GEAR_VALUE = {1: 30, 2: 120, 3: 400, 4: 1200}

# Candidate fixed-trait stat -> (Config/GearStats key, good direction).
# Only stats a runtime trait already implements; the rest are C02 seams.
STAT = {
    'projectile_range_pct': ('projectileRange', 1),
    'mana_cost_pct': ('manaCost', -1),
    'cooldown_pct': ('cooldown', -1),
    'damage_pct': ('spellDamage', 1),
    'healing_pct': ('healPower', 1),
    'mana_flat': ('maxMana', 1),
    'container_detection_studs': ('containerSense', 1),
    'search_duration_pct': ('searchTime', -1),
    'ground_speed_pct': ('walkSpeed', 1),
}
# Mult stats whose GOOD direction is below 1 (Config/GearStats)
LOWER_IS_BETTER = {'manaCost', 'cooldown', 'searchTime', 'breakInTime', 'burnTaken', 'stormTaken'}
# Traits the gear agent (C02) is repairing: never bind new gear to them
INERT = {'GhostLantern', 'Nightshade'}

# Candidate material name -> Config/Crafting base material (the stash count
# a Material item becomes at home, like Material_Essence). Checked on the
# last word first, then the whole name. No match = seam F.
MATERIAL_WORDS = [
    ('Essence', ['Null Ink', 'Resonator Chip', 'Memory Foil', 'Voidglass', 'Mirror Sliver']),
    ('Bone', ['Bone Shard', 'Bone Dust', 'Bone', 'Ivory']),
    ('Gem', ['Pearl', 'Starshard', 'Ancient Crystal', 'Gem']),
    ('Glass', ['Glass', 'Mica', 'Crystal', 'Quartz', 'Prism', 'Lens Dust', 'Lens Grit', 'Shard', 'Flake',
               'Ceramic', 'Porcelain']),
    ('Metal', ['Shaving', 'Alloy', 'Lead', 'Brass', 'Rivet', 'Steel', 'Iron', 'Bronze', 'Copper', 'Gold',
               'Filings', 'Slag', 'Ore', 'Scale', 'Wire', 'Blank', 'Silver Leaf']),
    ('Wood', ['Oak', 'Resin', 'Pitch Lump', 'Charcoal Heart', 'Wax', 'Tallow', 'Cork', 'Grease', 'Glue',
              'Lacquer', 'Willow Bast', 'Reed Pith', 'Coal']),
    ('Cloth', ['Fiber', 'Flax', 'Thread', 'Silk', 'Cloth', 'Felt', 'Batting', 'Twine', 'Cord', 'Braid', 'Twist',
               'Floss', 'Husk', 'Chaff', 'Packing Reed', 'Vellum', 'Parchment', 'Leather', 'Scrap', 'Filament',
               'Gasket']),
]

# Utility families (by the last two words of the name) -> runtime consumable,
# or the chapter that owns the missing mechanic.
UTILITY = {
    'Focus Draught': ('Mana', None),
    'Repair Paste': ('Plate', None),
    'Mending Tonic': ('Heal', None),
    'Survey Chalk': (None, ('D', 'owner-only route marks need an exploration marker system (no runtime equivalent)')),
    'Warmth Elixir': (None, ('E', 'weather / natural cold damage is not a runtime damage type yet')),
    'Clarity Tea': (None, ('E', 'environmental debuffs (dust, spores) are not runtime statuses yet')),
    'Appraisal Lens': (None, ('C', 'appraisal of unidentified collectibles belongs to C03 (economy)')),
    'Fishing Bait': (None, ('F', 'fishing stays retired (founder FA-0.47-09): ACCEPTED_BLOCKED, never built or substituted')),
    'Signal Chalk': (None, ('D', 'private route markers need an exploration marker system')),
    'Inspection Lens': (None, ('D', 'cargo seal inspection needs a D quest / site interaction')),
    'Witness Strip': (None, ('F', 'research specimen temperature records belong to F research')),
    'Alignment Plumb': (None, ('D', 'maintenance anchor orientation needs a D site interaction')),
}
# Consumable amounts by rarity [DEFAULT]; the bible's explicit numbers win.
MANA = {'Common': 12, 'Uncommon': 25, 'Rare': 40}
HEAL = {'Common': 24, 'Uncommon': 35, 'Rare': 50}
EXPLICIT = {'GDE.Utility.0012': 12, 'GDE.Utility.0018': 24}
CONSUMABLE_VALUE = {'Common': 8, 'Uncommon': 15, 'Rare': 25}  # x tier [DEFAULT]


def lua_str(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'


def load_bible(bible):
    root = Path(bible)
    items = json.loads((root / C_DATA / 'Items_1500.json').read_text(encoding='utf-8'))
    aliases = json.loads((root / C_DATA / 'Item_Name_Aliases_44.json').read_text(encoding='utf-8'))
    pools = json.loads((root / B_DATA / 'New_Loot_Pools_120.json').read_text(encoding='utf-8'))
    return items, aliases, pools


def read_csv(path):
    with open(path, encoding='utf-8', newline='') as f:
        return list(csv.DictReader(f))


def references(repo):
    """Candidate ids the live systems name: district pools, sources, kits."""
    pool = collections.defaultdict(set)
    for row in read_csv(repo / 'docs/audits/0.47/B/POOLS.csv'):
        for item in row['candidate_item_ids'].split():
            pool[item].add(row['pool_id'])
    source = {}
    for row in read_csv(repo / 'docs/audits/0.47/B/ACQUISITION.csv'):
        source[row['item_id']] = row['source_id']
    kit = collections.defaultdict(set)
    text = (repo / 'src/shared/Config/KitTemplates.luau').read_text(encoding='utf-8')
    for kit_id, body in re.findall(r'id = "(GDE\.Kit\.[^"]+)".*?bibleItems = \{([^}]*)\}', text, re.S):
        for item in re.findall(r'"([^"]+)"', body):
            kit[item].add(kit_id)
    return pool, source, kit


def sourced(repo):
    """0.47 C seams: catalogue items that have a live source, so they are not
    sourcePending. Cursed gear (Config/CursedEquipment, every entry, including
    the craft-only ones no pool names) drops from the `CursedGear` loot pool;
    items a 0.47 vendor offer sells (Config/Shops Vendor047) are bought; 0.47 E
    seams (OB-E-12): items a supply caravan sells (Config/Caravans047 stock) are
    bought from it."""
    cursed = set(re.findall(r'\{ "(GDE\.Equipment\.\d+)", "\w+"',
                            (repo / 'src/shared/Config/CursedEquipment.luau').read_text(encoding='utf-8')))
    shops = (repo / 'src/shared/Config/Shops.luau').read_text(encoding='utf-8')
    vendor = set(re.findall(r'templateId = "(GDE\.[^"]+)"', shops.partition('local vendorTavern')[2]))
    # 0.47 E closure (OB-E-20): BEGIN site-counter block. Items an authored
    # site counter (Config/SiteCounters047) sells are bought there.
    counters = (repo / 'src/shared/Config/SiteCounters047.luau').read_text(encoding='utf-8')
    vendor |= set(re.findall(r'item = "(GDE\.[^"]+)", price = \d+', counters))
    # END site-counter block
    caravans = (repo / 'src/shared/Config/Caravans047.luau').read_text(encoding='utf-8')
    for stock in re.findall(r'\{ ("GDE\.[^}]*) \},\s*"GDE\.Event', caravans):
        vendor |= set(re.findall(r'"(GDE\.[^"]+)"', stock))
    # 0.47 D03: the district pools of the exploration batch roll at physical
    # sockets (Config/Exploration047 Districts), so their bound items are live
    explore = (repo / 'src/shared/Config/Exploration047.luau').read_text(encoding='utf-8')
    districts = re.search(r'local districts: \{ string \} = \{([^}]*)\}', explore)
    live = set(re.findall(r'"([HSMA]\.D\d\d)"', districts.group(1))) if districts else set()
    pools = (repo / 'src/shared/Config/DistrictPoolItems.luau').read_text(encoding='utf-8')
    explored = set()
    for pool, body in re.findall(r'\["GDE\.Pool\.([HSMA]\.D\d\d)\.\w+"\] = \{(.*?)\n\t\}', pools, re.S):
        if pool in live:
            explored |= {i for i, c in re.findall(r'id = "([^"]+)", weight = \d+(, condition = "\w+")?', body) if not c}
    # 0.47 F recipes: outputs of live bible recipes (Config/Recipes047F
    # LiveOutputs; Config/Items clears their sourcePending at load) are crafted
    recipes_path = repo / 'src/shared/Config/Recipes047F.luau'
    if recipes_path.exists():
        body = recipes_path.read_text(encoding='utf-8').partition('local liveOutputs')[2]
        vendor |= set(re.findall(r'"(GDE\.[^"]+)"', body))
    return cursed, vendor, explored


def runtime_traits(repo):
    """Config/Traits: id -> (slot, tier, mods) (regex over the data file)."""
    text = (repo / 'src/shared/Config/Traits.luau').read_text(encoding='utf-8')
    traits = {}
    for tid, body in re.findall(r'\n\t(\w+) = \{(.*?)\n\t\},', text, re.S):
        slot = re.search(r'slot = "(\w+)"', body)
        tier = re.search(r'tier = (\d)', body)
        mods = re.search(r'mods = \{(.*?)\}', body, re.S)
        if not (slot and tier and mods):
            continue
        parsed = {}
        for key, value in re.findall(r'(\w+) = ([^,}]+)', mods.group(1)):
            value = value.strip()
            parsed[key] = True if value == 'true' else float(value)
        traits[tid] = (slot.group(1), int(tier.group(1)), parsed)
    return traits


def valuable_bands(repo):
    """(tier, rarity) -> (min, max) goldValue of the inherited valuables."""
    text = (repo / 'src/shared/Config/Items/Valuables.luau').read_text(encoding='utf-8')
    bands = collections.defaultdict(list)
    for tier, gold, rarity in re.findall(r'tier = (\d),\s*goldValue = (\d+),\s*rarity = "(\w+)"', text):
        bands[(int(tier), rarity)].append(int(gold))
    return {k: (min(v), max(v)) for k, v in bands.items()}


def good(mod, value):
    if value is True:
        return True
    if mod in LOWER_IS_BETTER:
        return value < 1
    return value > 1 if mod in {'projectileRange', 'spellDamage', 'healPower', 'walkSpeed', 'broomSpeed',
                                'sellPrice'} else value > 0


def pick_trait(item, traits):
    """Closest runtime trait: same slot, same tier first, else a lower tier
    (never a higher one: no T4 power at T1 gear score), never an inert one."""
    stats = item['stats']
    slot, tier = stats['slot'], int(item['tier'])
    fixed = stats.get('fixed_trait') or {}
    # the beneficial stats are the primary ones; the others are the trade-off
    wanted = []
    for key, value in fixed.items():
        if key not in STAT:
            continue
        mod, direction = STAT[key]
        if value * direction > 0:
            wanted.append((key, mod))
    for key, mod in wanted:
        for want_tier in range(tier, 0, -1):
            hits = sorted(t for t, (s, tt, mods) in traits.items()
                          if s == slot and tt == want_tier and t not in INERT and mod in mods and good(mod, mods[mod]))
            if hits:
                return hits[0], key, want_tier == tier
    return None, (wanted[0][0] if wanted else ','.join(fixed) or '-'), False


def material_base(name):
    for base, words in MATERIAL_WORDS:
        for word in words:
            if name.endswith(word):
                return base
    for base, words in MATERIAL_WORDS:
        for word in words:
            if re.search(r'\b' + re.escape(word) + r'\b', name):
                return base
    return None


def utility_family(name):
    for family in UTILITY:
        if name.endswith(family):
            return family
    return None


def adapt(item, traits, bands):
    """(template dict, None) or (None, (owner, reason))."""
    cat = item['category']
    tier = int(item['tier'])
    rarity = item['rarity']
    base = {'id': item['id'], 'displayName': item['name'], 'tier': tier, 'rarity': rarity}
    if cat == 'equipment':
        stats = item['stats']
        slot = stats['slot']
        if slot == 'Broom':
            return None, ('C', 'brooms are BroomService unlocks, not bag items; a broom item slot is C02 (gear)')
        trait, key, exact = pick_trait(item, traits)
        t = dict(base, kind=slot, goldValue=GEAR_VALUE[tier])
        if slot == 'Armor':
            t['plates'] = tier
        if trait:
            t['trait'] = trait
        t['_note'] = (f'trait {trait} ({key}{"" if exact else ", lower-tier trait"})' if trait
                      else f'plain (candidate trait {key}: C02 seam)')
        return t, None
    if cat in ('valuable', 'flex'):
        if rarity in ('Mythical', 'Divine'):
            return None, ('C', 'Mythical / Divine collectibles stay the 8 FD46-02 jackpot items; rare flex, anomaly '
                               'caches and provenance are C03 (economy) / E')
        lo, hi = bands[(tier, rarity)]
        t = dict(base, kind='Valuable', goldValue=min(hi, max(lo, int(item['gold_value']))))
        if int(item.get('inventory_slots') or 1) >= 2:
            t['slots'] = 2
        t['_note'] = f'value {item["gold_value"]} -> {t["goldValue"]} (inherited {tier}/{rarity} band {lo}-{hi})'
        return t, None
    if cat == 'material':
        mat = material_base(item['name'])
        if not mat:
            return None, ('F', 'no inherited base material fits; a named-material recipe is F (crafting)')
        t = dict(base, kind='Material', goldValue=0, materialId=mat)
        t['_note'] = f'becomes 1 {mat} at home'
        return t, None
    if cat == 'utility':
        family = utility_family(item['name'])
        if family in FIELD_KIT:  # 0.47 E closure field kit (block below gen's helpers)
            return field_kit(item, base, family), None
        effect, seam = UTILITY.get(family, (None, ('D', 'no runtime equivalent')))
        if not effect:
            return None, seam
        value = CONSUMABLE_VALUE[rarity] * tier
        if effect == 'Mana':
            cons = {'effect': 'Mana', 'amount': EXPLICIT.get(item['id'], MANA[rarity]), 'castTime': 0.8}
        elif effect == 'Plate':
            cons = {'effect': 'Plate', 'amount': 1, 'castTime': 3}
        else:
            cons = {'effect': 'Heal', 'amount': EXPLICIT.get(item['id'], HEAL[rarity]), 'castTime': 0.5,
                    'overTime': True}
        t = dict(base, kind='Consumable', goldValue=value, consumable=cons)
        t['_note'] = f'{effect} {cons["amount"]}'
        return t, None
    if cat == 'furniture':
        return None, ('F', 'placeable furniture is F (housing: Config/Furniture + DecorService)')
    if cat == 'key':
        return None, ('D', 'quest-bound permits are D (quests)')
    if cat == 'boss':
        return None, ('E', 'boss rewards are E (bosses)')
    return None, ('H', 'unknown category')


def lua_value(v):
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, str):
        return lua_str(v)
    if isinstance(v, float) and v.is_integer():
        return str(int(v))
    if isinstance(v, dict):
        return '{ ' + ', '.join(f'{k} = {lua_value(x)}' for k, x in v.items()) + ' }'
    return str(v)


FIELD_ORDER = ['id', 'kind', 'displayName', 'tier', 'goldValue', 'rarity', 'trait', 'plates', 'materialId', 'slots',
               'consumable', 'dropPool']
CURSED_POOL = 'CursedGear'  # Config/LootTables extras (0.47 C seams)


# ===========================================================================
# 0.47 E closure (OB-E-15 / OB-D-02): the field kit. BEGIN field-kit block.
# The utility families whose mechanic now exists (Config/FieldKit047,
# FieldKitService, SiteToolService) become templates instead of seams. Kept
# apart from every other block of this generator (parallel lanes).
#   Warmth Elixir  -> Consumable NaturalWard (bible environment_resist_pct)
#   Clarity Tea    -> Consumable NaturalCleanse (bible cleanse_minor)
#   Survey Chalk / Signal Chalk -> Consumable RouteMark (bible mark_route)
#   Inspection Lens / Alignment Plumb -> Tool with siteTool (never used up)
# The bible effect's amount / duration / cooldown are kept; the hazard class
# comes from natural_hazard_id (SP.Hazard.cold -> cold, spore_dust -> dust,
# else weather / environment). castTime and HarborSignalChalk's gate are
# [DEFAULT] (0.47 autonomous design).
FIELD_KIT = {
    'Warmth Elixir': 'NaturalWard',
    'Clarity Tea': 'NaturalCleanse',
    'Survey Chalk': 'RouteMark',
    'Signal Chalk': 'RouteMark',
    'Inspection Lens': 'CargoSeal',
    'Alignment Plumb': 'AnchorPlumb',
}
FIELD_KIT_CAST = 0.5  # seconds to drink a ward / cleanse [DEFAULT]
FIELD_KIT_MARK_COOLDOWN = 5  # chalk without a bible effect (HarborSignalChalk) [DEFAULT]
FIELD_ORDER.append('siteTool')


def field_kit(item, base, family):
    kind = FIELD_KIT[family]
    value = CONSUMABLE_VALUE[item['rarity']] * int(item['tier'])
    if kind in ('CargoSeal', 'AnchorPlumb'):
        t = dict(base, kind='Tool', goldValue=value, siteTool=kind)
        t['_note'] = f'site tool {kind}'
        return t
    effect = item.get('effect') or {}
    hazard = effect.get('natural_hazard_id')
    if kind == 'NaturalWard':
        cons = {'effect': kind, 'amount': int(effect['amount']), 'castTime': FIELD_KIT_CAST,
                'duration': int(effect['duration_seconds']), 'hazardClass': 'cold' if hazard == 'SP.Hazard.cold'
                else 'weather', 'cooldown': int(effect['cooldown_seconds'])}
    elif kind == 'NaturalCleanse':
        cons = {'effect': kind, 'amount': int(effect['amount']), 'castTime': FIELD_KIT_CAST,
                'hazardClass': 'dust' if hazard == 'SP.Hazard.spore_dust' else 'environment',
                'cooldown': int(effect['cooldown_seconds'])}
    else:
        cons = {'effect': kind, 'amount': 1, 'castTime': 0, 'duration': int(effect.get('duration_seconds') or 0),
                'cooldown': int(effect.get('cooldown_seconds') or FIELD_KIT_MARK_COOLDOWN)}
        if effect.get('visited_site_required'):
            cons['anchorOnly'] = True
        if 'owner/squad' in (item.get('use') or ''):  # OB-E-19: the bible shares it with the squad
            cons['squad'] = True
    t = dict(base, kind='Consumable', goldValue=value, consumable=cons)
    t['_note'] = f'{kind} {cons["amount"]}'
    return t
# END field-kit block (0.47 E closure)
# ===========================================================================


def gen(args):
    repo = Path(args.repo)
    items, _aliases, pools = load_bible(args.bible)
    by_id = {i['id']: i for i in items}
    pool_refs, source_refs, kit_refs = references(repo)
    traits = runtime_traits(repo)
    bands = valuable_bands(repo)
    cursed, vendor, explored = sourced(repo)
    wanted = sorted(set(pool_refs) | set(source_refs) | set(kit_refs) | cursed)
    templates, seams = [], {}
    existing = {'H.I2', 'S.I2', 'M.I2', 'A.I2'}  # regional catalog items, already runtime
    # 0.47 F housing: curated furniture templates come from Config/Furniture047
    # (Config/Furniture.Items047), never from this generator or a seam
    existing |= set(re.findall(r'id = "([^"]+)",\s*name = "[^"]*",\s*category = "furniture"',
                               (repo / 'src/shared/Config/Furniture047.luau').read_text(encoding='utf-8')))
    special = special047_ids(Path(args.bible), by_id, set(wanted))  # special047: templated in Items/Special047
    # 0.47 F (lane F-items, tools/audit/items047f.py): templated in Items/Crafted047F
    crafted_path = repo / 'src/shared/Config/Items/Crafted047F.luau'
    crafted047f = set(re.findall(r'id = "([^"]+)"', crafted_path.read_text(encoding='utf-8')))         if crafted_path.exists() else set()
    for item_id in wanted:
        if item_id in existing or item_id in special:  # special047
            continue
        if item_id in crafted047f:  # 0.47 F items lane: templated in Items/Crafted047F
            continue
        template, seam = adapt(by_id[item_id], traits, bands)
        if template and item_id in cursed:
            assert template['kind'] in ('Wand', 'Trinket', 'Armor'), item_id
            template['dropPool'] = CURSED_POOL
            template['_sourced'] = True
        elif template and (item_id in vendor or item_id in explored):
            template['_sourced'] = True
        if template:
            templates.append(template)
        else:
            seams[item_id] = (by_id[item_id]['category'], *seam)

    lines = [
        '--!strict',
        '-- 0.47 C01: runtime templates for the curated candidate items that live',
        '-- systems already name (Config/DistrictPoolItems, Config/AcquisitionSources,',
        '-- Config/KitTemplates bibleItems), adapted to the inherited item model.',
        '-- Generated by tools/audit/items047.py gen; ids are the bible ids and are',
        '-- stable from here on (they can be in saves): edit rows, never rename them.',
        '--   gear       : slot + tier, plates = tier, value = the tier gear value,',
        '--                trait = the closest existing Config/Traits trait of the same',
        '--                slot and the same or a LOWER tier (none if no trait does what',
        '--                the candidate does: its own trait is a C02 seam)',
        '--   valuables  : no theme (themed container rolls are unchanged), value',
        '--                clamped into the inherited tier x rarity band',
        '--   materials  : become 1 base material at home (Config/Crafting.Materials)',
        '--   consumables: Mana / Plate / Heal (Config/Items/Types)',
        f'-- {DEFAULT}: every number above.',
        '-- sourcePending: no live acquisition yet (district pools roll only at sockets',
        '-- that name them; sources are pending), so the item stays out of the',
        '-- Grimoire. The chapter that makes a source live clears it and bumps the',
        '-- Grimoire chapter version. Unsupported candidates: Config/ItemSeams047.',
        '-- 0.47 C seams (docs/audits/0.47/C/SEAMS.md): cursed gear (Config/CursedEquipment)',
        f'-- drops from the {CURSED_POOL} loot pool and items a Shops.Vendor047 offer sells',
        '-- are bought, so neither is sourcePending (both are Grimoire entries).',
        '',
        'local Types = require(script.Parent.Types)',
        '',
        'local items: { Types.ItemTemplate } = {',
    ]
    order = {'Wand': 0, 'Trinket': 1, 'Armor': 2, 'Valuable': 3, 'Material': 4, 'Consumable': 5, 'Tool': 6}
    for t in sorted(templates, key=lambda t: (order[t['kind']], t['tier'], t['id'])):
        fields = [f'{k} = {lua_value(t[k])}' for k in FIELD_ORDER if k in t]
        if not t.get('_sourced'):
            fields.append('sourcePending = true')
        lines.append('\t{ ' + ', '.join(fields) + ' },')
    lines += ['}', '', 'return items', '']
    (repo / 'src/shared/Config/Items/Catalog047.luau').write_text('\n'.join(lines), encoding='utf-8', newline='\n')

    # pool entries (every candidate entry; LootTables binds the live ones)
    lines = [
        '--!strict',
        '-- 0.47 C01: the candidate entries of the 120 district pools (bible',
        '-- New_Loot_Pools_120, docs/audits/0.47/B/POOLS.csv) with their candidate',
        '-- weights (out of 100000 per pool roll). Generated by tools/audit/items047.py.',
        '-- Config/LootTables binds each entry whose item has a runtime template and',
        '-- no condition; the rest are listed in Config/ItemSeams047 or wait for their',
        '-- condition source ("anomaly": the Rare-pool local anomaly cache, C03 / E).',
        '',
        'export type Entry = { id: string, weight: number, condition: string? }',
        '',
        'local entries: { [string]: { Entry } } = {',
    ]
    for pool in sorted(pools, key=lambda p: p['id']):
        lines.append(f'\t[{lua_str(pool["id"])}] = {{')
        for e in pool['entries']:
            cond = ', condition = "anomaly"' if e.get('condition') else ''
            lines.append(f'\t\t{{ id = {lua_str(e["item_id"])}, weight = {int(e["weight"])}{cond} }},')
        lines.append('\t},')
    lines += ['}', '', 'return entries', '']
    (repo / 'src/shared/Config/DistrictPoolItems.luau').write_text('\n'.join(lines), encoding='utf-8', newline='\n')

    lines = [
        '--!strict',
        '-- 0.47 C01: candidate items that live systems name (district pools,',
        '-- acquisition sources, kit templates) but the runtime cannot support',
        '-- honestly yet. Each has the chapter that owns the missing mechanic',
        '-- (C = C02 gear / C03 economy, D quests and exploration, E world and',
        '-- bosses, F housing and crafting). Generated by tools/audit/items047.py;',
        '-- the owner removes the row when it adds the runtime template.',
        '',
        'export type Seam = { category: string, owner: string, reason: string }',
        '',
        'local seams: { [string]: Seam } = {',
    ]
    for item_id, (cat, owner, reason) in sorted(seams.items()):
        lines.append(f'\t[{lua_str(item_id)}] = {{ category = {lua_str(cat)}, owner = {lua_str(owner)}, '
                     f'reason = {lua_str(reason)} }},')
    lines += ['}', '', 'return seams', '']
    (repo / 'src/shared/Config/ItemSeams047.luau').write_text('\n'.join(lines), encoding='utf-8', newline='\n')

    kinds = collections.Counter(t['kind'] for t in templates)
    print(f'{len(wanted)} referenced candidates: {len(templates)} templates {dict(kinds)}, '
          f'{len(seams)} seams {dict(collections.Counter(s[1] for s in seams.values()))}, 4 already runtime')
    notes = collections.Counter(t['_note'].split(' (')[0] for t in templates if t['kind'] in order and
                                t['kind'] in ('Wand', 'Trinket', 'Armor'))
    print('gear binding:', dict(notes.most_common()))
    special047_gen(Path(args.bible), repo, by_id, bands, pool_refs, set(wanted))  # special047


# ===========================================================================
# special047 BEGIN: 0.47 E closure, special loot (founder FA-0.47-05, OB-C-01).
# Its own section (another lane edits the E / D seams of this file): the
# special items get their templates in Items/Special047 and their sources in
# Config/SpecialLoot047, so gen() skips them (no seam row, no Catalog047 row).
#   Echo         16 boss "Perfect Echo" (Mythical): a share of a participant's
#                Mythical jackpot outcome at that boss (the draw's rates and
#                the eight collectibles are unchanged)
#   SecretRelic  40 GDE.Flex.* Fracturing Relics (Mythical / Divine): granted
#                once per account by the secret whose trace they carry (lore)
#   SecretReward 100 GDE.Flex.* secret rewards (Rare / Epic / Legendary): the
#                secret's own authored reward (replaces the district-pool
#                substitute of 0.47 D03)
#   NamedRelic   8 GDE.Item.The* relics at their B02 sources (Cache socket,
#                (+7 puzzle caches, E closure; +5 regional relics, 0.47 H OB-G-24)
#                Secret, Event, Boss challenge)
#   Broom        19 GDE.Equipment.* brooms: physical flight gear (kind Broom)
#   Lens         7 GDE.Utility.* appraisal lenses (kind Tool, `appraises`)
# Every number below is [DEFAULT] (0.47 autonomous design), final in 0.65.
# ===========================================================================
E_DATA = 'Chapters/0.47E_Bosses_Enemies_and_World_Events/Data'
D_DATA = 'Chapters/0.47D_Quests_NPCs_and_Exploration/Data'
SPECIAL_VALUE_SHARE = 0.6  # a special M/D is worth 60 % of the jackpot item of its tier + rarity
SPECIAL_MAX_SLOTS = 3  # the biggest inherited valuable (Tidecaller's Crown)
ECHO_SHARE = 0.5  # share of a Mythical jackpot outcome at the echo's boss
SKULL_SHARE = 1.0  # share of a GDE.Boss.07 challenger's Divine jackpot outcome
ECHO_COLLECTION = 'Perfect Echoes'
NAMED_COLLECTION = 'Named Relics of the Fracturing'
# 0.47 F recipes (OB-F-05): the Ringward lens comes from its bible recipe (Config/Recipes047F)
LENS_RECIPE = {'GDE.Utility.0015': 'GDE.Recipe.004'}
# The fifteen named relics: their B02 source (Config/AcquisitionSources, checked
# below) adapted to a runtime path. Cache / Event: an exceptional roll at the
# Config/Jackpots rate of `rate` for the relic's rarity; Jackpot: a share of an
# existing jackpot outcome; Secret: granted with the secret's reward.
# PuzzleCache (0.47 E closure OB-E-24): the bible `puzzle_cache` sources with
# probability 1 (Special_Acquisition_80): the concealed find at the counted
# socket `source` of the authored site, for a searcher who solved the trigger
# secret `requires`; once per character (receipt acq:<acquisition> + durable
# claim), spawned unidentified (Config/Unidentified047). `container` = the live
# SocketId when the planning socket is a retained legacy container (B02
# SOCKETS.csv MAPPED_SEMANTIC: GDE.Socket.H.D10.06 is the Manor Vault safe).
NAMED_RELICS = {
    'GDE.Item.TheAnchoroftheFirstDawn': {'path': 'Cache', 'source': 'GDE.Socket.A.D10.02', 'rate': 'vault'},
    'GDE.Item.TheCoinWithoutaMonarch': {'path': 'Cache', 'source': 'GDE.Socket.S.D04.06', 'rate': 'vault'},
    'GDE.Item.TheShatteredSovereignsCrown': {'path': 'Cache', 'source': 'GDE.Socket.A.D06.06', 'rate': 'vault'},
    'GDE.Item.TheMirroroftheAbsentCourt': {'path': 'Cache', 'source': 'GDE.Socket.A.D04.06', 'rate': 'vault',
                                           'requires': 'GDE.Secret.A.D04.1'},
    'GDE.Item.TheIndexofMissingNames': {'path': 'Secret', 'source': 'GDE.Secret.M.D07.1'},
    'GDE.Item.TheFirstPhoenixFeather': {'path': 'Event', 'source': 'EV1:H', 'rate': 'major'},
    'GDE.Item.TheHourglassofEternity': {'path': 'Event', 'source': 'GDE.Event.M.D05', 'rate': 'major'},
    'GDE.Item.TheLastWyrmsSkull': {'path': 'Jackpot', 'source': 'GDE.Boss.07', 'share': SKULL_SHARE,
                                   'challenge': True},
    # 0.47 H OB-G-24: the three non-jackpot-rarity relics of the regional relic
    # collections at their B02 source. Config/Jackpots has no Rare / Epic /
    # Legendary rate, so `chance` is the bible candidate chance of the source
    # row (Special_Acquisition_80, checked against AcquisitionSources below).
    'GDE.Item.OswinsSilentClapper': {'path': 'Cache', 'source': 'GDE.Socket.H.D07.02', 'rate': 'vault',
                                     'chance': 0.001},
    'GDE.Item.TheKeyThatOpensYesterday': {'path': 'Cache', 'source': 'GDE.Socket.M.D08.06', 'rate': 'vault',
                                          'chance': 0.001},
    'GDE.Item.TheTideThatStoodStill': {'path': 'Event', 'source': 'GDE.Event.S.D10', 'rate': 'major',
                                       'chance': 0.001},
}
PUZZLE_CACHES = {
    'GDE.Item.TheUnbrokenTownSeal': ('GDE.Socket.H.D02.06', 'GDE.Secret.H.D02.1', None),
    'GDE.Item.PortraitoftheEmptyChair': ('GDE.Socket.H.D10.06', 'GDE.Secret.H.D10.1', 'H.LegacySocket.104'),
    'GDE.Item.TheCanalThatNeverWas': ('GDE.Socket.S.D02.06', 'GDE.Secret.S.D02.1', None),
    'GDE.Item.TheBallroominaBottle': ('GDE.Socket.S.D06.06', 'GDE.Secret.S.D06.1', None),
    'GDE.Item.TheBookofUnwrittenFootnotes': ('GDE.Socket.M.D02.06', 'GDE.Secret.M.D02.1', None),
    'GDE.Item.ThePetitionNeverAnswered': ('GDE.Socket.A.D02.06', 'GDE.Secret.A.D02.1', None),
    'GDE.Item.TheLastUnbrokenMap': ('GDE.Socket.A.D07.06', 'GDE.Secret.A.D07.1', None),
    # 0.47 H OB-G-24: the two secret relics of the regional relic collections
    'GDE.Item.TheClocklessMillDial': ('GDE.Socket.H.D04.06', 'GDE.Secret.H.D04.1', None),
    'GDE.Item.TheLastStepofWinter': ('GDE.Socket.M.D04.06', 'GDE.Secret.M.D04.1', None),
}
for _item, (_socket, _secret, _container) in PUZZLE_CACHES.items():
    NAMED_RELICS[_item] = {'path': 'PuzzleCache', 'source': _socket, 'requires': _secret,
                           'acquisition': 'GDE.SpecialSource.GdeItem' + _item[len('GDE.Item.'):].capitalize()}
    if _container:
        NAMED_RELICS[_item]['container'] = _container
BROOM_STATS = {'broom_speed_pct': 'speed', 'broom_turn_pct': 'turn', 'broom_acceleration_pct': 'accel',
               'broom_landing_recovery_pct': 'landing'}
PURPOSE = {
    'Echo': 'collectible: display (trophy wall, rare-flex line), certificate, appraisal set',
    'SecretRelic': 'collectible: display (trophy wall, rare-flex line), certificate, appraisal set',
    'SecretReward': 'collectible: display (trophy wall), appraisal set; merchant value (F02)',
    'NamedRelic': 'collectible: display (trophy wall, rare-flex line), certificate, appraisal set',
    'Broom': 'flight gear: fly it while it is in your bag (speed / turn / acceleration / landing)',
    'Lens': 'one appraisal of an item up to its tier instead of the fee, then used up',
}
SPECIAL_START = '<!-- special047:generated:start -->'
SPECIAL_END = '<!-- special047:generated:end -->'


def special047_bible(bible):
    secrets = json.loads((bible / D_DATA / 'Secrets_120.json').read_text(encoding='utf-8'))
    pools = json.loads((bible / E_DATA / 'Boss_Reward_Pools_16.json').read_text(encoding='utf-8'))
    return [s for s in secrets if 'reward_item' in s], pools


def special047_plan(bible, by_id, referenced):
    """[(item id, group, source dict)] in a stable order. Brooms and lenses: the
    ones live systems reference (pools, kits); the others stay candidate-only."""
    secrets, boss_pools = special047_bible(bible)
    by_name = {s['name']: s['id'] for s in secrets}
    plan = []
    for pool in boss_pools:
        echo = [e for e in pool['entries'] if by_id[e['item_id']]['name'].endswith('Perfect Echo')]
        assert len(echo) == 1 and by_id[echo[0]['item_id']]['rarity'] == 'Mythical', pool['id']
        plan.append((echo[0]['item_id'], 'Echo',
                     {'path': 'Jackpot', 'source': pool['boss_id'], 'share': ECHO_SHARE}))
    flex_relics = sorted(i for i, it in by_id.items() if i.startswith('GDE.Flex.') and
                         it['rarity'] in ('Mythical', 'Divine'))
    for item_id in flex_relics:
        trace = re.search(r'trace of (.+?)\.$', by_id[item_id]['lore'])
        assert trace and trace.group(1) in by_name, item_id
        plan.append((item_id, 'SecretRelic', {'path': 'Secret', 'source': by_name[trace.group(1)]}))
    for s in sorted(secrets, key=lambda s: s['id']):
        assert by_id[s['reward_item']]['rarity'] in ('Rare', 'Epic', 'Legendary'), s['id']
        plan.append((s['reward_item'], 'SecretReward', {'path': 'Secret', 'source': s['id']}))
    for item_id, src in NAMED_RELICS.items():
        plan.append((item_id, 'NamedRelic', dict(src)))
    for item_id, it in sorted(by_id.items()):
        if item_id not in referenced:
            continue
        if it['category'] == 'equipment' and (it.get('stats') or {}).get('slot') == 'Broom':
            plan.append((item_id, 'Broom', {'path': 'Pool'}))
        elif it['category'] == 'utility' and it['name'].endswith('Appraisal Lens'):
            plan.append((item_id, 'Lens', {'path': 'Recipe', 'source': LENS_RECIPE[item_id]} if item_id in LENS_RECIPE
                         else {'path': 'Pool'}))
    ids = [p[0] for p in plan]
    assert len(ids) == len(set(ids)), 'a special item has two paths'
    return plan


def special047_ids(bible, by_id, referenced):
    return {item_id for item_id, _, _ in special047_plan(bible, by_id, referenced)}


def special047_template(item, group, bands):
    tier, rarity = int(item['tier']), item['rarity']
    t = {'id': item['id'], 'displayName': item['name'], 'tier': tier, 'rarity': rarity}
    if group == 'Broom':
        fixed = item['stats'].get('fixed_trait') or {}
        t.update(kind='Broom', goldValue=GEAR_VALUE[tier],
                 broom={BROOM_STATS[k]: v for k, v in fixed.items() if k in BROOM_STATS})
        return t
    if group == 'Lens':
        t.update(kind='Tool', goldValue=CONSUMABLE_VALUE[rarity] * tier, appraises=tier)
        return t
    if rarity in ('Mythical', 'Divine'):
        jackpot = bands[(tier, rarity)][1]  # the one FD46-02 collectible of that tier + rarity
        value = min(int(item['gold_value']), int(jackpot * SPECIAL_VALUE_SHARE))
    else:
        lo, hi = bands[(tier, rarity)]
        value = min(hi, max(lo, int(item['gold_value'])))
    t.update(kind='Valuable', goldValue=value)
    slots = min(SPECIAL_MAX_SLOTS, int(item.get('inventory_slots') or 1))
    if slots >= 2:
        t['slots'] = slots
    t['collection'] = item.get('collection') or (ECHO_COLLECTION if group == 'Echo' else NAMED_COLLECTION)
    t['lore'] = item['lore']
    if rarity in ('Mythical', 'Divine'):
        t['glows'] = True
    return t


def special047_check_sources(repo, plan, pool_refs):
    """The named relics' paths are their B02 sources; pools / vendor resolve."""
    acq = (repo / 'src/shared/Config/AcquisitionSources.luau').read_text(encoding='utf-8')
    for item_id, group, src in plan:
        if group == 'NamedRelic':
            row = re.search(r'item = "' + re.escape(item_id) + r'",(.*?)\n\t\}', acq, re.S)
            assert row, item_id
            body = row.group(1)
            want = src['source']
            assert (f'socket = "{want}"' in body or f'trigger = "{want}"' in body), (item_id, want)
            if 'chance' in src:  # 0.47 H OB-G-24: the bible candidate chance, exactly
                assert f'chance = {src["chance"]:g},' in body, (item_id, src['chance'])
            if src['path'] == 'PuzzleCache':  # the bible puzzle_cache row, exactly
                start = acq.rfind('id = "', 0, row.start())
                assert acq[start:].startswith(f'id = "{src["acquisition"]}"'), (item_id, src['acquisition'])
                for want in (f'socket = "{src["source"]}"', f'trigger = "{src["requires"]}"', 'chance = 1,'):
                    assert want in body, (item_id, want)
        elif src['path'] == 'Pool':
            assert pool_refs.get(item_id), item_id
            src['source'] = ' '.join(sorted(pool_refs[item_id]))
    recipes = (repo / 'src/shared/Config/Recipes047F.luau').read_text(encoding='utf-8')
    for item_id, recipe_id in LENS_RECIPE.items():
        assert f'"{recipe_id}"' in recipes and f'"{item_id}"' in recipes, (item_id, recipe_id)


def special047_gen(bible, repo, by_id, bands, pool_refs, referenced):
    plan = special047_plan(bible, by_id, referenced)
    special047_check_sources(repo, plan, pool_refs)
    order = ['Echo', 'SecretRelic', 'NamedRelic', 'SecretReward', 'Broom', 'Lens']
    plan.sort(key=lambda p: (order.index(p[1]), p[0]))
    templates = [special047_template(by_id[i], g, bands) for i, g, _ in plan]

    fields = ['id', 'kind', 'displayName', 'tier', 'goldValue', 'rarity', 'slots', 'glows', 'broom', 'appraises',
              'collection', 'lore']
    lines = [
        '--!strict',
        '-- 0.47 E closure: templates of the special items (founder FA-0.47-05,',
        '-- OB-C-01; docs/audits/0.47/E/SPECIAL_LOOT.md). GENERATED by',
        '-- tools/audit/items047.py gen (section special047): edit the generator.',
        '-- Ids are the bible ids (stable: they can be in saves). Every one has a',
        '-- live source (Config/SpecialLoot047), so none is sourcePending.',
        f'--   valuables: no theme (never a themed container roll); a Mythical / Divine',
        f'--              one is worth {int(SPECIAL_VALUE_SHARE * 100)} % of the FD46-02 jackpot item of its tier',
        '--              and rarity (the eight stay the top of their class), others',
        f'--              clamp into the inherited band; at most {SPECIAL_MAX_SLOTS} bag slots',
        '--   Broom    : flight gear carried in the bag (BroomService); `broom` = the',
        '--              bible fixed trait in percent (speed, turn, accel, landing)',
        '--   Tool     : an appraisal lens; `appraises` = the highest item tier it covers',
        f'-- {DEFAULT}: every number above.',
        '',
        'local Types = require(script.Parent.Types)',
        '',
        'local items: { Types.ItemTemplate } = {',
    ]
    for t in templates:
        lines.append('\t{ ' + ', '.join(f'{k} = {lua_value(t[k])}' for k in fields if k in t) + ' },')
    lines += ['}', '', 'return items', '']
    (repo / 'src/shared/Config/Items/Special047.luau').write_text('\n'.join(lines), encoding='utf-8', newline='\n')

    lines = [
        '--!strict',
        '-- 0.47 E closure: where every special item comes from (founder FA-0.47-05,',
        '-- OB-C-01). GENERATED by tools/audit/items047.py gen (section special047).',
        '-- Rules: server Util/SpecialLoot047 (pure). Paths:',
        '--   Jackpot  a `share` of a participant\'s jackpot outcome of the item\'s',
        '--            rarity at boss `source` (challengers only when `challenge`):',
        '--            the draw (Config/Jackpots "major") is unchanged, the outcome',
        '--            becomes this item instead of an FD46-02 collectible',
        '--   Secret   granted once per account with the secret `source` (its reward',
        '--            first), physical: bag, else an owner-reserved drop',
        '--   Cache    one exceptional roll per refill at socket `source` for the',
        '--            first searcher, at the Config/Jackpots `rate` of the item\'s',
        '--            rarity; `requires` = a secret that searcher has solved',
        '--            (`chance` = the bible candidate chance when the rarity has no',
        '--            Config/Jackpots rate: 0.47 H OB-G-24)',
        '--   PuzzleCache  the concealed find at socket `source` (live SocketId',
        '--            `container` when it differs) for a searcher who solved the',
        '--            secret `requires`: once per account (receipt acq:<acquisition>',
        '--            + durable claim CLAIM.<acquisition>), physical, found again once',
        '--            per loss (Util/SecretCustody); Services/Map/PuzzleCacheService',
        '--   Event    one exceptional roll per eligible contributor of the event',
        '--            `source` (success), at the `rate` of the item\'s rarity (or',
        '--            its `chance`, as for Cache)',
        '--   Pool     a bound entry of the district pools `source` (LootTables)',
        '--   Vendor   a Config/Shops vendor offer of shop `source`',
        '--   Recipe   the Config/Crafting recipe `source` (0.47 F recipes, live bible recipe)',
        f'-- {DEFAULT}: shares and rates (final calibration 0.65).',
        '',
        'export type Source = {',
        '\tid: string, -- Config/Items id',
        '\tgroup: string, -- Echo | SecretRelic | SecretReward | NamedRelic | Broom | Lens',
        '\tpath: string, -- Jackpot | Secret | Cache | PuzzleCache | Event | Pool | Vendor | Recipe',
        '\tsource: string,',
        '\tshare: number?,',
        '\tchallenge: boolean?,',
        '\trate: string?, -- Config/Jackpots source whose rate applies',
        '\trequires: string?, -- a secret the player must have solved',
        '\tacquisition: string?, -- PuzzleCache: its Config/AcquisitionSources id',
        '\tcontainer: string?, -- PuzzleCache: the live SocketId if not `source`',
        '\tchance: number?, -- Cache / Event: bible chance (rarities without a jackpot rate)',
        '}',
        '',
        'local list: { Source } = {',
    ]
    keys = ['path', 'source', 'share', 'challenge', 'rate', 'requires', 'acquisition', 'container', 'chance']
    for item_id, group, src in plan:
        parts = [f'id = {lua_str(item_id)}', f'group = {lua_str(group)}'] + \
            [f'{k} = {lua_value(src[k])}' for k in keys if k in src]
        lines.append('\t{ ' + ', '.join(parts) + ' },')
    lines += [
        '}',
        '',
        'local byId: { [string]: Source } = {}',
        'for _, entry in list do',
        '\tassert(not byId[entry.id], `Duplicate special item {entry.id}`)',
        '\tbyId[entry.id] = table.freeze(entry)',
        'end',
        '',
        'return table.freeze({',
        '\tList = table.freeze(list),',
        '\tById = table.freeze(byId),',
        f'\tValueShare = {SPECIAL_VALUE_SHARE},',
        '})',
        '',
    ]
    (repo / 'src/shared/Config/SpecialLoot047.luau').write_text('\n'.join(lines), encoding='utf-8', newline='\n')
    special047_doc(repo, plan, templates)
    print(f'special047: {len(plan)} special items {dict(collections.Counter(g for _, g, _ in plan))}')


def special047_doc(repo, plan, templates):
    """The per-item table of docs/audits/0.47/E/SPECIAL_LOOT.md (between markers)."""
    chapter = {'Valuable': 'Artifacts', 'Tool': 'Artifacts', 'Broom': 'Armory'}
    md = [SPECIAL_START, '',
          '_Generated by `tools/audit/items047.py gen` (section special047). One row per special item._', '',
          '| Item | Name | Group | Acquisition path | Rarity (tier) | Value | Function / purpose | Grimoire | '
          'Binding / trade | [DEFAULT] weight (0.65) |',
          '|---|---|---|---|---|---|---|---|---|---|']
    for (item_id, group, src), t in zip(plan, templates):
        path = src['path']
        if path == 'Jackpot':
            how = f'boss {src["source"]} jackpot{" (challengers)" if src.get("challenge") else ""}'
            weight = f'{src["share"]:g} of a {t["rarity"]} outcome'
        elif path == 'Secret':
            how = f'secret {src["source"]} (once per account)'
            weight = '1 (once per account)'
        elif path == 'Cache':
            how = f'socket {src["source"]}' + (f' after {src["requires"]}' if src.get('requires') else '')
            weight = (f'{src["chance"]:g} per refill (bible chance)' if 'chance' in src
                      else f'{src["rate"]} {t["rarity"]} rate per refill')
        elif path == 'PuzzleCache':
            how = (f'concealed find at socket {src["source"]}'
                   + (f' (live {src["container"]})' if src.get('container') else '')
                   + f' after {src["requires"]}, unidentified')
            weight = '1 (once per account; found again after a loss)'
        elif path == 'Event':
            how = f'event {src["source"]} success'
            weight = (f'{src["chance"]:g} per contributor (bible chance)' if 'chance' in src
                      else f'{src["rate"]} {t["rarity"]} rate per contributor')
        elif path == 'Pool':
            how = f'district pool {src["source"]}'
            weight = 'bible pool weight'
        else:
            how = f'{src["source"]} vendor offer'
            weight = 'vendor price'
        if t['kind'] == 'Valuable':
            trade = ('unbound; tradable + certificate (Mythical / Divine)'
                     if t['rarity'] in ('Mythical', 'Divine') else 'unbound; merchant-only (F02)')
        else:
            trade = 'unbound; tradable (gear / tool rules); lost on death if carried'
        md.append(f'| `{item_id}` | {t["displayName"]} | {group} | {how} | {t["rarity"]} (T{t["tier"]}) | '
                  f'{t["goldValue"]} | {PURPOSE[group]} | {chapter[t["kind"]]} | {trade} | {weight} |')
    md += ['', SPECIAL_END]
    path = repo / 'docs/audits/0.47/E/SPECIAL_LOOT.md'
    note = path.read_text(encoding='utf-8') if path.exists() else \
        f'# 0.47 E closure: special loot\n\n{SPECIAL_START}\n{SPECIAL_END}\n'
    head, _, rest = note.partition(SPECIAL_START)
    _, _, tail = rest.partition(SPECIAL_END)
    path.write_text(head + '\n'.join(md) + tail, encoding='utf-8', newline='\n')
# special047 END
# ===========================================================================


# ---------------------------------------------------------------------------
GENERATED =('Spell_', 'SpellScroll_', 'Lore_', 'Cosmetic_', 'Blueprint_')
START = '<!-- items047:generated:start -->'
END = '<!-- items047:generated:end -->'


def audit(args):
    repo = Path(args.repo)
    items, aliases, _pools = load_bible(args.bible)
    cand = {i['id']: i for i in items}
    alias = {a['id']: a for a in aliases}
    baseline = {r['id']: r for r in json.loads((repo / 'docs/audits/0.46/entities/items.json').read_text('utf-8'))}
    runtime = {r['id']: r for r in json.loads(Path(args.runtime).read_text(encoding='utf-8'))['items']}
    regional = {r['id'] for r in json.loads((repo / 'content/0.4.2/catalog/items.json').read_text('utf-8'))}
    seams_text = (repo / 'src/shared/Config/ItemSeams047.luau').read_text(encoding='utf-8')
    seams = {m[0]: (m[1], m[2], m[3]) for m in re.findall(
        r'\["([^"]+)"\] = \{\s*category = "(\w+)",\s*owner = "(\w)",\s*reason = "([^"]*)",?\s*\}', seams_text)}
    pool_refs, source_refs, kit_refs = references(repo)
    failures = []

    def check(ok, message):
        if not ok:
            failures.append(message)

    # --- the brief's identity facts (0.46 baseline vs the 1500 curated) ---
    b, c = set(baseline), set(cand)
    retired = sorted(i for i, r in baseline.items() if r['status'] == 'RETIRED_SOURCE')
    facts = {
        'baseline runtime rows': (len(b), 384),
        'retired fish in baseline': (len(retired), 9),
        'exact matches': (len(b & c), 246),
        'baseline-only (preserved)': (len(b - c), 138),
        'candidate-only': (len(c - b), 1254),
        'identity union (not a target)': (len(b | c), 1638),
        'curated candidates': (len(c), 1500),
        'aliases (same id, renamed)': (len(alias), 44),
        'aliases outside the 1500': (len(set(alias) - c), 0),
    }
    for name, (got, want) in facts.items():
        check(got == want, f'{name}: {got} != {want}')
    check(all(i.startswith('Fish_') for i in retired) and set(retired) <= c, 'retired fish overlap')

    # --- legacy rights: every baseline id is still a runtime template ---
    missing = sorted(b - set(runtime))
    check(not missing, f'baseline ids missing from the runtime: {missing[:10]}')
    for i in b & set(runtime):
        if baseline[i]['kind'] != runtime[i]['kind'] or baseline[i]['tier'] != runtime[i]['tier']:
            failures.append(f'baseline id changed kind/tier: {i}')
    for fish in retired:
        check(runtime.get(fish, {}).get('theme') == 'Fish', f'{fish} is no longer a Fish-theme template')

    # --- every live reference resolves to a template or a seam ---
    for ref, where in ((pool_refs, 'pool'), (source_refs, 'source'), (kit_refs, 'kit')):
        for i in ref:
            check(i in runtime or i in seams, f'{where} reference {i} unresolved')
            check(not (i in runtime and i in seams), f'{i} is both a template and a seam')

    # --- rows ---
    def generated(i):
        return i.startswith(GENERATED)

    rows = []
    for i in sorted(b | c | set(runtime) | set(alias)):
        in_b, in_c, in_r = i in b, i in c, i in runtime
        r = runtime.get(i) or {}
        item = cand.get(i) or {}
        refs = sorted(pool_refs.get(i, set())) + ([source_refs[i]] if i in source_refs else []) + \
            sorted(kit_refs.get(i, set()))
        if in_b and in_c:
            identity = 'EXACT_MATCH'
        elif in_b:
            identity = 'BASELINE_ONLY'
        elif in_c:
            identity = 'CANDIDATE_ONLY'
        else:
            identity = 'RUNTIME_ADDED_0.47'
        if in_b and baseline[i]['status'] == 'RETIRED_SOURCE':
            disposition = 'RETIRED_SOURCE_ONLY'
        elif in_b:
            disposition = 'PRESERVED'
        elif in_r and r.get('sourcePending'):
            disposition = 'RUNTIME_C01'
        elif in_r and in_c:
            disposition = 'RUNTIME_SOURCED'
        elif in_r:
            disposition = 'RUNTIME_GENERATED' if generated(i) else 'RUNTIME'
        elif i in seams:
            disposition = 'SEAM_' + seams[i][1]
        else:
            disposition = 'CANDIDATE_ONLY'
        rows.append({
            'id': i,
            'identity': identity,
            'disposition': disposition,
            'curated': 'yes' if in_c else 'no',
            'generated': 'yes' if generated(i) else 'no',
            'regional_catalog': 'yes' if i in regional else 'no',
            'candidate_category': item.get('category', ''),
            'candidate_name': item.get('name', ''),
            'active_name': alias[i]['active_name'] if i in alias else '',
            'candidate_tier': item.get('tier', ''),
            'candidate_rarity': item.get('rarity') or '',
            'candidate_gold': item.get('gold_value', ''),
            'runtime_kind': r.get('kind', ''),
            'runtime_tier': r.get('tier', ''),
            'runtime_rarity': r.get('rarity', ''),
            'runtime_gold': r.get('goldValue', ''),
            'runtime_detail': r.get('detail', ''),
            'references': ' '.join(refs),
            'owner': seams[i][1] if i in seams else ('C' if disposition == 'CANDIDATE_ONLY' else ''),
            'reason': seams[i][2] if i in seams else (unreferenced_reason(item) if disposition == 'CANDIDATE_ONLY'
                                                     else ''),
        })
    out = repo / OUT
    out.mkdir(parents=True, exist_ok=True)
    with open(out / 'ITEMS.csv', 'w', encoding='utf-8', newline='') as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]), lineterminator='\n')
        w.writeheader()
        w.writerows(rows)

    disp = collections.Counter(r['disposition'] for r in rows)
    c01 = [r for r in rows if r['disposition'] == 'RUNTIME_C01']
    c01_kind = collections.Counter(r['runtime_kind'] for r in c01)
    src_rows = [r for r in rows if r['disposition'] == 'RUNTIME_SOURCED']
    cand_only = [r for r in rows if r['disposition'] == 'CANDIDATE_ONLY']
    cand_only_cat = collections.Counter(r['candidate_category'] for r in cand_only)
    seam_rows = [r for r in rows if r['disposition'].startswith('SEAM_')]
    seam_cat = collections.Counter((r['owner'], r['candidate_category'], r['reason']) for r in seam_rows)
    live_generated = sum(1 for i in runtime if generated(i))
    added = [r for r in rows if r['identity'] == 'RUNTIME_ADDED_0.47']
    added_gen = sum(1 for r in added if r['generated'] == 'yes')

    md = [
        START,
        '',
        '_Generated by `tools/audit/items047.py audit` from the 0.46 runtime baseline '
        '(`docs/audits/0.46/entities/items.json`), a Lune dump of the live `Config/Items`, the 1500 curated '
        'candidates (`Items_1500.json`) and the 44 name aliases. One row per id in [`ITEMS.csv`](ITEMS.csv)._',
        '',
        '## Identity facts (all reproduced; the tool exits 1 otherwise)',
        '',
        '| Fact | Count |',
        '|---|---|',
    ] + [f'| {name} | {got} |' for name, (got, _want) in facts.items()] + [
        '',
        'The 1638 union is an identity count, not a content target: the curated target stays 1500, '
        'generated items are never counted as curated, and no baseline id is dropped or re-templated.',
        '',
        '## Live runtime after C01',
        '',
        f'- Live `Config/Items` templates: **{len(runtime)}** ({live_generated} generated: tomes, spell scrolls, '
        f'lore, cosmetics, blueprints).',
        f'- Every one of the {len(b)} baseline ids is still a template with the same kind and tier '
        f'(the {len(retired)} retired fish keep theme `Fish` and stay source-only).',
        f'- Added since 0.46: {len(added)} non-candidate ids, of which {added_gen} are generated '
        '(0.47A spell tomes / scrolls); they are not curated.',
        f'- **C01 templates: {len(c01)}** curated candidates now have a runtime template '
        f'({", ".join(f"{k} {v}" for k, v in sorted(c01_kind.items()))}), all `sourcePending`.',
        f'- **Sourced catalogue items: {len(src_rows)}** have a live source (0.47 C seams, `SEAMS.md`: cursed gear '
        f'from the `CursedGear` loot pool, vendor-sold items; D / E: district pools at built sockets, boss '
        f'rewards, caravans, site counters, the E special loot of `Config/SpecialLoot047`) and are Grimoire entries '
        f'({", ".join(f"{k} {v}" for k, v in sorted(collections.Counter(r["runtime_kind"] for r in src_rows).items()))}).',
        f'- Seams (referenced, not supported yet): {len(seam_rows)}. Candidate-only (not referenced by a live '
        f'system): {len(cand_only)}.',
        '',
        '| Disposition | Rows |',
        '|---|---|',
    ] + [f'| {k} | {v} |' for k, v in sorted(disp.items())] + [
        '',
        '## Referenced candidates the runtime cannot support yet (seams)',
        '',
        '| Owner | Category | Reason | Items |',
        '|---|---|---|---|',
    ] + [f'| {o} | {cat} | {reason} | {n} |' for (o, cat, reason), n in sorted(seam_cat.items())] + [
        '',
        '## Candidate-only (no live reference yet)',
        '',
        '| Category | Items | Why it stays candidate-only |',
        '|---|---|---|',
    ] + [f'| {cat} | {n} | {unreferenced_reason({"category": cat})} |' for cat, n in sorted(cand_only_cat.items())] + [
        '',
        '## Re-generating',
        '',
        '```',
        'python -I tools/audit/items047.py gen --bible <bible root>',
        'rojo sourcemap default.project.json -o sourcemap.json',
        'lune run tools/audit/items047 <scratch>/items.json',
        'python -I tools/audit/items047.py audit --bible <bible root> --runtime <scratch>/items.json',
        '```',
        '',
        END,
    ]
    # the generated block sits between markers in the hand-written design note
    path = out / 'ITEMS.md'
    note = path.read_text(encoding='utf-8') if path.exists() else f'# 0.47 C01: item identity\n\n{START}\n{END}\n'
    head, _, rest = note.partition(START)
    _, _, tail = rest.partition(END)
    path.write_text(head + '\n'.join(md) + tail, encoding='utf-8', newline='\n')
    print(f'{len(rows)} rows; {dict(disp)}')
    if failures:
        print('FAILED:\n  ' + '\n  '.join(failures))
        sys.exit(1)
    print('all checks passed')


def unreferenced_reason(item):
    return {
        'boss': 'boss rewards: E binds them to its boss encounters',
        'key': 'quest-bound permits: D binds them to its quests',
        'furniture': 'placeable furniture: F (housing)',
        'flex': 'collectibles with no pool / source yet (C03 rare flex, E anomaly caches)',
        'utility': 'no pool / source / kit names it; same families as the seams above',
        'material': 'gather-node materials: D / F bind their gather nodes and recipes',
        'equipment': 'craft-only gear: F adds the recipes (GDE.Recipe.*)',
        'valuable': 'no pool / source names it yet (D sites)',
    }.get(item.get('category', ''), 'no live reference')


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('mode', choices=['gen', 'audit'])
    parser.add_argument('--bible', required=True)
    parser.add_argument('--runtime')
    parser.add_argument('--repo', default='.')
    args = parser.parse_args()
    if args.mode == 'gen':
        gen(args)
    else:
        if not args.runtime:
            parser.error('audit needs --runtime')
        audit(args)


if __name__ == '__main__':
    main()
