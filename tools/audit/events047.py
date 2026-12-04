"""0.47 Chapter E03: world events, generated from the bible candidates.

    python -I tools/audit/events047.py --bible <bible root> [--repo .]
    stylua src/shared/Config/Events047.luau

Writes src/shared/Config/Events047.luau from Chapters/0.47E.../Data/Events_80.json
(and Bestiary_80.json for the habitat of the new GDE.Enemy candidates):

* the 28 existing EVn:<region> variants as a crosswalk only (runtime id
  EVn.<region>; they keep running through AuthoredFieldEvents, unchanged);
* the 40 district events GDE.Event.<R>.D<nn> and the 12 chains
  GDE.Event.<R>.Chain.<n>, with one verb per phase.

Verb of a phase [DEFAULT] (0.47 autonomous design): the earliest verb keyword
of its objective (chains: the text after the first ';'), one of the eight
event kinds; then the event's own kind is guaranteed on one phase (the 'work'
phase, else the last one) when no phase classified to it.
Encounter [DEFAULT]: a catalog candidate (X.En) is used as is; a new
bestiary candidate (GDE.Enemy.nn) uses the catalog enemy that lives in its
bestiary habitat district; 'flee' / 'elite' roles and districts without one
fall back to the region's pressure enemy (X.E3). Only existing types.
The bible archive is untrusted data: read as JSON only.
"""
import argparse
import json
from pathlib import Path

E_DATA = 'Chapters/0.47E_Bosses_Enemies_and_World_Events/Data'
OUT = 'src/shared/Config/Events047.luau'
KINDS = ['rescue', 'containment', 'defense', 'traversal', 'investigation', 'restoration', 'escort', 'purification']
KEYWORDS = {
    'defense': ['defend', 'defeat', 'hold the', 'repel', 'protect', 'destroy'],
    'escort': ['escort', 'shepherd', 'accompany'],
    'rescue': ['rescue', 'carry', 'guide', 'recover', 'retrieve', 'gather', 'collect', 'catch', 'serve', 'reunite',
               'offer', 'deliver', 'return '],
    'containment': ['contain', 'seal', 'trap', 'cage', 'pin '],
    'purification': ['purify', 'cleanse', 'release', 'sever', 'calm', 'soothe', 'dispel', 'free '],
    'restoration': ['restore', 'repair', 'redirect', 'assemble', 'rebuild', 'vent', 'light', 'mend', 'reset',
                    'stabilize', 'ground', 'tune', 'replant', 'rewind'],
    'traversal': ['follow', 'cross', 'track', 'reach', 'climb', 'trace', 'navigate', 'walk', 'enter'],
    'investigation': ['identify', 'listen', 'find', 'locate', 'discover', 'match', 'inspect', 'read', 'examine',
                      'study', 'weigh', 'compare', 'use detect', 'decipher', 'tell '],
}


def classify(text: str) -> str | None:
    low = ' ' + text.lower()
    best, at = None, None
    for verb, words in KEYWORDS.items():
        for word in words:
            i = low.find(' ' + word)
            if i >= 0 and (at is None or i < at):
                best, at = verb, i
    return best


