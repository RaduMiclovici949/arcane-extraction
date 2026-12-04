"""0.47 Chapter F (lane F-items): runtime templates for every non-furniture item
the Chapter F data names (Recipes_201 outputs + inputs, Material_Service_Sinks,
Gather_Nodes, Restoration_Profiles_40, Research_100 inputs) that the runtime
does not have yet, plus the F-owned material / research seams of
Config/ItemSeams047.

    rojo sourcemap default.project.json -o sourcemap.json
    lune run tools/audit/items047 <scratch>/items.json        (the live templates)
    python -I -X utf8 tools/audit/items047f.py --bible <bible root> --runtime <scratch>/items.json [--repo .]

Writes (then run StyLua on src):
  src/shared/Config/Items/Crafted047F.luau   the item templates (bible ids)
  src/shared/Config/CraftedGear047F.luau     the crafted equipment traits
  tests/fixtures/Items047F.json              the F-named ids + the unbuilt baits

Run it against a runtime dump taken BEFORE Crafted047F exists (or the ids it
already holds are kept: they are read back from the file). The bible archive
is untrusted data: read as JSON only. Fishing baits (effect fish_attempt) are
never built (founder FA-0.47-09: fishing stays retired).
"""
import argparse
import json
import re
from pathlib import Path

C_DATA = 'Chapters/0.47C_Equipment_and_Economy/Data/Items_1500.json'
F_DATA = 'Chapters/0.47F_Housing_Crafting_and_Research/Data/'
F_FILES = ['Recipes_201', 'Material_Service_Sinks', 'Gather_Nodes', 'Restoration_Profiles_40', 'Research_100',
           'Quest_Craft_21']
ID = re.compile(r'^(GDE\.(Utility|Equipment|Material|Item)\.[\w.]+)$')
# F-owned seams (Config/ItemSeams047) that no F data file names
EXTRA = ['GDE.Item.ThermalWitnessStrip']

GEAR_VALUE = {1: 30, 2: 120, 3: 400, 4: 1200}  # the inherited Config/Items/Gear curve
CONSUMABLE_VALUE = {'Common': 8, 'Uncommon': 15, 'Rare': 25}  # x tier, as Catalog047 [DEFAULT]
CAST = {'Heal': 0.5, 'Mana': 0.8, 'Plate': 3, 'NaturalWard': 0.5, 'NaturalCleanse': 0.5, 'RouteMark': 0}

# bible fixed-trait stat -> (Config/GearStats key, converter)
PCT = lambda v: round(1 + v / 100, 4)
STAT = {
    'container_detection_studs': ('containerSense', lambda v: v),
    'ground_speed_pct': ('walkSpeed', PCT),
    'mana_flat': ('maxMana', lambda v: v),
    'cooldown_pct': ('cooldown', PCT),
    'mana_cost_pct': ('manaCost', PCT),
    'healing_pct': ('healPower', PCT),
    'projectile_range_pct': ('projectileRange', PCT),
    'damage_pct': ('spellDamage', PCT),
    'search_duration_pct': ('searchTime', PCT),
    'crit_chance_pp': ('critChance', lambda v: round(v / 100, 4)),
    'environmental_resistance_pct': ('hazardTaken', lambda v: round(1 - v / 100, 4)),
    'gather_duration_pct': ('gatherTime', PCT),
}
STAT_WORDS = {
    'container_detection_studs': '{:+g} container sense',
    'ground_speed_pct': '{:+g}% ground speed',
    'mana_flat': '{:+g} max mana',
    'cooldown_pct': '{:+g}% cooldowns',
    'mana_cost_pct': '{:+g}% mana cost',
    'healing_pct': '{:+g}% healing',
    'projectile_range_pct': '{:+g}% projectile range',
    'damage_pct': '{:+g}% spell damage',
    'search_duration_pct': '{:+g}% search time',
    'crit_chance_pp': '{:+g}% critical chance',
    'environmental_resistance_pct': '-{:g}% natural hazard damage',
    'gather_duration_pct': '{:+g}% gathering time',
}
BROOM = {'broom_speed_pct': 'speed', 'broom_turn_pct': 'turn'}

LENS_SCOPE = {  # bible target_scope -> Util/Appraisal classes [DEFAULT]
    'GDE.Utility.0022': ['Equipment'],
    'GDE.Utility.0029': ['Valuable'],
    'GDE.Utility.0036': ['Relic'],
    'GDE.Utility.0047': ['Boss', 'Relic'],
    'GDE.Utility.0058': ['Tome'],
    'GDE.Utility.0065': ['Coinage'],
    'GDE.Utility.0072': ['Valuable'],
}


