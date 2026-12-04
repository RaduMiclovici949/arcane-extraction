"""0.47 Chapter F (lane F-recipes): the bible recipe catalogue (F03) as runtime data.

    rojo sourcemap default.project.json -o sourcemap.json
    lune run tools/audit/items047 <scratch>/items.json        (the live templates)
    python -I -X utf8 tools/audit/recipes047f.py --bible <bible root> --runtime <scratch>/items.json [--repo .]

Writes (then run StyLua on src):
  src/shared/Config/Recipes047F.luau      the 169 buildable bible recipes + 28 boss forges
  src/shared/Config/QuestCrafts047.luau   the 21 quest craft contracts (Quest_Craft_21)
  tests/fixtures/Recipes047F.json         bible rows the Lune tests compare against
  docs/audits/0.47/F/RECIPES.csv          one line per recipe (purpose audit)

Read from the bible as JSON only (untrusted data). Rules:
  * the 24 `legacy_reference` rows are audit records of canonical recipes
    (Config/Crafting): never re-emitted, only compared (tests);
  * a recipe whose output is a fishing bait is NOT built (founder FA-0.47-09);
  * inputs: `item_id` -> `valuables` (stash items by template), legacy
    materials -> `materials` (the Materials counters);
  * access (founder FA-0.47-10): tier <= 2 and no boss input -> "public" at the
    bible `public_station_id`; everything else "home" (the default);
  * duration_seconds is NOT used: the approved 0.46 M8.22 job lengths
    (Config/Crafting.TimedSeconds, T1 instant) govern [conflict noted in F/RECIPES.md];
  * a recipe is LIVE when every input has a live source (a legacy material,
    a template that is not sourcePending, or the output of another live
    recipe); its output joins LiveOutputs (Config/Items clears sourcePending).
  * boss forges (OB-F-04, [DEFAULT] (0.47 autonomous design)): every boss
    material without a bible recipe gets one exclusive recipe that forges its
    own boss's signature piece (Core Fragment -> Focus, Inscribed Plate ->
    Wardcoat).
"""
import argparse
import csv
import json
import re
from pathlib import Path

F_DATA = 'Chapters/0.47F_Housing_Crafting_and_Research/'
BAITS = {'GDE.Utility.0019', 'GDE.Utility.0026', 'GDE.Utility.0033', 'GDE.Utility.0040',
         'GDE.Utility.0051', 'GDE.Utility.0055', 'GDE.Utility.0062', 'GDE.Utility.0069'}
LEGACY = ['Cloth', 'Metal', 'Glass', 'Wood', 'Gem', 'Bone', 'Essence']
MAX_PUBLIC_TIER = 2
FORGE_COUNT = 3  # boss materials per forge [DEFAULT]
FORGE_GOLD = {1: 150, 2: 450, 3: 1200, 4: 3000}  # = Witness attunement gold by tier [DEFAULT]
EXTRA_CANONICAL = ['StarforgedMeteor', 'BookcaseBlueprint', 'OakTableBlueprint', 'PlanterBlueprint',
                   'DriedHerbScrolls', 'TapestryBlueprint', 'GasketCharges', 'SealedMendPlate',
                   'ColdBoundDraughts', 'FrostLanternBlueprint', 'BrassLockpicks', 'AnchorWardStone']


def lua_str(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'


def key(k):
    return k if re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', k) else f'[{lua_str(k)}]'


def lua(v):
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, str):
        return lua_str(v)
    if isinstance(v, list):
        return '{ ' + ', '.join(lua(x) for x in v) + ' }'
    if isinstance(v, dict):
        return '{ ' + ', '.join(f'{key(k)} = {lua(x)}' for k, x in v.items()) + ' }'
    return str(v)


def parse_materials(text):
    out = {}
    for part in filter(None, (p.strip() for p in (text or '').split(','))):
        name, count = (x.strip() for x in part.split('='))
        out[name] = int(count)
    return out


def boss_materials(repo):
    src = (repo / 'src/shared/Config/BossMaterials047.luau').read_text(encoding='utf8')
    rows = re.findall(r'item = "([^"]+)",\s*boss = "([^"]+)",\s*role = "(\w+)"', src)
    masterworks = {}
    for item, body in re.findall(r'item = "([^"]+)",.*?masterworks = \{([^}]*)\}', src, re.S):
        masterworks[item] = re.findall(r'"([^"]+)"', body)
    return [{'item': i, 'boss': b, 'role': r, 'masterworks': masterworks.get(i, [])} for i, b, r in rows]


