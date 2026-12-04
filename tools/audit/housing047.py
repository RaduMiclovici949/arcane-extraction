"""0.47 Chapter F (lane F-housing): the curated furniture, finishes and boss displays.

    python -I tools/audit/housing047.py --bible <bible root> [--repo .]

Writes src/shared/Config/Furniture047.luau (then run StyLua on src): one row
per placeable 0.47 piece, read from the bible as JSON only (untrusted data):
  * the 220 curated furniture items (Items_1500.json, category furniture):
    136 referenced by live systems (128 district-pool loot + 8 special
    sources), 40 district-finale quest rewards, 44 recipe outputs
    (Recipes_201.json `GDE.Furniture.*`);
  * the 16 architectural finishes (Architectural_Finishes_16.json);
  * the 32 boss display items (16 Arena Dioramas + 16 Witness Trophies,
    read from the runtime Config/Items/Bosses047.luau): item-backed displays.
Every row gets its bible name, footprint (cells), kind, source and a distinct
greybox colour pair (FA-0.47-08). The generator fails when a quest, pool or
recipe source does not resolve, or two rows would look alike.
"""
import argparse
import colorsys
import hashlib
import json
import re
from pathlib import Path

C_DATA = 'Chapters/0.47C_Equipment_and_Economy/Data'
F_DATA = 'Chapters/0.47F_Housing_Crafting_and_Research/Data'
DEFAULT = '[DEFAULT] (0.47 autonomous design)'

# The 8 special-source pieces carry no bible `furniture` block: kind and cells
# chosen from their bible `use` text [DEFAULT].
SPECIAL_SHAPE = {
    'GDE.Item.BramblewicksSpareBlanket': ('floor', (2, 1)),  # "place on bed or bench"
    'GDE.Item.BridgekeepersTwinLantern': ('lighting', (1, 1)),  # "place on wall; ambient light"
    'GDE.Item.WatchEvidenceCabinetReplica': ('display', (2, 1)),  # "display owned artifacts"
    'GDE.Item.ShipwrightsHalfHullModel': ('wall', (3, 1)),  # "wall display"
    'GDE.Item.AcademyDemonstrationOrrery': ('display', (2, 2)),  # "display animated planets"
    'GDE.Item.CloisterReadingAlcove': ('reading', (3, 2)),  # "seating and book display"
    'GDE.Item.RelayKeepersWeatherBoard': ('wall', (2, 1)),  # "decorative wall board"
    'GDE.Item.GravityGardenTerrarium': ('display', (2, 2)),  # "display floating plants"
}
FINISH_CELLS = {1: (3, 1), 2: (3, 2), 3: (1, 1), 4: (4, 1)}  # panel, floor inlay, lantern, trim [DEFAULT]
REGION_HUE = {'H': 0.27, 'S': 0.57, 'M': 0.76, 'A': 0.12}
RARITY_SAT = {'Common': 0.22, 'Uncommon': 0.34, 'Rare': 0.48, 'Epic': 0.6, 'Legendary': 0.72}
REGION_OF_TIER = {1: 'H', 2: 'S', 3: 'M', 4: 'A'}


def h(text, salt=''):
    return int(hashlib.sha256((salt + text).encode('utf-8')).hexdigest()[:8], 16)


def rgb(hue, sat, val):
    r, g, b = colorsys.hsv_to_rgb(hue % 1.0, max(0.0, min(1.0, sat)), max(0.0, min(1.0, val)))
    return int(round(r * 255)), int(round(g * 255)), int(round(b * 255))