def lua_str(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'


def lua(v):
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, str):
        return lua_str(v)
    if isinstance(v, float) and v.is_integer():
        return str(int(v))
    if isinstance(v, list):
        return '{ ' + ', '.join(lua(x) for x in v) + ' }'
    if isinstance(v, dict):
        return '{ ' + ', '.join(f'{k} = {lua(x)}' for k, x in v.items()) + ' }'
    return str(v)


def f_ids(bible):
    refs = set()

    def walk(o):
        if isinstance(o, dict):
            for v in o.values():
                walk(v)
        elif isinstance(o, list):
            for v in o:
                walk(v)
        elif isinstance(o, str) and ID.match(o):
            refs.add(o)

    for name in F_FILES:
        walk(json.loads((bible / F_DATA / f'{name}.json').read_text(encoding='utf-8')))
    return refs | set(EXTRA)


def live_sources(repo):
    """Item ids with a live source today: an unconditioned district pool entry
    (every district's pools roll at sockets since OB-D-01), a 0.47 vendor offer
    (Shops Vendor047) or caravan stock."""
    live = set()
    pools = (repo / 'src/shared/Config/DistrictPoolItems.luau').read_text(encoding='utf-8')
    for item, cond in re.findall(r'id = "([^"]+)", weight = \d+(, condition = "\w+")?', pools):
        if not cond:
            live.add(item)
    shops = (repo / 'src/shared/Config/Shops.luau').read_text(encoding='utf-8')
    live |= set(re.findall(r'templateId = "(GDE\.[^"]+)"', shops.partition('local vendorTavern')[2]))
    caravans = (repo / 'src/shared/Config/Caravans047.luau').read_text(encoding='utf-8')
    for stock in re.findall(r'\{ ("GDE\.[^}]*) \},\s*"GDE\.Event', caravans):
        live |= set(re.findall(r'"(GDE\.[^"]+)"', stock))
    return live


def consumable(item):
    e = item['effect']
    kind = e['kind']
    amount, seconds, cd = e['amount'], e['duration_seconds'], e['cooldown_seconds']
    if kind == 'hp_restore':
        c = {'effect': 'Heal', 'amount': amount}
        if seconds:
            c['overSeconds'] = seconds
        if e.get('interrupt_on_damage'):
            c['breakOnDamage'] = True
        if 'cannot start during combat' in item['use']:
            c['outOfCombat'] = True
    elif kind == 'mana_restore':
        c = {'effect': 'Mana', 'amount': amount}
        if seconds:
            c['overSeconds'] = seconds
        if e.get('interrupt_on_damage'):
            c['breakOnDamage'] = True
    elif kind == 'plate_restore':
        c = {'effect': 'Plate', 'amount': amount, 'plateHp': e['max_actual_plate_hp']}
        if e.get('out_of_combat'):
            c['outOfCombat'] = True
        if e.get('safe_hub_only'):
            c['safeOnly'] = True
    elif kind == 'environment_resist_pct':
        c = {'effect': 'NaturalWard', 'amount': amount, 'duration': seconds, 'hazardClass': e['natural_hazard_id']}
    elif kind == 'cleanse_minor':
        c = {'effect': 'NaturalCleanse', 'amount': amount, 'hazardClass': e['natural_hazard_id']}
    elif kind == 'mark_route':
        c = {'effect': 'RouteMark', 'amount': 1, 'duration': seconds}
        if e.get('visited_site_required'):
            c['anchorOnly'] = True
        if 'squad' in (e.get('audience') or ''):
            c['squad'] = True
        c['markCap'] = e.get('marker_cap') or 1
    else:
        return None
    c['castTime'] = CAST[c['effect']]
    c['cooldown'] = cd
    order = ['effect', 'amount', 'castTime', 'duration', 'overSeconds', 'breakOnDamage', 'outOfCombat', 'plateHp',
             'safeOnly', 'hazardClass', 'cooldown', 'anchorOnly', 'squad', 'markCap']
    return {k: c[k] for k in order if k in c}


