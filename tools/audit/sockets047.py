"""0.47 Chapter B02: reconciles the 1600 planning loot sockets with the live runtime sockets.

    rojo sourcemap default.project.json -o sourcemap.json
    lune run tools/audit/sockets047 <scratch>/runtime.json
    python -I tools/audit/sockets047.py --bible <extracted bible root> --runtime <scratch>/runtime.json [--repo .]

Writes docs/audits/0.47/B/SOCKETS.md (summary), SOCKETS.csv (one row per
planning socket plus one per runtime socket no planning id names),
POOLS.csv (the 120 candidate pools and their runtime form) and
ACQUISITION.csv (the 80 special sources and where their trigger / socket is).

Identities are never inferred from counts. A planning socket maps to a
runtime socket only by
  MAPPED_ID       same id (authored AuthoredWorld socket),
  MAPPED_ALIAS    same id as the 0.45 catalog alias of a retained Hollowmere
                  container (Config/IdCrosswalk, founder 2026-12-02),
  MAPPED_SEMANTIC an explicit, reviewed site correspondence (SEMANTIC below;
                  same district, compatible access and container role, a
                  retained container that has no other planning identity),
otherwise it is PLANNED with the chapter that builds its physical anchor
(D) and the runtime archetype / pool it will use. The bible archive is
untrusted data: it is only read as JSON/CSV.
"""
import argparse
import collections
import csv
import json
from pathlib import Path

CHAPTER = 'Chapters/0.47B_Expeditions_Loot_and_Extraction/Data'
OUT = 'docs/audits/0.47/B'

# candidate access -> runtime access (LootService / LootTables.SocketArchetypes)
ACCESS = {
    'public': 'public',
    'guarded': 'guarded',
    'restricted': 'restricted',
    'permit or public commission': 'permit or public commission',
    'public commission': 'permit or public commission',
    'public route': 'public',
    'restricted: authorized permit or existing crime flow': 'restricted',
}

