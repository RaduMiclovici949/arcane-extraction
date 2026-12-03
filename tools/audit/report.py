"""Fills the generated tables of docs/UPDATE_0.46.md from the register.

Every block between <!-- gen:NAME --> and <!-- /gen --> is replaced, so the
numbers in the final report are always the register's, never hand-typed.

    lune run tools/audit/register        (entities/*.json, after a sourcemap)
    python -X utf8 tools/audit/apply_status.py
    python -X utf8 tools/audit/report.py
"""
import collections
import json
import re

AUDIT = 'docs/audits/0.46/'
REPORT = 'docs/UPDATE_0.46.md'

reqs = json.load(open(AUDIT + 'requirements.json', encoding='utf-8'))['requirements']
ent = lambda name: json.load(open(AUDIT + 'entities/' + name + '.json', encoding='utf-8'))
summary = ent('summary')
flags = ent('flags')

ORDER = ['VERIFIED_RUNTIME', 'VERIFIED_AUTOMATED', 'VERIFIED_STATIC', 'IMPLEMENTED_UNVERIFIED',
         'INTENTIONALLY_GATED', 'DEFERRED_APPROVED', 'BLOCKED_EXTERNAL', 'BLOCKED_SOURCE',
         'NOT_APPLICABLE', 'PARTIAL', 'MISSING', 'DISCONNECTED', 'INCORRECT']
SHORT = {'VERIFIED_RUNTIME': 'Runtime', 'VERIFIED_AUTOMATED': 'Automated', 'VERIFIED_STATIC': 'Static',
         'IMPLEMENTED_UNVERIFIED': 'Unverified', 'INTENTIONALLY_GATED': 'Gated', 'DEFERRED_APPROVED': 'Deferred',
         'BLOCKED_EXTERNAL': 'Blocked ext.', 'BLOCKED_SOURCE': 'Blocked src.', 'NOT_APPLICABLE': 'N/A',
         'PARTIAL': 'Partial', 'MISSING': 'Missing', 'DISCONNECTED': 'Disconn.', 'INCORRECT': 'Incorrect'}
GAP = {'PARTIAL', 'MISSING', 'DISCONNECTED', 'INCORRECT'}
OPEN = {'PARTIAL', 'MISSING', 'DISCONNECTED', 'INCORRECT', 'IMPLEMENTED_UNVERIFIED', None}

GROUPS = {
    'npcs': ['npcs'],
    'quests': ['quests', 'contracts', 'tutorial', 'onboarding'],
    'items': ['loot', 'containers', 'inventory', 'equipment', 'storage', 'enhancement', 'consumables'],
    'combat': ['combat', 'spells', 'status', 'downed', 'death', 'brooms'],
    'enemies': ['bosses', 'encounters'],
    'events': ['events', 'secrets', 'world', 'exploration'],
    'law': ['crime', 'watch', 'arrest', 'law', 'ghost', 'reputation'],
    'economy': ['economy', 'market', 'merchant', 'trade', 'monetization'],
    'housing': ['housing', 'property', 'facilities', 'crafting', 'research'],
    'progression': ['progression', 'ascension', 'lineage', 'path', 'identity', 'collections', 'admission', 'expedition'],
    'ui': ['ui'],
    'regions': ['region', 'travel', 'extraction'],
}


def counts(rows):
    return collections.Counter(r.get('status') for r in rows)


def status_table(rows_by_label):
    used = [s for s in ORDER if any(counts(rows)[s] for rows in rows_by_label.values())]
    head = '| Area | Rows | ' + ' | '.join(SHORT[s] for s in used) + ' | Corrected in 0.46 |'
    out = [head, '|' + '---|' * (len(used) + 3)]
    total = []
    for label, rows in rows_by_label.items():
        c = counts(rows)
        fixed = sum(1 for r in rows if r.get('auditStatus') in GAP)
        out.append(f'| {label} | {len(rows)} | ' + ' | '.join(str(c[s]) for s in used) + f' | {fixed} |')
        total += rows
    if len(rows_by_label) > 1:
        c = counts(total)
        fixed = sum(1 for r in total if r.get('auditStatus') in GAP)
        out.append(f'| **Total** | **{len(total)}** | ' + ' | '.join(f'**{c[s]}**' for s in used) + f' | **{fixed}** |')
    return '\n'.join(out)