def trait_of(item):
    """(trait id, trait dict) for a wand / armor / trinket."""
    s = item['stats']
    mods, words = {}, []
    for key, value in s['fixed_trait'].items():
        stat, conv = STAT[key]
        mods[stat] = conv(value)
        words.append(STAT_WORDS[key].format(abs(value) if key == 'environmental_resistance_pct' else value))
    archetype = item['name'].split(' ', 1)[1]
    trait = {
        'displayName': archetype,
        'description': ', '.join(words) + (f' ({s["school_scope"]} spells)' if s.get('school_scope') else ''),
        'slot': s['slot'],
        'tier': int(item['tier']),
        'mods': mods,
    }
    if s.get('school_scope'):
        trait['school'] = s['school_scope']
    return 'Crafted' + item['id'].split('.')[-1], trait


def build(bible, repo, runtime_ids):
    items = json.loads((bible / C_DATA).read_text(encoding='utf-8'))
    by_id = {i['id']: i for i in items}
    crafted = repo / 'src/shared/Config/Items/Crafted047F.luau'
    mine = set(re.findall(r'id = "([^"]+)"', crafted.read_text(encoding='utf-8'))) if crafted.exists() else set()
    wanted = sorted(i for i in f_ids(bible) if i not in runtime_ids or i in mine)
    live = live_sources(repo)
    templates, traits, baits, skipped = [], {}, [], []
    for item_id in wanted:
        b = by_id.get(item_id)
        if not b:
            skipped.append(item_id)
            continue
        tier, rarity = int(b['tier']), b['rarity']
        t = {'id': item_id, 'displayName': b['name'], 'tier': tier, 'rarity': rarity}
        cat = b['category']
        if cat == 'utility' and b.get('effect', {}).get('kind') == 'fish_attempt':
            baits.append(item_id)  # FA-0.47-09: fishing stays retired, never built
            continue
        if cat == 'utility' and b.get('effect', {}).get('kind') == 'appraise':
            t.update(kind='Tool', goldValue=CONSUMABLE_VALUE[rarity] * tier, appraises=tier,
                     appraiseScope=LENS_SCOPE[item_id])
            scope = b['effect']['target_scope']
            m = re.search(r'T1\W+T(\d)', scope)
            t['appraises'] = int(m.group(1)) if m else 1
        elif cat == 'utility' and b.get('effect'):
            c = consumable(b)
            assert c, item_id
            t.update(kind='Consumable', goldValue=CONSUMABLE_VALUE[rarity] * tier, consumable=c)
        elif cat in ('utility', 'material'):
            # a named material / research record: a stash item by template (no
            # materialId), like the boss materials (OB-F-07)
            t.update(kind='Material', goldValue=0)
        elif cat == 'equipment':
            s = b['stats']
            if s['slot'] == 'Broom':
                t.update(kind='Broom', goldValue=GEAR_VALUE[tier],
                         broom={BROOM[k]: v for k, v in s['fixed_trait'].items()})
            else:
                trait_id, trait = trait_of(b)
                traits[trait_id] = trait
                t.update(kind=s['slot'], goldValue=GEAR_VALUE[tier], trait=trait_id)
                if s['slot'] == 'Armor':
                    t['plates'] = int(s.get('plates') or tier)
        else:
            skipped.append(item_id)
            continue
        if item_id not in live:
            t['sourcePending'] = True
        templates.append(t)
    return templates, traits, baits, skipped


FIELDS = ['id', 'kind', 'displayName', 'tier', 'goldValue', 'rarity', 'trait', 'plates', 'broom', 'appraises',
          'appraiseScope', 'consumable', 'sourcePending']