def boss_keys(repo):
    src = (repo / 'src/shared/Config/BossGear047.luau').read_text(encoding='utf8')
    return {b: {'key': k, 'tier': int(t)} for b, k, t in
            re.findall(r'\{ boss = "([^"]+)", key = "(\w+)", tier = (\d), prefix', src)}


def quest_labels(repo):
    src = (repo / 'src/server/Util/AuthoredFieldQuests.luau').read_text(encoding='utf8')
    m = re.search(r'local ingredients: \{ \[string\]: string \} = \{\n(.*?)\n\}', src, re.S)
    if m:
        return dict(re.findall(r'\["([^"]+)"\] = "([^"]+)"', m.group(1)))
    # once moved into Config/QuestCrafts047, read the labels back from it
    src = (repo / 'src/shared/Config/QuestCrafts047.luau').read_text(encoding='utf8')
    return dict(re.findall(r'quest = "([^"]+)",\s*binding = "[^"]+",\s*input = "([^"]+)"', src))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--bible', required=True)
    ap.add_argument('--runtime', required=True)
    ap.add_argument('--repo', default='.')
    a = ap.parse_args()
    repo, bible = Path(a.repo), Path(a.bible) / F_DATA
    items = {r['id']: r for r in json.loads(Path(a.runtime).read_text(encoding='utf8'))['items']}
    recipes = json.loads((bible / 'Data/Recipes_201.json').read_text(encoding='utf8'))
    purpose_rows = {r['﻿recipe_id'] if '﻿recipe_id' in r else r['recipe_id']: r for r in
                    csv.DictReader((bible / 'Recipe_Purpose_Audit_201.csv').open(encoding='utf-8-sig'))}
    research_ids = [r['id'] for r in json.loads((bible / 'Data/Research_100.json').read_text(encoding='utf8'))]
    quest_crafts = json.loads((bible / 'Data/Quest_Craft_21.json').read_text(encoding='utf8'))

    legacy, rows, blocked = [], [], []
    for r in recipes:
        if 'legacy_reference' in r:
            ref = r['legacy_reference']
            legacy.append({
                'id': r['id'], 'output': ref['output_id'], 'count': int(ref['count']), 'station': ref['station'],
                'materials': parse_materials(ref['materials']), 'gold': int(ref['gold'] or 0),
                'workshopLevel': int(ref['workshop_level']) if ref['workshop_level'] else None,
                'valuables': parse_materials(ref['valuables']), 'purpose': r['quality_contract']['purpose'],
            })
            continue
        out = r['output_item_id']
        if out not in items:
            assert out in BAITS, f'{r["id"]}: output {out} has no template and is not a retired fishing bait'
            blocked.append({'id': r['id'], 'output': out, 'reason': 'FA-0.47-09 fishing retired (OB-F-26)'})
            continue
        req = r['requirements']
        materials, valuables = {}, {}
        for i in r['inputs']:
            if 'legacy_material_id' in i:
                assert i['legacy_material_id'] in LEGACY, i
                materials[i['legacy_material_id']] = materials.get(i['legacy_material_id'], 0) + i['quantity']
            else:
                assert i['item_id'] in items, f'{r["id"]}: input {i["item_id"]} has no template'
                valuables[i['item_id']] = valuables.get(i['item_id'], 0) + i['quantity']
        tier = r['station_tier']
        assert items[out]['tier'] == tier, f'{r["id"]}: output tier {items[out]["tier"]} != station tier {tier}'
        boss_input = any(v.startswith('GDE.Boss.') for v in valuables)
        public = tier <= MAX_PUBLIC_TIER and not boss_input
        row = {
            'id': r['id'], 'output': out, 'count': r['output_count'], 'where': r['station'], 'tier': tier,
            'facilityTier': tier, 'workshopLevel': 2 if r['station'] == 'Workshop' and tier >= 3 else None,
            'materials': materials, 'valuables': valuables or None, 'gold': r['gold_fee_candidate'] or None,
            'access': 'public' if public else 'home', 'publicStation': r['public_station_id'] if public else None,
            # FA-0.47-10: basic content at every hub's public station of its kind [DEFAULT]
            'publicStations': [f'SP.Public.{h}.{r["station"]}' for h in 'HSMA'
                               if f'SP.Public.{h}.{r["station"]}' != r['public_station_id']] if public else None,
            'research': req.get('research_id'), 'regionTier': req.get('region_tier'),
            'boss': req.get('boss_id'), 'quest': req.get('quest_id'),
        }
        if 'output_spell_id' in r:
            row['inscription'] = {
                'spell': r['output_spell_id'], 'starter': req['prior_starter_knowledge'],
                'firstGold': r['first_learning_gold_fee_candidate'],
                'knownGold': r['known_replacement_gold_fee_candidate'],
            }
            assert out == f'Spell_{r["output_spell_id"]}', r['id']
        row['_bible'] = {'duration': r['duration_seconds'], 'publicStation': r['public_station_id'],
                         'purpose': r['purpose'], 'site': r['site_id'], 'name': r['name']}
        rows.append(row)

    # OB-F-04: boss forges for every boss material without a bible recipe
    keys = boss_keys(repo)
    pieces = {}
    for t in items.values():
        m = re.match(r'^Boss\.(\w+)\.(Focus|Wardcoat)$', str(t.get('detail') or ''))
        if m:
            pieces[(m.group(1), m.group(2))] = t['id']
    used = {v for row in rows for v in (row['valuables'] or {}) if v.startswith('GDE.Boss.')}
    forges = []
    for mat in boss_materials(repo):
        if mat['item'] in used:
            continue
        info = keys[mat['boss']]
        tier, piece = info['tier'], 'Focus' if mat['role'] == 'Core' else 'Wardcoat'
        output = pieces[(info['key'], piece)]
        assert items[output]['tier'] == tier
        legacy_mats = ({'Wood': 4 * tier, 'Essence': 2 * tier} if piece == 'Focus'
                       else {'Cloth': 3 * tier, 'Bone': 2 * tier, 'Essence': 2 * tier})
        forges.append({
            'id': f'BossForge_{info["key"]}_{piece}', 'output': output, 'count': 1, 'where': 'Workshop',
            'tier': tier, 'facilityTier': tier, 'workshopLevel': 2 if tier >= 3 else None,
            'materials': legacy_mats, 'valuables': {mat['item']: FORGE_COUNT}, 'gold': FORGE_GOLD[tier],
            'access': 'home', 'publicStation': None, 'research': None, 'regionTier': tier,
            'boss': mat['boss'], 'quest': None, 'forge': mat['item'],
        })
    assert len(forges) == 28, len(forges)

    # live = every input has a live source (fixed point over crafted inputs)
    all_rows = rows + forges
    live_out, live = set(), set()
    # the C02 masterwork projects (Config/GearProjects) upgrade an owned piece
    # into their bible recipe's output: a live route of that output too
    projects = (repo / 'src/shared/Config/GearProjects.luau').read_text(encoding='utf8')
    for out in re.findall(r'output = "([^"]+)",\s*recipe = "GDE\.Recipe\.\d+"', projects):
        live_out.add(out)
    changed = True
    while changed:
        changed = False
        for row in all_rows:
            if row['id'] in live:
                continue
            ok = all(not items[v]['sourcePending'] or v in live_out for v in (row['valuables'] or {}))
            if ok:
                live.add(row['id'])
                live_out.add(row['output'])
                changed = True
    for row in all_rows:
        row['live'] = row['id'] in live
        row['pendingInputs'] = sorted(v for v in (row['valuables'] or {})
                                      if items[v]['sourcePending'] and v not in live_out)

    # ---- Config/Recipes047F.luau
    lines = ['--!strict',
             '-- 0.47 F (lane F-recipes): the bible recipe catalogue (F03, Recipes_201) and the',
             '-- boss material forges (OB-F-04). GENERATED by tools/audit/recipes047f.py: edit the',
             '-- generator, not this file. Ids are the bible recipe ids (they reach saves:',
             '-- Crafting.Jobs[facility].Recipe, Crafting.Tracked); never rename them.',
             '-- Config/Crafting merges List into Crafting.Recipes; Shared/Util/RecipeGates',
             '-- decides the gates; CraftingService settles. docs/audits/0.47/F/RECIPES.md.',
             '--   tier / facilityTier : bible station_tier (job tier, public tier, home facility tier)',
             '--   workshopLevel       : 2 for tier 3-4 Workshop recipes (0.46 Wand Workshop L2 rule)',
             '--   materials           : legacy Materials counters; valuables: stash items by template',
             '--   access              : "public" (tier <= 2, no boss input; served at its bible',
             '--                         publicStation and the same-kind station of the other hubs,',
             '--                         publicStations [DEFAULT]) or "home" (founder FA-0.47-10)',
             '--   research / regionTier / boss / quest : gates (bible requirements)',
             '--   inscription         : spell tome inscription (first-learning vs known-replacement fee)',
             '--   overflow            : a full stash sends the output to the recovery inbox',
             '-- Bible duration_seconds are not used: the approved 0.46 M8.22 job lengths govern.',
             '-- Boss forges: [DEFAULT] (0.47 autonomous design) 3 materials, legacy materials and',
             '-- gold = Witness attunement gold by tier. LiveOutputs: outputs of recipes whose',
             '-- every input has a live source (Config/Items clears their sourcePending).',
             '',
             'export type Inscription = { spell: string, starter: string, firstGold: number, knownGold: number }',
             'export type Row = {',
             '\tid: string,', '\toutput: string,', '\tcount: number,', '\twhere: string,', '\ttier: number,',
             '\tfacilityTier: number,', '\tworkshopLevel: number?,', '\tmaterials: { [string]: number },',
             '\tvaluables: { [string]: number }?,', '\tgold: number?,', '\taccess: string,',
             '\tpublicStation: string?,', '\tpublicStations: { string }?,', '\tresearch: string?,', '\tregionTier: number?,', '\tboss: string?,',
             '\tquest: string?,', '\tinscription: Inscription?,', '\tforge: string?, -- boss forge: the boss material it sinks',
             '}', '', 'local list: { Row } = {']
    for row in all_rows:
        lines.append('\t{')
        for k in ['id', 'output', 'count', 'where', 'tier', 'facilityTier', 'workshopLevel', 'materials',
                  'valuables', 'gold', 'access', 'publicStation', 'publicStations', 'research', 'regionTier', 'boss', 'quest',
                  'inscription', 'forge']:
            v = row.get(k)
            if v is not None:
                lines.append(f'\t\t{k} = {lua(v)},')
        lines.append('\t},')
    lines += ['}', '',
              '-- FA-0.47-09: recipes whose output is a fishing bait are never built (OB-F-26)',
              'local blocked = ' + lua([{'id': b['id'], 'output': b['output']} for b in blocked]), '',
              'local liveOutputs: { [string]: boolean } = {}',
              'for _, id in ' + lua(sorted(live_out)) + ' do', '\tliveOutputs[id] = true', 'end', '',
              'return table.freeze({', '\tList = list,', '\tBlocked = blocked,',
              '\tLiveOutputs = table.freeze(liveOutputs),', '})', '']
    (repo / 'src/shared/Config/Recipes047F.luau').write_text('\n'.join(lines), encoding='utf8')

    # ---- Config/QuestCrafts047.luau
    labels = quest_labels(repo)
    ql = ['--!strict',
          '-- 0.47 F (lane F-recipes): the 21 quest craft contracts (bible Quest_Craft_21) mapped',
          '-- onto their EXISTING authored quests (content/0.4.2 catalog, AuthoredFieldQuests).',
          '-- GENERATED by tools/audit/recipes047f.py. A contract is crafted at its quest anchors',
          '-- (public work bays: no property needed): the quest-supplied input (`input`, a labelled',
          '-- custody packet) becomes ONE quest output per requirement (CraftingService:',
          '-- FinishFieldRecipe), held in the quest instance\'s custody: quest-bound, never an',
          '-- inventory item, never saleable, exactly `count`, no generic replacement.',
          '',
          'export type Contract = { quest: string, binding: string, input: string, count: number, anchors: { string } }',
          '', 'local list: { Contract } = {']
    qrows = []
    for q in quest_crafts:
        anchors = [x for x in q['anchor_ids'].split(';') if x]
        assert len(anchors) == int(q['requirement_count']), q['id']
        qrows.append({'quest': q['quest_id'], 'binding': q['recipe_binding'], 'input': labels[q['quest_id']],
                      'count': int(q['requirement_count']), 'anchors': anchors})
        ql.append('\t' + lua(qrows[-1]) + ',')
    ql += ['}', '', 'local byQuest: { [string]: Contract } = {}', 'for _, contract in list do',
           '\tassert(byQuest[contract.quest] == nil, `Duplicate quest craft {contract.quest}`)',
           '\tbyQuest[contract.quest] = table.freeze(contract)', 'end', '',
           'return table.freeze({ List = table.freeze(list), ByQuest = table.freeze(byQuest) })', '']
    (repo / 'src/shared/Config/QuestCrafts047.luau').write_text('\n'.join(ql), encoding='utf8')

    # ---- fixture
    fixture = {
        'legacy': legacy,
        'extraCanonical': EXTRA_CANONICAL,
        'recipes': {row['id']: {k: row[k] for k in ['output', 'tier', 'where', 'access', 'live', 'pendingInputs']}
                    | {'publicStation': row['_bible']['publicStation'], 'duration': row['_bible']['duration'],
                       'gold': row['gold'], 'research': row['research'], 'boss': row['boss'],
                       'quest': row['quest']} for row in rows},
        'forges': {f['id']: {'output': f['output'], 'forge': f['forge'], 'boss': f['boss'], 'live': f['live']}
                   for f in forges},
        'blocked': blocked,
        'researchIds': research_ids,
        'questCrafts': qrows,
        'bibleCount': len(recipes),
    }
    (repo / 'tests/fixtures/Recipes047F.json').write_text(json.dumps(fixture, indent=1, sort_keys=True) + '\n',
                                                         encoding='utf8')

    # ---- docs CSV (purpose audit, one line per recipe)
    with (repo / 'docs/audits/0.47/F/RECIPES.csv').open('w', encoding='utf8', newline='') as fh:
        w = csv.writer(fh)
        w.writerow(['recipe_id', 'disposition', 'output', 'output_kind', 'tier', 'station', 'access',
                    'public_station', 'gates', 'live', 'pending_inputs', 'category', 'purpose'])
        for ref in legacy:
            w.writerow([ref['id'], 'CANONICAL (preserved, bible audit record)', ref['output'],
                        items[ref['output']]['kind'], items[ref['output']]['tier'], ref['station'], 'canonical', '',
                        f'workshopLevel {ref["workshopLevel"]}' if ref['workshopLevel'] else '', 'yes', '',
                        purpose_rows.get(ref['id'], {}).get('category', ''), ref['purpose']])
        for rid in EXTRA_CANONICAL:
            w.writerow([rid, 'CANONICAL (preserved, not in the bible)', '', '', '', '', 'canonical', '', '', 'yes',
                        '', '', 'see F/RECIPES.md §1'])
        for row in rows:
            gates = '; '.join(f'{g} {row[g]}' for g in ['research', 'regionTier', 'boss', 'quest'] if row.get(g))
            if row.get('inscription'):
                ins = row['inscription']
                gates = (gates + '; ' if gates else '') + (
                    f'inscription {ins["spell"]} (starter {ins["starter"]}, first {ins["firstGold"]} g / known '
                    f'{ins["knownGold"]} g)')
            w.writerow([row['id'], 'IMPLEMENTED', row['output'], items[row['output']]['kind'], row['tier'],
                        row['where'], row['access'], row['publicStation'] or '', gates,
                        'yes' if row['live'] else 'no', ' '.join(row['pendingInputs']),
                        purpose_rows.get(row['id'], {}).get('category', ''), row['_bible']['purpose']])
        for f in forges:
            w.writerow([f['id'], 'IMPLEMENTED (OB-F-04 boss forge, [DEFAULT])', f['output'],
                        items[f['output']]['kind'], f['tier'], 'Workshop', 'home', '', f'boss {f["boss"]}',
                        'yes' if f['live'] else 'no', '', 'boss material sink', f'sinks {f["forge"]}'])
        for b in blocked:
            w.writerow([b['id'], 'NOT BUILT (FA-0.47-09)', b['output'], '', '', '', '', '', '', 'no', '', 'fishing',
                        b['reason']])

    print(f'recipes {len(rows)} (+{len(forges)} forges), blocked {len(blocked)}, live {len(live)}, '
          f'live outputs {len(live_out)}, legacy {len(legacy)}, quest crafts {len(qrows)}')


if __name__ == '__main__':
    main()
