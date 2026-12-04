"""0.47 Chapter E02: boss signature reward pools and their item templates.

    python -I tools/audit/bosses047.py --bible <bible root> [--repo .]

Writes (run StyLua on src afterwards):
  src/shared/Config/Items/Bosses047.luau      templates for the signature pool
      items (bible GDE.Boss.0001..0128), adapted to the runtime item model
  src/shared/Config/BossSignaturePools.luau   the 16 per-boss signature pools
      (bible Boss_Reward_Pools_16), entry weights out of the bible denominator

Adaptation ([DEFAULT] (0.47 autonomous design), same rules as Chapter C01):
  Focus           -> Wand, tier gear value, trait Boss.<key>.Focus (0.47 E
                     closure FA-0.47-06: the boss's own trait, Config/BossGear047)
  Wardcoat        -> Armor, plates = tier, tier gear value, trait Boss.<key>.Wardcoat
  Core Fragment / Inscribed Plate -> Material, a DISTINCT stash item (no
                     materialId: never collapses into Essence / Metal; the
                     bible commissions and masterworks consume it by UID)
  Arena Diorama   -> Valuable souvenir (placeable furniture is F)
  Witness Trophy  -> Valuable (challenge-only entry)
  Recovered Emblem-> Valuable
  valuables: value clamped into the inherited tier x rarity band, 2 bag slots
  Perfect Echo (Mythical collectible): NOT templated. Mythical / Divine stay
      the eight FD46-02 jackpot collectibles and the boss jackpot draw is the
      only Mythical path from a boss (Chapter C rule): its weight is empty.
0.47 E seams (OB-E-12): every template has a live source (the signature roll
of its boss, behind Bosses047; the challenge-only entries since all 16 bosses
have a challenge), so none is sourcePending; Grimoire Armory / Artifacts /
Arcana versions were bumped for them.
0.47 E closure (FA-0.47-06) also writes:
  the 16 Witness Seals (BossSeal_<key>, challenge-only Material)
  src/shared/Config/BossMaterials047.luau  the 32 boss materials with their
      Chapter F applications (bible Material_Service_Sinks commission and the
      Recipes_201 masterworks that consume them; none = an OB-F-04 gap)
  docs/audits/0.47/E/BOSS_REWARDS.md      the reconciliation table between
      <!-- bossrewards:generated:start --> / end
The bible archive is untrusted data: read as JSON only.
"""
import argparse
import collections
import json
import re
from pathlib import Path

C_DATA = 'Chapters/0.47C_Equipment_and_Economy/Data/Items_1500.json'
E_DATA = 'Chapters/0.47E_Bosses_Enemies_and_World_Events/Data/Boss_Reward_Pools_16.json'
F_SINKS = 'Chapters/0.47F_Housing_Crafting_and_Research/Data/Material_Service_Sinks.json'
F_RECIPES = 'Chapters/0.47F_Housing_Crafting_and_Research/Data/Recipes_201.json'
# boss id -> Config/BossGear047 key (same table as BossGear047.Bosses)
BOSS_KEYS = {
    'H.B1': 'WeirBell', 'H.B2': 'BlackstoneHound', 'S.B1': 'BellDiver', 'S.B2': 'Exchequer',
    'M.B1': 'ErrataChoir', 'M.B2': 'RelayCustodian', 'A.B1': 'CrownProxy', 'A.B2': 'LastAnchorage',
    'GDE.Boss.01': 'Reedwheel', 'GDE.Boss.02': 'Mournroot', 'GDE.Boss.03': 'Galeheart',
    'GDE.Boss.04': 'Tempest', 'GDE.Boss.05': 'Asterion', 'GDE.Boss.06': 'Gatekeeper',
    'GDE.Boss.07': 'Vharax', 'GDE.Boss.08': 'HorizonSentinel',
}
GEAR_VALUE = {1: 30, 2: 120, 3: 400, 4: 1200}


def bands(repo):
    text = (repo / 'src/shared/Config/Items/Valuables.luau').read_text(encoding='utf-8')
    out = collections.defaultdict(list)
    for tier, gold, rarity in re.findall(r'tier = (\d),\s*goldValue = (\d+),\s*rarity = "(\w+)"', text):
        out[(int(tier), rarity)].append(int(gold))
    return {k: (min(v), max(v)) for k, v in out.items()}