# Reviewed semantic bindings (0.47 autonomous design): planning socket ->
# (retained Hollowmere building, index among its unaliased containers by id).
# Blackstone Manor's retained site 6 "Sealed Wine Vault" (restricted: permit
# or existing crime flow) is the legacy Manor Vault (break-in, crime flow):
# same district, same role (sealed vault store), three containers with no
# other planning identity. The fourth vault socket has no container left and
# stays PLANNED inside the same building.
SEMANTIC = {
    'GDE.Socket.H.D10.06': ('Manor Vault', 0),
    'GDE.Socket.H.D10.12': ('Manor Vault', 1),
    'GDE.Socket.H.D10.18': ('Manor Vault', 2),
}
# Retained sites that have a corresponding retained building (hosts for the
# PLANNED anchors: Chapter D places them in that building, not a new shell).
SITE_HOSTS = {
    'GDE.Site.H.D10.6': ('Manor Vault', '3 of 4 sockets are the Manor Vault containers; the 4th is a new anchor in it'),
    'GDE.Site.H.D07.6': ('The Crypt', 'crypt sarcophagi keep their catalog aliases H.C7.x; 4 new anchors in the crypt'),
    'GDE.Site.H.D04.6': ('Mill Basement', 'its lockbox keeps catalog alias; 4 new anchors in the basement'),
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--bible', required=True)
    ap.add_argument('--runtime', required=True)
    ap.add_argument('--repo', default='.')
    args = ap.parse_args()
    bible, repo = Path(args.bible), Path(args.repo)
    data = bible / CHAPTER
    planning = json.loads((data / 'Loot_Sockets_1600.json').read_text(encoding='utf-8'))
    pools = json.loads((data / 'New_Loot_Pools_120.json').read_text(encoding='utf-8'))
    specials = json.loads((data / 'Special_Acquisition_80.json').read_text(encoding='utf-8'))
    sites = {s['id']: s for s in json.loads(
        (bible / 'Chapters/0.47D_Quests_NPCs_and_Exploration/Data/Buildings_280.json').read_text(encoding='utf-8'))}
    with open(bible / 'Planning/Micro_Dungeon_Removal_Crosswalk.csv', encoding='utf-8-sig', newline='') as f:
        removal = list(csv.DictReader(f))
    runtime = json.loads(Path(args.runtime).read_text(encoding='utf-8'))
    live = runtime['sockets']
    archetypes = runtime['socketArchetypes']
    district_pools = runtime['districtPools']
    container_types = set(runtime['containerTypes'])

    by_id = {s['id']: s for s in live}
    by_alias = {s['alias']: s for s in live if s.get('alias')}
    assert len(by_id) == len(live) == 707, 'live socket ids must be unique (707)'
    assert not set(by_alias) & set(by_id), 'an alias is never a second physical id'
    assert len({p['id'] for p in planning}) == len(planning) == 1600

    # semantic bindings resolve to unaliased retained containers, once each
    semantic = {}
    for pid, (building, index) in SEMANTIC.items():
        free = sorted(s['id'] for s in live if s['origin'] == 'legacy' and s['building'] == building and not s.get('alias'))
        semantic[pid] = by_id[free[index]]
    assert len({s['id'] for s in semantic.values()}) == len(semantic)

    rows, problems, claimed = [], [], collections.Counter()
    for p in planning:
        row = {'planning_id': p['id'], 'source': p['source'], 'region': p['region'], 'district': p['district_id']}
        if p['source'] == 'inherited':
            d = p['definition']
            row.update(site_id='', retained_site='', candidate_container_type='', candidate_access=d['access'],
                       candidate_pool=d['pool'])
        else:
            row.update(site_id=p['site_id'], retained_site='yes' if p['site_id'].endswith('.6') else '',
                       candidate_container_type=p['container_type'], candidate_access=p['access'],
                       candidate_pool=p['pool_id'])
        rt, status, note, owner = None, 'PLANNED', '', ''
        if p['id'] in by_id:
            rt, status = by_id[p['id']], 'MAPPED_ID'
        elif p['id'] in by_alias:
            rt, status = by_alias[p['id']], 'MAPPED_ALIAS'
            note = '0.45 alias: the retained building access, loot table and position govern'
        elif p['id'] in semantic:
            rt, status = semantic[p['id']], 'MAPPED_SEMANTIC'
            note = 'retained site 6 = legacy Manor Vault; legacy loot table kept (no pool swap)'
        checks = []
        if rt:
            claimed[rt['id']] += 1
            if rt['district'] != p['district_id']:
                checks.append(f"district {rt['district']}")
            if status == 'MAPPED_ID':
                if rt['access'] != row['candidate_access']:
                    checks.append(f"access {rt['access']}")
                if rt['pool'] != row['candidate_pool']:
                    checks.append(f"pool {rt['pool']}")
            if status == 'MAPPED_SEMANTIC' and ACCESS[row['candidate_access']] != 'restricted':
                checks.append('access not crime-gated')
            if rt['containerType'] not in container_types:
                checks.append('unknown container type')
            row.update(runtime_id=rt['id'], runtime_origin=rt['origin'], runtime_container_type=rt['containerType'],
                       runtime_access=rt['access'], runtime_pool=rt.get('pool') or '',
                       runtime_building=rt.get('building') or '', planned_archetype='', planned_pool='')
        else:
            arche = archetypes.get(p.get('container_type', ''))
            owner = 'D'
            if not arche:
                checks.append('no archetype')
            elif arche['access'] != ACCESS.get(p['access']):
                checks.append(f"archetype access {arche['access']}")
            if p.get('pool_id') not in district_pools:
                checks.append('pool not in LootTables.DistrictPools')
            elif district_pools[p['pool_id']]['kind'] != (arche or {}).get('poolKind'):
                checks.append('pool kind differs from archetype')
            host = SITE_HOSTS.get(p.get('site_id', ''))
            note = 'new physical anchor'
            if host:
                note = f'new anchor inside retained building {host[0]}'
            if p.get('container_type') == 'route cache':
                note += '; route/event condition: B01 routes, E events'
            row.update(runtime_id='', runtime_origin='', runtime_container_type=(arche or {}).get('containerType', ''),
                       runtime_access=(arche or {}).get('access', ''), runtime_pool='', runtime_building=host[0] if host else '',
                       planned_archetype=(arche or {}).get('containerType', ''), planned_pool=p.get('pool_id', ''))
        row.update(status=status, owner=owner, check='OK' if not checks else '; '.join(checks), note=note)
        if checks:
            problems.append((p['id'], checks))
        rows.append(row)
    assert max(claimed.values()) == 1, 'a runtime socket is claimed by two planning ids'
    for s in live:
        if s['id'] not in claimed:
            rows.append({'planning_id': '', 'source': 'runtime', 'region': s['region'], 'district': s['district'],
                         'site_id': '', 'retained_site': '', 'candidate_container_type': '', 'candidate_access': '',
                         'candidate_pool': '', 'runtime_id': s['id'], 'runtime_origin': s['origin'],
                         'runtime_container_type': s['containerType'], 'runtime_access': s['access'],
                         'runtime_pool': s.get('pool') or '', 'runtime_building': s.get('building') or '',
                         'planned_archetype': '', 'planned_pool': '', 'status': 'RUNTIME_ONLY', 'owner': '',
                         'check': 'OK' if s['containerType'] in container_types else 'unknown container type',
                         'note': f"kept; district by {s['districtMethod']}"})

    out = repo / OUT
    out.mkdir(parents=True, exist_ok=True)
    fields = list(rows[0].keys())
    with open(out / 'SOCKETS.csv', 'w', encoding='utf-8', newline='') as f:
        w = csv.DictWriter(f, fieldnames=fields, lineterminator='\n')
        w.writeheader()
        w.writerows(rows)

    # retained sites (GDE-C06 removal crosswalk) must all keep their sockets
    planned_ids = {r['planning_id']: r for r in rows if r['planning_id']}
    retained = []
    for rec in removal:
        socket_ids = rec['existing_socket_ids'].split(';')
        statuses = collections.Counter(planned_ids[i]['status'] for i in socket_ids)
        assert all(i in planned_ids for i in socket_ids)
        assert all(planned_ids[i]['planned_pool'] in ('', rec['retained_pool_ids']) for i in socket_ids)
        retained.append((rec['retained_site_id'], rec['site_name'], len(socket_ids), dict(statuses),
                         SITE_HOSTS.get(rec['retained_site_id'], ('', ''))[0]))
    assert len(retained) == 40

    # pools
    pool_rows = []
    for pool in pools:
        entries = pool['entries']
        rt = district_pools.get(pool['id'])
        pool_rows.append({
            'pool_id': pool['id'], 'district': pool['district_id'], 'kind': pool['kind'],
            'candidate_empty': pool['empty_probability'], 'runtime_empty': rt['empty'] if rt else '',
            'runtime_themes': ' '.join(rt['themes']) if rt else '',
            'candidate_entries': len(entries),
            'entries_pending_C': len([e for e in entries if e['item_id'].startswith('GDE.')]),
            'conditional_entries': len([e for e in entries if e.get('condition')]),
            'candidate_item_ids': ' '.join(e['item_id'] for e in entries),
            'status': 'RUNTIME (themes) + OPEN seam C (items)' if rt else 'MISSING',
        })
    assert all(r['status'] != 'MISSING' for r in pool_rows) and len(pool_rows) == 120
    with open(out / 'POOLS.csv', 'w', encoding='utf-8', newline='') as f:
        w = csv.DictWriter(f, fieldnames=list(pool_rows[0].keys()), lineterminator='\n')
        w.writeheader()
        w.writerows(pool_rows)

    # special sources
    reg = {s['id']: s for s in runtime['acquisitionSources']}
    acq_rows = []
    for sp in specials:
        r = reg.get(sp['id'])
        sock = sp.get('socket_id') or ''
        target = planned_ids.get(sock) if sock else None
        acq_rows.append({
            'source_id': sp['id'], 'family': r['family'] if r else 'MISSING', 'item_id': sp['item_id'],
            'district': sp['district_id'], 'trigger': sp['trigger_id'], 'trigger_status': r['status'] if r else '',
            'owner': r['owner'] if r else '', 'chance': sp['probability_candidate'],
            'scope': 'character' if sp['probability_candidate'] >= 1 else 'instance',
            'receipt_key': f"acq:{sp['id']}" if sp['probability_candidate'] >= 1 else f"acqroll:{sp['id']}:<instanceId>",
            'socket': sock, 'socket_status': target['status'] if target else '',
            'socket_runtime_id': target['runtime_id'] if target else '',
            'item_status': 'OPEN seam C (candidate item)',
        })
    assert all(r['family'] != 'MISSING' for r in acq_rows) and len(acq_rows) == 80
    with open(out / 'ACQUISITION.csv', 'w', encoding='utf-8', newline='') as f:
        w = csv.DictWriter(f, fieldnames=list(acq_rows[0].keys()), lineterminator='\n')
        w.writeheader()
        w.writerows(acq_rows)

    # summary
    status_by_region = collections.defaultdict(collections.Counter)
    for r in rows:
        status_by_region[r['status']][r['region']] += 1
    live_by = collections.Counter((s['region'], s['origin']) for s in live)
    md = ['# 0.47 B02 loot socket reconciliation', '',
          'Generated by `tools/audit/sockets047.py` from the live runtime sockets (`tools/audit/sockets047.luau`, '
          'the real `Layouts/Hollowmere` + `Util/AuthoredWorld` builders under Lune) and the bible candidates '
          '`Loot_Sockets_1600.json`, `New_Loot_Pools_120.json`, `Special_Acquisition_80.json`. Rows: '
          '[`SOCKETS.csv`](SOCKETS.csv), [`POOLS.csv`](POOLS.csv), [`ACQUISITION.csv`](ACQUISITION.csv). '
          'Design note: [`LOOT.md`](LOOT.md).', '',
          'No identity is inferred from counts: 630 historical records are not subtracted from 707 live instances. '
          'Every row is matched by id, by the 0.45 alias, or by an explicit reviewed semantic binding; otherwise it '
          'is PLANNED with its owner chapter.', '',
          '## Live runtime sockets (707)', '',
          '| Region | Retained Hollowmere layout | Authored districts | Total |', '|---|---|---|---|']
    for reg_id in 'HSMA':
        a, b = live_by[(reg_id, 'legacy')], live_by[(reg_id, 'authored')]
        md.append(f'| {reg_id} | {a} | {b} | {a + b} |')
    md.append(f'| all | {sum(v for (r, o), v in live_by.items() if o == "legacy")} | '
              f'{sum(v for (r, o), v in live_by.items() if o == "authored")} | {len(live)} |')
    md += ['', '## Planning sockets (1600) and runtime-only sockets', '',
           '| Status | H | S | M | A | Total | Meaning |', '|---|---|---|---|---|---|---|']
    meaning = {
        'MAPPED_ID': 'same id as a live authored socket (district, access and pool checked)',
        'MAPPED_ALIAS': '0.45 catalog alias of a retained Hollowmere container',
        'MAPPED_SEMANTIC': 'reviewed site correspondence to a retained container',
        'PLANNED': 'no physical anchor yet: Chapter D places it with the listed archetype + district pool',
        'RUNTIME_ONLY': 'live retained container no planning id names; kept as is',
    }
    for st in ['MAPPED_ID', 'MAPPED_ALIAS', 'MAPPED_SEMANTIC', 'PLANNED', 'RUNTIME_ONLY']:
        c = status_by_region[st]
        md.append(f"| {st} | {c['H']} | {c['S']} | {c['M']} | {c['A']} | {sum(c.values())} | {meaning[st]} |")
    mapped = sum(1 for r in rows if r['runtime_id'])
    md += ['', f'Every live socket appears exactly once: {mapped} rows name a runtime id '
           f'({len(claimed)} through a planning id, {mapped - len(claimed)} runtime-only). '
           f'Checks failing: {len(problems)}.', '']
    if problems:
        md += ['| Planning id | Problem |', '|---|---|'] + [f'| {i} | {"; ".join(c)} |' for i, c in problems[:50]]
        md.append('')
    md += ['## Semantic bindings', '', '| Planning socket | Runtime socket | Building | Type | Why |', '|---|---|---|---|---|']
    for pid, s in semantic.items():
        md.append(f"| {pid} | {s['id']} | {s['building']} | {s['containerType']} | retained site H.D10.6 Sealed Wine Vault = legacy Manor Vault (crime-gated) |")
    md += ['', '## Planning container types -> runtime archetypes (`LootTables.SocketArchetypes`)', '',
           '| Candidate type | Sockets | ContainerType | Access | Pool kind | Refill s |', '|---|---|---|---|---|---|']
    ctypes = collections.Counter(p['container_type'] for p in planning if p['source'] == 'new')
    for name, n in sorted(ctypes.items()):
        a = archetypes[name]
        md.append(f"| {name} | {n} | {a['containerType']} | {a['access']} | {a['poolKind']} | {a['refillSeconds']} |")
    md += ['', '## The 40 retained sites (GDE-C06 removal crosswalk)', '',
           'Each keeps its 4 sealed-vault sockets on its district Rare pool; no procedural cache roll, no extra grant.', '',
           '| Site | Name | Sockets | Status | Retained host building |', '|---|---|---|---|---|']
    for site, name, n, st, host in retained:
        md.append(f"| {site} | {name} | {n} | {', '.join(f'{k} {v}' for k, v in sorted(st.items()))} | {host} |")
    fams = collections.Counter((r['family'], r['trigger_status'], r['owner']) for r in acq_rows)
    md += ['', '## Special sources (80) by family', '', '| Family | Trigger | Owner | Sources |', '|---|---|---|---|']
    for (fam, st, own), n in sorted(fams.items()):
        md.append(f'| {fam} | {st} | {own} | {n} |')
    on_live = [r for r in acq_rows if r['socket_runtime_id']]
    md += ['', f"{len([r for r in acq_rows if r['socket']])} sources overlay a counted planning socket; "
           f"{len(on_live)} of those sockets are already live ({', '.join(r['socket'] + ' -> ' + r['socket_runtime_id'] for r in on_live) or 'none'}).", '']
    (out / 'SOCKETS.md').write_text('\n'.join(md), encoding='utf-8', newline='\n')
    print(f'{len(rows)} socket rows, {len(problems)} problems, {len(pool_rows)} pools, {len(acq_rows)} sources')
    return 1 if problems else 0


if __name__ == '__main__':
    raise SystemExit(main())