def colours(row, taken):
    """A colour pair from the region hue, the rarity and the id; unique per look."""
    base = REGION_HUE[row['region']]
    sat = RARITY_SAT.get(row['rarity'], 0.4)
    for attempt in range(64):
        k = h(row['id'], str(attempt))
        hue = base + ((k % 1000) / 1000 - 0.5) * 0.16
        val = 0.5 + ((k // 1000) % 1000) / 1000 * 0.38
        colour = rgb(hue, sat, val)
        accent = rgb(hue + 0.5, 0.55, 0.92)
        look = (row['kind'], tuple(row['cells']), colour)
        if look not in taken:
            taken.add(look)
            return colour, accent
    raise SystemExit(f'no distinct colour for {row["id"]}')


def lua_str(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--bible', required=True)
    ap.add_argument('--repo', default='.')
    args = ap.parse_args()
    bible, repo = Path(args.bible), Path(args.repo)
    items = json.loads((bible / C_DATA / 'Items_1500.json').read_text(encoding='utf-8'))
    recipes = json.loads((bible / F_DATA / 'Recipes_201.json').read_text(encoding='utf-8'))
    finishes = json.loads((bible / F_DATA / 'Architectural_Finishes_16.json').read_text(encoding='utf-8'))
    quests = set(re.findall(r'\n\t\tid = "(GDE\.Quest\.[^"]+)",',
                            (repo / 'src/shared/Config/Quests047.luau').read_text(encoding='utf-8')))
    pools = set(re.findall(r'\["(GDE\.Pool\.[^"]+)"\]',
                           (repo / 'src/shared/Config/DistrictPoolItems.luau').read_text(encoding='utf-8')))
    explore = (repo / 'src/shared/Config/Exploration047.luau').read_text(encoding='utf-8')
    live = set(re.findall(r'"([HSMA]\.D\d\d)"',
                          re.search(r'local districts: \{ string \} = \{([^}]*)\}', explore).group(1)))
    recipe_of = {r['output_item_id']: r['id'] for r in recipes
                 if str(r.get('output_item_id', '')).startswith('GDE.Furniture.')}

    rows = []
    for item in items:
        if item['category'] != 'furniture':
            continue
        acq = item['acquisition']
        block = item.get('furniture')
        if block:
            kind, cells, capacity = block['kind'], tuple(block['footprint_cells']), int(block.get('capacity') or 0)
        else:
            kind, cells = SPECIAL_SHAPE[item['id']]
            capacity = 0
        source, source_id = acq['kind'], acq['source_id']
        if source == 'loot':
            assert source_id in pools, f'{item["id"]}: unknown pool {source_id}'
            pending = source_id.split('.')[2] + '.' + source_id.split('.')[3] not in live
        elif source == 'quest_reward':
            source = 'quest'
            assert source_id in quests, f'{item["id"]}: quest {source_id} is not in Quests047'
            pending = True  # the right comes from the quest; no bag item is granted
        elif source == 'craft':
            assert recipe_of.get(item['id']) == source_id, f'{item["id"]}: recipe {source_id}'
            pending = True  # wave 2 (F-recipes) adds the recipe
        elif source == 'special_source':
            source = 'special'
            pending = True
        else:
            raise SystemExit(f'{item["id"]}: unknown acquisition {source}')
        rows.append({
            'id': item['id'], 'name': item['name'], 'category': 'furniture', 'kind': kind, 'cells': cells,
            'region': item['region'], 'tier': int(item['tier']), 'rarity': item['rarity'],
            'slots': int(item.get('inventory_slots') or 1), 'capacity': capacity,
            'set': item.get('collection'), 'source': source, 'sourceId': source_id, 'pending': pending,
        })
    assert len(rows) == 220, len(rows)
    assert len(recipe_of) == 44, len(recipe_of)

    for f in finishes:
        n = int(f['id'].rsplit('.', 1)[1])
        quest = f'GDE.Quest.Region.{f["region"]}.{1 if n <= 2 else 2}'  # [DEFAULT] chronicle split
        assert quest in quests, quest
        kind = {'wall': 'wall', 'floor': 'floor', 'lighting': 'lighting'}[f['kind']]
        rows.append({
            'id': f['id'], 'name': f['name'], 'category': 'finish', 'kind': kind, 'cells': FINISH_CELLS[n],
            'region': f['region'], 'tier': {'H': 1, 'S': 2, 'M': 3, 'A': 4}[f['region']], 'rarity': 'Rare',
            'slots': 0, 'capacity': 0, 'set': None, 'source': 'chronicle', 'sourceId': quest, 'pending': False,
        })
    assert sum(1 for r in rows if r['category'] == 'finish') == 16

    bosses = (repo / 'src/shared/Config/Items/Bosses047.luau').read_text(encoding='utf-8')
    for bid, name, tier in re.findall(
            r'id = "(GDE\.Boss\.\d+)",\s*kind = "Valuable",\s*displayName = "([^"]+)",\s*tier = (\d)', bosses):
        if name.endswith('Arena Diorama') or name.endswith('Witness Trophy'):
            diorama = name.endswith('Arena Diorama')
            rows.append({
                'id': bid, 'name': name, 'category': 'display', 'kind': 'diorama' if diorama else 'trophy',
                'cells': (2, 2) if diorama else (1, 1), 'region': REGION_OF_TIER[int(tier)], 'tier': int(tier),
                'rarity': 'Legendary', 'slots': 0, 'capacity': 0, 'set': None, 'source': 'display',
                'sourceId': bid, 'pending': False,
            })
    assert sum(1 for r in rows if r['category'] == 'display') == 32

    names = [r['name'] for r in rows]
    assert len(names) == len(set(names)), 'duplicate display names'
    taken = set()
    for r in sorted(rows, key=lambda r: r['id']):
        r['color'], r['accent'] = colours(r, taken)

    lines = [
        '--!strict',
        '-- 0.47 F housing: the curated placeable pieces. GENERATED by',
        '-- tools/audit/housing047.py from the bible (Items_1500 furniture,',
        '-- Recipes_201, Architectural_Finishes_16) and Config/Items/Bosses047:',
        '-- edit the generator, not this file. Ids are the bible / item ids (they',
        '-- reach saves: House.Decor, Unlocks "Furniture_<id>"); never rename them.',
        '--   category furniture : 220 curated pieces; finish : 16 architectural',
        '--   finishes; display : 32 boss display items (item-backed, Trophy Gallery)',
        '--   cells    : bible footprint (Config/Furniture.CellStuds studs per cell)',
        '--   source   : loot (district pool) | quest (district finale) | special',
        '--              (AcquisitionSources commission / cache) | craft (wave-2',
        '--              recipe) | chronicle (regional chronicle quest) | display',
        '--   pending  : no live way to get the bag item yet (the item template is',
        '--              sourcePending; quest / chronicle rights come from the quest)',
        f'--   color / accent: the distinct greybox pair (FA-0.47-08) {DEFAULT}',
        f'-- {DEFAULT}: the kind / cells of the 8 special pieces, finish cells and',
        '-- the chronicle split (finishes 1-2: Region.<R>.1, 3-4: Region.<R>.2).',
        '',
        'export type Row = {',
        '\tid: string,',
        '\tname: string,',
        '\tcategory: string,',
        '\tkind: string,',
        '\tcells: { number },',
        '\tregion: string,',
        '\ttier: number,',
        '\trarity: string,',
        '\tslots: number,',
        '\tcapacity: number,',
        '\tset: string?,',
        '\tsource: string,',
        '\tsourceId: string,',
        '\tpending: boolean,',
        '\tcolor: Color3,',
        '\taccent: Color3,',
        '}',
        '',
        'local C = Color3.fromRGB',
        '',
        'local rows: { Row } = {',
    ]
    for r in sorted(rows, key=lambda r: (r['category'], r['id'])):
        fields = [
            f'id = {lua_str(r["id"])}', f'name = {lua_str(r["name"])}', f'category = {lua_str(r["category"])}',
            f'kind = {lua_str(r["kind"])}', f'cells = {{ {r["cells"][0]}, {r["cells"][1]} }}',
            f'region = {lua_str(r["region"])}', f'tier = {r["tier"]}', f'rarity = {lua_str(r["rarity"])}',
            f'slots = {r["slots"]}', f'capacity = {r["capacity"]}',
        ]
        if r['set']:
            fields.append(f'set = {lua_str(r["set"])}')
        fields += [
            f'source = {lua_str(r["source"])}', f'sourceId = {lua_str(r["sourceId"])}',
            f'pending = {"true" if r["pending"] else "false"}',
            'color = C({}, {}, {})'.format(*r['color']), 'accent = C({}, {}, {})'.format(*r['accent']),
        ]
        lines.append('\t{ ' + ', '.join(fields) + ' },')
    lines += ['}', '', 'return rows', '']
    out = repo / 'src/shared/Config/Furniture047.luau'
    out.write_text('\n'.join(lines), encoding='utf-8', newline='\n')
    cats = {}
    for r in rows:
        key = f'{r["category"]}:{r["source"]}'
        cats[key] = cats.get(key, 0) + 1
    print(f'{len(rows)} rows', dict(sorted(cats.items())))


if __name__ == '__main__':
    main()