def group(name):
    areas = GROUPS[name]
    return status_table({a: [r for r in reqs if r['area'] == a] for a in areas if any(r['area'] == a for r in reqs)})


def accounting():
    c = counts(reqs)
    fixed = [r for r in reqs if r.get('resolvedIn')]
    gaps = [r for r in reqs if r.get('auditStatus') in GAP]
    audit_gaps = collections.Counter(r.get('auditStatus') for r in gaps)
    ext = c['BLOCKED_EXTERNAL'] + c['INTENTIONALLY_GATED']
    lines = [
        '| Final status (mutually exclusive) | Requirements |', '|---|---|',
    ]
    for s in ORDER:
        lines.append(f'| {s} | {c[s]} |')
    lines.append(f'| no status | {c[None]} |')
    lines.append(f'| **Total audited atomic requirements** | **{len(reqs)}** |')
    lines += ['', '| Required count | Value |', '|---|---|',
              f'| Total audited atomic requirements | {len(reqs)} |',
              f'| Verified in runtime (Studio) | {c["VERIFIED_RUNTIME"]} |',
              f'| Verified through automated execution | {c["VERIFIED_AUTOMATED"]} |',
              f'| Verified through static analysis | {c["VERIFIED_STATIC"]} |',
              f'| Intentionally gated | {c["INTENTIONALLY_GATED"]} |',
              f'| Intentionally deferred (approved for a later update) | {c["DEFERRED_APPROVED"]} |',
              f'| Partially implemented | {c["PARTIAL"]} |',
              f'| Missing | {c["MISSING"]} |',
              f'| Disconnected / incorrect | {c["DISCONNECTED"]} / {c["INCORRECT"]} |',
              f'| Corrected in 0.46 (audit verdict MISSING / PARTIAL / INCORRECT / DISCONNECTED, now verified) | {sum(1 for r in gaps if r["status"] not in GAP)} of {len(gaps)} audit gaps (' + ', '.join(f'{k} {v}' for k, v in sorted(audit_gaps.items())) + ') |',
              f'| Re-verified in WP16 without having been a gap (stronger evidence) | {len(fixed) - len([r for r in fixed if r.get("auditStatus") in GAP])} |',
              f'| Blocked externally | {c["BLOCKED_EXTERNAL"]} (plus {c["INTENTIONALLY_GATED"]} gated rows whose gate is external) |',
              f'| Blocked by missing sources | {c["BLOCKED_SOURCE"]} |',
              f'| Not applicable (superseded) | {c["NOT_APPLICABLE"]} |']
    by_src = collections.Counter(r['src'] for r in reqs)
    lines += ['', 'Rows by source document: ' + ', '.join(f'{k} {v}' for k, v in sorted(by_src.items())) + '.']
    fixed_c = counts(gaps)
    lines += ['', 'The corrected audit gaps now stand at: ' + ', '.join(f'{SHORT[s]} {fixed_c[s]}' for s in ORDER if fixed_c[s]) + '.']
    return '\n'.join(lines)


def by_wp():
    wps = sorted({r['wp'] for r in reqs})
    return status_table({w: [r for r in reqs if r['wp'] == w] for w in wps})


def flag_table():
    out = ['| Flag | Since | Release default | Gameplay profile | Gate / reason off |', '|---|---|---|---|---|']
    for f in flags:
        why = f.get('offReason') or f['gate']
        out.append(f"| {f['id']} | {f['since']} | {'on' if f['default'] else 'off'} | {'on' if f['gameplay'] else '**off**'} | {why} |")
    on = sum(1 for f in flags if f['gameplay'])
    out.append('')
    out.append(f'{len(flags)} flags: {sum(1 for f in flags if f["default"])} on by release default, {on} on in the intended gameplay profile, {len(flags) - on} off with an external reason.')
    return '\n'.join(out)