def write(repo, templates, traits):
    order = {'Consumable': 0, 'Tool': 1, 'Wand': 2, 'Trinket': 3, 'Armor': 4, 'Broom': 5, 'Material': 6}
    lines = [
        '--!strict',
        '-- 0.47 F (lane F-items): every non-furniture item the Chapter F data names',
        '-- that the runtime lacked, as a real template (bible id, bible name, tier,',
        '-- rarity). Generated by tools/audit/items047f.py; ids are stable (they can',
        '-- be in saves): edit rows, never rename them. docs/audits/0.47/F/ITEMS.md.',
        '--   Consumable : the bible typed effect (Config/Items/Types): Heal / Mana /',
        '--                Plate with a `cooldown` run through CraftedKitService;',
        '--                NaturalWard / NaturalCleanse / RouteMark through FieldKitService',
        '--                (hazardClass = the exact bible natural_hazard_id)',
        '--   Tool       : an appraisal lens (`appraises` tier, `appraiseScope` classes)',
        '--   Wand / Trinket / Armor : trait = its own crafted trait (Config/CraftedGear047F)',
        '--   Broom      : `broom` = the bible fixed trait (BroomService)',
        '--   Material   : a stash item by template (no materialId), like boss materials',
        '-- [DEFAULT] (0.47 autonomous design): goldValue (consumables / lenses: rarity x',
        '-- tier; gear: tier gear value; materials 0, never sold), castTime.',
        '-- sourcePending: no live source yet (an F recipe, gather node or vendor):',
        '-- out of the Grimoire until the lane that makes the source live clears it',
        '-- (docs/audits/0.47/OBLIGATIONS.md OB-F-21 .. OB-F-24). Items without it roll',
        '-- from a district pool or are sold by a supply caravan today.',
        '',
        'local Types = require(script.Parent.Types)',
        '',
        'local items: { Types.ItemTemplate } = {',
    ]
    for t in sorted(templates, key=lambda t: (order[t['kind']], t['id'])):
        lines.append('\t{ ' + ', '.join(f'{k} = {lua(t[k])}' for k in FIELDS if k in t) + ' },')
    lines += ['}', '', 'return items', '']
    (repo / 'src/shared/Config/Items/Crafted047F.luau').write_text('\n'.join(lines), encoding='utf-8', newline='\n')

    lines = [
        '--!strict',
        '-- 0.47 F (lane F-items): the fixed traits of the crafted equipment',
        '-- (bible Items_1500 stats.fixed_trait, exact values). Generated by',
        '-- tools/audit/items047f.py. Config/Traits merges them with `crafted = true`:',
        '-- never offered by an Enchanting reroll, never rerolled away.',
        '--   school: the bible school_scope. Its spell modifiers (manaCost, cooldown,',
        '--   spellDamage, projectileRange, healPower, critChance) apply only to spells',
        '--   of that element (Util/Modifiers.SchoolStats, GearService); max mana,',
        '--   ground speed and the rest stay global.',
        '--   hazardTaken: natural hazard damage taken (NaturalHazardService).',
        '--   gatherTime: gathering time (read by the F professions gather nodes; OB-F-23).',
        '',
        'export type CraftedTrait = {',
        '\tdisplayName: string,',
        '\tdescription: string,',
        '\tslot: "Wand" | "Trinket" | "Armor",',
        '\ttier: number,',
        '\tmods: { [string]: number },',
        '\tschool: string?,',
        '}',
        '',
        'local traits: { [string]: CraftedTrait } = {',
    ]
    for tid in sorted(traits):
        tr = traits[tid]
        lines.append(f'\t{tid} = {{')
        for k in ['displayName', 'description', 'slot', 'tier', 'mods', 'school']:
            if k in tr:
                lines.append(f'\t\t{k} = {lua(tr[k])},')
        lines.append('\t},')
    lines += ['}', '', 'return table.freeze(traits)', '']
    (repo / 'src/shared/Config/CraftedGear047F.luau').write_text('\n'.join(lines), encoding='utf-8', newline='\n')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--bible', required=True)
    ap.add_argument('--runtime', required=True)
    ap.add_argument('--repo', default='.')
    args = ap.parse_args()
    repo, bible = Path(args.repo), Path(args.bible)
    runtime_ids = {r['id'] for r in json.loads(Path(args.runtime).read_text(encoding='utf-8'))['items']}
    templates, traits, baits, skipped = build(bible, repo, runtime_ids)
    write(repo, templates, traits)
    # tests/Items047F.spec: every non-furniture item the F data names, and the
    # fishing baits that stay unbuilt (FA-0.47-09)
    items = json.loads((bible / C_DATA).read_text(encoding='utf-8'))
    category = {i['id']: i['category'] for i in items}
    named = sorted(i for i in f_ids(bible) if category.get(i) != 'furniture')
    fixture = {'named': named, 'baits': sorted(baits)}
    out = repo / 'tests/fixtures/Items047F.json'
    out.write_text(json.dumps(fixture, indent=1) + '\n', encoding='utf-8', newline='\n')
    kinds = {}
    for t in templates:
        kinds[t['kind']] = kinds.get(t['kind'], 0) + 1
    print(f'{len(templates)} templates {kinds}; {len(traits)} traits; '
          f'{sum(1 for t in templates if "sourcePending" not in t)} live now')
    print('fishing baits not built (FA-0.47-09):', ' '.join(baits))
    if skipped:
        print('skipped (not in the bible catalogue):', ' '.join(skipped))


if __name__ == '__main__':
    main()