def adapt(item, band, key=None):
    tier = int(item['tier'])
    name = item['name']
    base = {'id': item['id'], 'displayName': name, 'tier': tier, 'rarity': item['rarity']}
    if name.endswith('Perfect Echo'):
        return None
    if name.endswith('Focus'):
        return dict(base, kind='Wand', goldValue=GEAR_VALUE[tier], trait=f'Boss.{key}.Focus')
    if name.endswith('Wardcoat'):
        return dict(base, kind='Armor', goldValue=GEAR_VALUE[tier], plates=tier, trait=f'Boss.{key}.Wardcoat')
    if name.endswith('Core Fragment') or name.endswith('Inscribed Plate'):
        return dict(base, kind='Material', goldValue=0)
    lo, hi = band[(tier, item['rarity'])]
    return dict(base, kind='Valuable', goldValue=min(hi, max(lo, int(item['gold_value']))), slots=2)


def lua(value):
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, bool):
        return 'true' if value else 'false'
    return str(value)


def trait_names(repo):
    """Config/BossGear047 trait display names: key -> (focus name, wardcoat name)."""
    text = (repo / 'src/shared/Config/BossGear047.luau').read_text(encoding='utf-8')
    out = {}
    for key in BOSS_KEYS.values():
        m = re.search(r'\n\t' + key + r' = \{\n\t\tFocus = \{\n\t\t\tdisplayName = "([^"]+)".*?\n\t\tWardcoat = \{\n\t\t\tdisplayName = "([^"]+)"', text, re.S)
        assert m, f'BossGear047 has no design for {key}'
        out[key] = (m.group(1), m.group(2))
    return out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--bible', required=True)
    parser.add_argument('--repo', default='.')
    args = parser.parse_args()
    bible, repo = Path(args.bible), Path(args.repo)
    items = json.loads((bible / C_DATA).read_text(encoding='utf-8'))
    pools = json.loads((bible / E_DATA).read_text(encoding='utf-8'))
    sinks = json.loads((bible / F_SINKS).read_text(encoding='utf-8'))
    recipes = json.loads((bible / F_RECIPES).read_text(encoding='utf-8'))
    by_id = {row['id']: row for row in items if str(row.get('id', '')).startswith('GDE.Boss.0')}
    boss_of = {}
    for pool in pools:
        for entry in pool['entries']:
            boss_of[entry['item_id']] = pool['boss_id']
    band = bands(repo)
    names = trait_names(repo)
    order = ['id', 'kind', 'displayName', 'tier', 'goldValue', 'rarity', 'trait', 'plates', 'materialId', 'slots']
    lines = [
        '--!strict',
        '-- 0.47 E02: templates for the boss signature pool items (bible GDE.Boss.0001..0128).',
        '-- GENERATED by tools/audit/bosses047.py (adaptation rules in its header):',
        '-- edit the generator, not this file. Ids are the bible ids (stable: saves).',
        '-- [DEFAULT] (0.47 autonomous design): kinds, values, traits, materials.',
        '-- Live source: the boss signature roll (Bosses047 flag), so no template is',
        '-- sourcePending (0.47 E seams OB-E-12; Grimoire chapter versions bumped).',
        '-- 0.47 E closure (FA-0.47-06): Focus / Wardcoat carry their boss trait',
        '-- (Config/BossGear047), the two boss materials are distinct items, and the',
        '-- 16 Witness Seals (challenge-only, BossSeal_<key>) are appended.',
        '',
        'local Types = require(script.Parent.Types)',
        '',
        'local items: { Types.ItemTemplate } = {',
    ]
    templates = {}
    for item_id in sorted(by_id):
        key = BOSS_KEYS[boss_of[item_id]]
        t = adapt(by_id[item_id], band, key)
        if not t:
            continue
        templates[item_id] = t
        lines.append('\t{')
        for k in order:
            if k in t:
                lines.append(f'\t\t{k} = {lua(t[k])},')
        lines.append('\t},')
    seals = {}
    for pool in pools:
        boss = pool['boss_id']
        key = BOSS_KEYS[boss]
        focus = next(by_id[e['item_id']] for e in pool['entries'] if by_id[e['item_id']]['name'].endswith('Focus'))
        prefix = focus['name'][: -len(' Focus')]
        seal = dict(id=f'BossSeal_{key}', kind='Material', displayName=f'{prefix} Witness Seal',
                    tier=int(focus['tier']), goldValue=0, rarity='Epic')
        seals[boss] = seal
        lines.append('\t{')
        for k in order:
            if k in seal:
                lines.append(f'\t\t{k} = {lua(seal[k])},')
        lines.append('\t},')
    lines += ['}', '', 'return items', '']
    (repo / 'src/shared/Config/Items/Bosses047.luau').write_text('\n'.join(lines), encoding='utf-8')

    out = [
        '--!strict',
        '-- 0.47 E02: one signature pool per permanent boss (bible Boss_Reward_Pools_16).',
        '-- GENERATED by tools/audit/bosses047.py: edit the generator, not this file.',
        '-- weight out of `denominator`; the rest is empty. requiresChallenge = the',
        '-- weight is empty unless the player passed the boss challenge. excluded =',
        '-- the entry is never rolled (its weight is empty): Mythical collectibles',
        '-- stay the FD46-02 jackpot (Config/BossPools). Rules: server Util/BossJackpot.',
        '',
        'return {',
    ]
    for pool in pools:
        out.append('\t{')
        out.append(f'\t\tid = {lua(pool["id"])},')
        out.append(f'\t\tboss = {lua(pool["boss_id"])},')
        out.append(f'\t\tdenominator = {pool["denominator"]},')
        out.append('\t\tentries = {')
        for entry in pool['entries']:
            row = by_id[entry['item_id']]
            fields = [f'item = {lua(entry["item_id"])}', f'weight = {entry["weight"]}']
            if entry['requires_challenge']:
                fields.append('requiresChallenge = true')
            if adapt(row, band, BOSS_KEYS[pool['boss_id']]) is None:
                fields.append('excluded = "jackpot"')
            out.append('\t\t\t{ ' + ', '.join(fields) + ' },')
        out.append('\t\t},')
        out.append('\t},')
    out += ['}', '']
    (repo / 'src/shared/Config/BossSignaturePools.luau').write_text('\n'.join(out), encoding='utf-8')

    # 0.47 E closure: the 32 boss materials and their Chapter F applications
    sink_by_item = {row['item_id']: row for row in sinks if str(row.get('item_id', '')).startswith('GDE.Boss.')}
    uses = collections.defaultdict(list)
    for recipe in recipes:
        for ingredient in recipe.get('inputs') or []:
            if str(ingredient.get('item_id', '')).startswith('GDE.Boss.'):
                uses[ingredient['item_id']].append(recipe['id'])
    mat = [
        '--!strict',
        '-- 0.47 E closure (FA-0.47-06, OB-E-18): the 32 boss materials (each boss\'s',
        '-- Core Fragment and Inscribed Plate). GENERATED by tools/audit/bosses047.py',
        '-- from the bible (Boss_Reward_Pools_16, F Material_Service_Sinks, F',
        '-- Recipes_201): edit the generator, not this file.',
        '-- Each is a distinct Material template (Config/Items/Bosses047, no',
        '-- materialId: never Essence / Metal), dropped only by its boss\'s signature',
        '-- roll. `commission` = the bible boss-material commission (Chapter F',
        '-- material service; OB-F-04), `masterworks` = the bible F recipes that',
        '-- consume it, `gap` = "OB-F-04" when no recipe consumes it yet (F adds one).',
        '',
        'export type Material = {',
        '\titem: string,',
        '\tboss: string,',
        '\trole: "Core" | "Plate",',
        '\tcommission: { id: string, site: string, npc: string, xp: number, reputation: number },',
        '\tmasterworks: { string },',
        '\tgap: string?,',
        '}',
        '',
        'local list: { Material } = {',
    ]
    for item_id in sorted(templates):
        t = templates[item_id]
        if t['kind'] != 'Material':
            continue
        sink = sink_by_item[item_id]
        role = 'Core' if t['displayName'].endswith('Core Fragment') else 'Plate'
        recs = uses.get(item_id, [])
        mat.append('\t{')
        mat.append(f'\t\titem = {lua(item_id)},')
        mat.append(f'\t\tboss = {lua(boss_of[item_id])},')
        mat.append(f'\t\trole = {lua(role)},')
        mat.append('\t\tcommission = { id = %s, site = %s, npc = %s, xp = %d, reputation = %d },' % (
            lua(sink['id']), lua(sink['site_id']), lua(sink['npc_id']),
            sink['output']['profession_xp'], sink['output']['region_reputation']))
        mat.append('\t\tmasterworks = { ' + ', '.join(lua(r) for r in recs) + (' },' if recs else '},'))
        if not recs:
            mat.append('\t\tgap = "OB-F-04",')
        mat.append('\t},')
    mat += ['}', '', 'local byItem: { [string]: Material } = {}', 'for _, m in list do', '\tbyItem[m.item] = table.freeze(m)', 'end', '',
            'return table.freeze({ List = table.freeze(list), ByItem = table.freeze(byItem) })', '']
    (repo / 'src/shared/Config/BossMaterials047.luau').write_text('\n'.join(mat), encoding='utf-8')

    # reconciliation table (docs/audits/0.47/E/BOSS_REWARDS.md)
    chapter = {'Wand': 'Armory', 'Armor': 'Armory', 'Material': 'Arcana', 'Valuable': 'Artifacts'}
    rows = ['| Boss | Pool entry (weight /10000) | Item | Name | Kind | Function | Source | Grimoire |',
            '|---|---|---|---|---|---|---|---|']
    for pool in pools:
        boss = pool['boss_id']
        key = BOSS_KEYS[boss]
        for entry in pool['entries']:
            item_id = entry['item_id']
            name = by_id[item_id]['name']
            t = templates.get(item_id)
            if t is None:
                kind, func, source, gri = 'Valuable', 'collectible (Perfect Echo, Mythical; display, certificate)', 'share of the boss jackpot outcome (FA-0.47-05; pool weight empty)', 'Artifacts'
            else:
                kind = t['kind']
                gri = chapter[kind]
                if kind == 'Wand':
                    func = f'Focus trait **{names[key][0]}** (`Boss.{key}.Focus`)'
                elif kind == 'Armor':
                    func = f'Wardcoat trait **{names[key][1]}** (`Boss.{key}.Wardcoat`)'
                elif kind == 'Material':
                    recs = uses.get(item_id, [])
                    func = 'boss material: commission `%s`%s' % (sink_by_item[item_id]['id'], ('; masterworks ' + ', '.join(recs)) if recs else '; masterwork gap OB-F-04')
                elif name.endswith('Witness Trophy'):
                    func = 'collectible trophy (display)'
                elif name.endswith('Arena Diorama'):
                    func = 'collectible diorama (display; furniture F/G)'
                else:
                    func = 'collectible emblem (display)'
                source = 'signature roll' + (', challenge only' if entry['requires_challenge'] else '')
            rows.append(f'| {boss} | {item_id} ({entry["weight"]}) | `{item_id}` | {name} | {kind} | {func} | {source} | {gri} |')
        seal = seals[boss]
        rows.append(f'| {boss} | challenge reward (guaranteed) | `{seal["id"]}` | {seal["displayName"]} | Material | Witness attunement of this boss\'s Focus / Wardcoat | boss challenge, same activity claim | Arcana |')
    doc = repo / 'docs/audits/0.47/E/BOSS_REWARDS.md'
    text = doc.read_text(encoding='utf-8')
    a, b = '<!-- bossrewards:generated:start -->', '<!-- bossrewards:generated:end -->'
    head, rest = text.split(a)
    _, tail = rest.split(b)
    body = '\n\n_Generated by `tools/audit/bosses047.py`: every boss reward entry, its runtime item and binding._\n\n' + '\n'.join(rows) + '\n\n'
    doc.write_text(head + a + body + b + tail, encoding='utf-8')


if __name__ == '__main__':
    main()