def regions():
    out = ['| Region | Tier | Container types | Containers | Valuables by tier (T1-T4) | Valuables by rarity |', '|---|---|---|---|---|---|']
    for r in summary['regionLoot']:
        ct = r['containerTypes']
        rar = ', '.join(f'{k} {r["valuablesByRarity"].get(k, 0)}' for k in summary['rarityOrder'])
        out.append(f"| {r['region']} | {r['tier']} | {len(ct)} | {sum(ct.values())} | {' / '.join(map(str, r['valuablesByTier']))} | {rar} |")
    return out


def entities():
    s = summary
    q = s['quests']
    rows = [
        '| Entity | Total | Checks |', '|---|---|---|',
        f"| Quests | {q['total']} | bound {q['bound']}, anchors {q['anchorsOk']}, givers {q['giverOk']}, prerequisites {q['prereqOk']}, reward items {q['rewardItemOk']}; by category: " + ', '.join(f'{k} {v}' for k, v in q['byCategory'].items()) + ' |',
        f"| NPCs | {s['npcs']['total']} | quest givers {s['npcs']['withQuests']}, service providers {s['npcs']['withService']}, neither {s['npcs']['neither']} |",
        f"| Items | {s['items']['total']} | without a source {s['items']['withoutSource']}, valuables without a source {s['items']['valuablesWithoutSource']}, retired (source only) {s['items']['retiredSourceOnly']}; " + ', '.join(f'{k} {v}' for k, v in s['items']['byKind'].items()) + ' |',
        f"| Enemies | {s['enemies']['total']} | archetype bound {s['enemies']['archetypeOk']} |",
        f"| Bosses | {s['bosses']['permanent']} permanent + {s['bosses']['eventVariants']} event variants | bound {s['bosses']['bound']} |",
        f"| Quest encounters | {s['questEncounters']} | |",
        f"| Events | {s['events']['variants']} variants | with a branch {s['events']['withBranch']} |",
        f"| Recipes | {s['recipes']['total']} | with an unobtainable input {s['recipes']['withUnobtainableInput']} |",
    ]
    for k in ('secrets', 'spells', 'research'):
        if k in s:
            rows.append(f'| {k.capitalize()} | {json.dumps(s[k])} | |')
    return '\n'.join(rows)


def rowlist(pred, limit=None):
    rows = [r for r in reqs if pred(r)]
    out = ['| Id | Area | Requirement | Status note |', '|---|---|---|---|']
    for r in rows[:limit]:
        text = r['text'].replace('|', '/')
        note = (r.get('evidence') or '').replace('|', '/').replace('\n', ' ')
        out.append(f"| {r['id']} | {r['area']} | {text[:180]} | {note[:220]} |")
    return '\n'.join(out) if rows else '_None._'


GEN = {
    'accounting': accounting,
    'bywp': by_wp,
    'flags': flag_table,
    'regions': lambda: '\n'.join(regions()) + '\n\n' + group('regions'),
    'entities': entities,
    'npcs': lambda: group('npcs'),
    'quests': lambda: group('quests'),
    'items': lambda: group('items'),
    'combat': lambda: group('combat'),
    'enemies': lambda: group('enemies'),
    'events': lambda: group('events'),
    'law': lambda: group('law'),
    'economy': lambda: group('economy'),
    'housing': lambda: group('housing'),
    'progression': lambda: group('progression'),
    'ui': lambda: group('ui'),
    'external': lambda: rowlist(lambda r: r.get('status') in ('INTENTIONALLY_GATED', 'BLOCKED_EXTERNAL')),
    'deferred': lambda: rowlist(lambda r: r.get('status') == 'DEFERRED_APPROVED'),
    'open': lambda: rowlist(lambda r: r.get('status') in OPEN),
}

text = open(REPORT, encoding='utf-8').read()
missing = []


def fill(m):
    name = m.group(1)
    if name not in GEN:
        missing.append(name)
        return m.group(0)
    return f'<!-- gen:{name} -->\n{GEN[name]()}\n<!-- /gen -->'


text = re.sub(r'<!-- gen:(\w+) -->.*?<!-- /gen -->', fill, text, flags=re.S)
assert not missing, missing
open(REPORT, 'w', encoding='utf-8', newline='\n').write(text)
print('report tables filled:', len(re.findall(r'<!-- gen:', text)))