def lua(value) -> str:
    if value is None:
        return 'nil'
    if isinstance(value, bool):
        return 'true' if value else 'false'
    if isinstance(value, int):
        return str(value)
    if isinstance(value, str):
        return '"' + value.replace('\\', '\\\\').replace('"', '\\"').replace('\n', ' ') + '"'
    if isinstance(value, list):
        return '{ ' + ', '.join(lua(v) for v in value) + ' }'
    if isinstance(value, dict):
        return '{ ' + ', '.join(f'{k} = {lua(v)}' for k, v in value.items() if v is not None) + ' }'
    raise TypeError(value)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--bible', required=True)
    ap.add_argument('--repo', default='.')
    args = ap.parse_args()
    repo = Path(args.repo)
    data = Path(args.bible) / E_DATA
    rows = json.loads((data / 'Events_80.json').read_text(encoding='utf-8'))
    habitat = {b['encounter_id']: b.get('habitat') for b in json.loads((data / 'Bestiary_80.json').read_text(encoding='utf-8'))}
    enemies = json.loads((repo / 'content/0.4.2/catalog/enemies.json').read_text(encoding='utf-8'))
    catalog = {e['id']: e for e in enemies}
    by_habitat = {e['habitat']: e for e in enemies}
    events_cfg = {}

    def encounter(candidate: str, region: str):
        fighter = lambda e: e is not None and e['mechanic'] not in ('flee', 'elite')  # noqa: E731
        if candidate in catalog:
            enemy, source = catalog[candidate], 'catalog'
        else:
            enemy, source = by_habitat.get(habitat.get(candidate) or ''), 'bestiary-habitat'
        if not fighter(enemy):
            enemy, source = catalog[f'{region}.E3'], 'region-pressure'
        return {'candidate': candidate, 'enemy': enemy['id'], 'source': source}

    existing, events, chains = [], [], []
    for row in rows:
        if 'source_variant' in row:
            v = row['source_variant']
            existing.append({'source': row['source_key'], 'runtime': row['source_key'].replace(':', '.'),
                             'event': row['event_id'], 'region': v['region'], 'district': v['district'],
                             'name': v['name'], 'reward': v['reward']})
            continue
        chain = 'predecessors' in row
        phases = []
        for p in row['phases']:
            text = p['objective']
            if chain and ';' in text:
                text = text.split(';', 1)[1]
            phases.append({'id': p['id'], 'site': p.get('site_id') or p['site'],
                           'target': p.get('target_id') or (p['id'] + '.work'),
                           'verb': classify(text), 'objective': p['objective']})
        row['_phases'] = phases
        (chains if chain else events).append(row)
        events_cfg[row['id']] = row
    for row in events + chains:
        phases = row['_phases']
        if row['kind'] == 'chain':
            for i, p in enumerate(phases):
                pred = events_cfg[row['predecessors'][i]]
                if p['verb'] is None:
                    p['verb'] = pred['kind']
            continue
        for p in phases:
            p['verb'] = p['verb'] or row['kind']
        if not any(p['verb'] == row['kind'] for p in phases):
            pick = next((p for p in phases if p['target'].endswith('.work')), phases[-1])
            pick['verb'] = row['kind']
            pick['forced'] = True

    out = []
    w = out.append
    w('--!strict')
    w('-- 0.47 E03 world events (bible Data/Events_80.json). GENERATED by')
    w('-- tools/audit/events047.py: edit the generator, not this file. Ids are the bible')
    w('-- ids and are stable (receipts and other lanes name them). Data only; the rules')
    w('-- are Shared/Util/DistrictEvents047, the runtime WorldService +')
    w('-- server Util/DistrictEventField047. Behind the WorldEvents047 flag.')
    w('--   Existing : the 28 EVn:<region> variants already run by AuthoredFieldEvents;')
    w('--              crosswalk only (runtime id EVn.<region>), never a second copy.')
    w('--   Events   : 40 district events, Chains: 12 chains (predecessors must succeed).')
    w('-- Phase verbs and encounter types are [DEFAULT] (0.47 autonomous design), see')
    w('-- the generator header. Names and objectives are data (like item names).')
    w('')
    w('export type Phase = { id: string, site: string, target: string, verb: string, objective: string, forced: boolean? }')
    w('export type Encounter = { candidate: string, enemy: string, source: string }')
    w('export type Def = {')
    w('\tid: string,')
    w('\tregion: string,')
    w('\tdistrict: string,')
    w('\tkind: string,')
    w('\tchain: boolean,')
    w('\tname: string,')
    w('\ttrigger: string, -- "schedule" | "anomaly" | "chain"')
    w('\tanomaly: string?,')
    w('\tseconds: number,')
    w('\trewardPool: string,')
    w('\tencounter: Encounter?,')
    w('\tpredecessors: { string }?,')
    w('\tphases: { Phase },')
    w('}')
    w('export type Existing = { source: string, runtime: string, event: string, region: string, district: string, name: string, reward: string }')
    w('')
    w('local existing: { Existing } = {')
    for e in existing:
        w('\t' + lua(e) + ',')
    w('}')
    w('')
    w('local list: { Def } = {')
    for row in events + chains:
        chain = row['kind'] == 'chain'
        trig = row['trigger']
        trigger = 'chain' if chain else ('schedule' if trig.startswith('eligible') else 'anomaly')
        w('\t{')
        w(f'\t\tid = {lua(row["id"])},')
        w(f'\t\tregion = {lua(row["region"])},')
        w(f'\t\tdistrict = {lua(row["district_id"])},')
        w(f'\t\tkind = {lua(row["kind"])},')
        w(f'\t\tchain = {lua(chain)},')
        w(f'\t\tname = {lua(row["name"])},')
        w(f'\t\ttrigger = {lua(trigger)},')
        if trigger == 'anomaly':
            w(f'\t\tanomaly = {lua(trig)},')
        w(f'\t\tseconds = {row["duration_seconds"]},')
        w(f'\t\trewardPool = {lua(row["reward_pool"])},')
        if not chain:
            w(f'\t\tencounter = {lua(encounter(row["candidate_encounter_id"], row["region"]))},')
        else:
            w(f'\t\tpredecessors = {lua(row["predecessors"])},')
        w('\t\tphases = {')
        for p in row['_phases']:
            w('\t\t\t' + lua({k: p[k] for k in ('id', 'site', 'target', 'verb', 'objective', 'forced') if k in p}) + ',')
        w('\t\t},')
        w('\t},')
    w('}')
    w('')
    w('local byId: { [string]: Def } = {}')
    w('for _, def in list do')
    w('\tassert(byId[def.id] == nil, `Duplicate event {def.id}`)')
    w('\tbyId[def.id] = def')
    w('end')
    w('local existingByRuntime: { [string]: Existing } = {}')
    w('for _, row in existing do')
    w('\tassert(existingByRuntime[row.runtime] == nil and byId[row.runtime] == nil, `Duplicate event {row.runtime}`)')
    w('\texistingByRuntime[row.runtime] = row')
    w('end')
    w('')
    w('local function deepFreeze<T>(value: T): T')
    w('\tif type(value) == "table" and not table.isfrozen(value :: any) then')
    w('\t\tfor _, child in value :: any do')
    w('\t\t\tdeepFreeze(child)')
    w('\t\tend')
    w('\t\ttable.freeze(value :: any)')
    w('\tend')
    w('\treturn value')
    w('end')
    w('')
    w('return deepFreeze({')
    w('\tVersion = 1,')
    w('\tKinds = { ' + ', '.join(lua(k) for k in KINDS) + ' },')
    w('\tExisting = existing,')
    w('\tExistingByRuntime = existingByRuntime,')
    w('\tList = list,')
    w('\tById = byId,')
    w('})')
    (repo / OUT).write_text('\n'.join(out) + '\n', encoding='utf-8', newline='\n')
    from collections import Counter
    print(len(existing), len(events), len(chains))
    print(Counter(p['verb'] for r in events + chains for p in r['_phases']))
    print('forced', sum(1 for r in events for p in r['_phases'] if p.get('forced')))
    print(Counter(encounter(r['candidate_encounter_id'], r['region'])['source'] for r in events))


if __name__ == '__main__':
    main()
