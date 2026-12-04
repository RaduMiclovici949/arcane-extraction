"""0.47 Chapter E full catalogue audit (founder FA-0.47-03; also FA-0.47-02 / 05 / 06 / 07).

    rojo sourcemap default.project.json -o sourcemap.json
    python -I -X utf8 tools/audit/e047_catalogue.py --bible <bible root> --lune <lune(.exe)> [--repo .]

For EVERY record of the Chapter E catalogue (and the D / C records E binds:
buildings, wildlife, quest finale encounters, special loot, field kit) this
compares three things:

  bible source   the authoritative record (bible JSON, read as data only)
  runtime config the record the game loads (tests/lib/Catalogue047E.luau
                 computes its facts through Lune: tools/audit/e047_catalogue.luau)
  consumer       the runtime binding that makes it live (built site, Guards
                 type, handler, pool, event link, Grimoire entry, flag in the
                 Gameplay profile ...), also a fact

and writes
  tests/fixtures/Catalogue047E.json   one row per entity (bible fields, the
                 runtime facts, expectations, findings, OB row, status)
  docs/audits/0.47/E/CATALOGUE_AUDIT.md  summary per family + findings

tests/Catalogue047E.spec.luau recomputes every row's runtime facts on each
check: any config change that is not re-audited fails the suite.

Status (FA-0.47-03; never ACCEPTED here):
  OPEN            no runtime record
  IMPLEMENTED     runtime record, but a binding is missing (a finding with
                  its OBLIGATIONS.md row), or its flag is not in the Gameplay profile
  INTEGRATED      record + every binding + flag on in the Gameplay profile
  RUNTIME_VERIFIED  INTEGRATED and a docs/audits/0.47/runtime/E-BENCH-* record
                  names the id (none exist yet)
Every finding maps to an OBLIGATIONS.md row (OB) or the script fails: a new
kind of mismatch must be fixed or registered before the audit is clean.
"""
import argparse
import json
import re
import subprocess
import sys
import tempfile
from collections import Counter, OrderedDict
from pathlib import Path

E = 'Chapters/0.47E_Bosses_Enemies_and_World_Events/Data/'
D = 'Chapters/0.47D_Quests_NPCs_and_Exploration/Data/'
C = 'Chapters/0.47C_Equipment_and_Economy/Data/'
F = 'Chapters/0.47F_Housing_Crafting_and_Research/Data/'
FIXTURE = 'tests/fixtures/Catalogue047E.json'
REPORT = 'docs/audits/0.47/E/CATALOGUE_AUDIT.md'

FAMILIES = OrderedDict([
    ('enemy', 'Enemies (32 inherited H.E1..A.E8 + 32 GDE.Enemy)'),
    ('elite', 'Elite profiles'),
    ('boss', 'Permanent bosses (8 inherited + 8 GDE.Boss)'),
    ('bossPool', 'Boss reward pools'),
    ('bossReward', 'Boss reward pool entries'),
    ('bossMaterial', 'Boss materials'),
    ('witnessSeal', 'Witness Seals (FA-0.47-06 challenge incentive)'),
    ('event', 'World events (28 inherited + 40 district + 12 chains)'),
    ('hazard', 'Natural hazards'),
    ('caravan', 'Caravans'),
    ('wildlife', 'Wildlife'),
    ('bestiary', 'Bestiary entries'),
    ('questEncounter', 'Quest finale branches (objectives naming an encounter)'),
    ('building', 'Buildings_280 records'),
    ('special', 'Special items (FA-0.47-05)'),
    ('unidentified', 'Unidentified finds (FA-0.47-07)'),
    ('fieldKit', 'Field kit items (protections, route marks, site tools) and their bible kin'),
    ('siteCounter', 'Site counters'),
    ('siteTool', 'Site tools'),
])

# Findings that an existing (or new) OBLIGATIONS.md row covers. key = (family, rule)
# -> OB id. A finding whose (family, rule) is not here fails the run.
KNOWN = {
    ('caravan', 'stock-missing'): 'OB-F-01',
    ('building', 'home-brief'): 'OB-F-02',
    ('bossReward', 'material-consumer'): 'OB-F-04',
    ('bossMaterial', 'material-consumer'): 'OB-F-04',
    ('bossReward', 'diorama-display'): 'OB-F-08',
    ('bossReward', 'trophy-display'): 'OB-F-08',
    ('hazard', 'counter-item'): 'OB-E-28',
    ('fieldKit', 'counter-kin'): 'OB-E-28',
    ('fieldKit', 'f-seam'): 'OB-F-03',
    ('enemy', 'generic-type'): 'OB-E-29',
    ('boss', 'stand-in-body'): 'OB-E-30a',
    ('boss', 'exit-anchor'): 'OB-E-31',
}


def load(root, rel):
    data = json.loads((Path(root) / rel).read_text(encoding='utf-8'))
    if isinstance(data, dict):
        for v in data.values():
            if isinstance(v, list):
                return v
    return data


def join(xs):
    return ','.join(str(x) for x in xs)


def num(x):
    if isinstance(x, float) and x.is_integer():
        return int(x)
    return x


class Row:
    def __init__(self, family, rid, bind=None):
        self.family, self.id, self.bind = family, rid, bind or {}
        self.bible = OrderedDict()   # bible values that must equal runtime facts (same key)
        self.expect = OrderedDict()  # runtime facts that must hold
        self.checks = []             # (rule, ok, message) computed after the facts
        self.findings = []
        self.notes = []              # documented interpretations (not findings)
        self.runtime = {}

    def match(self, **kw):
        for k, v in kw.items():
            self.bible[k] = num(v)

    def want(self, **kw):
        for k, v in kw.items():
            self.expect[k] = v


def build(bible, index, repo):
    rows = []
    enc = load(bible, E + 'Encounters_80.json')
    by_enc = {e['id']: e for e in enc}
    world = (repo / 'src/server/Util/AuthoredWorld.luau').read_text(encoding='utf-8')
    block = re.search(r'local enemyTypes: \{ \[string\]: string \} = \{(.*?)\n\}', world, re.S).group(1)
    enemy_types = dict(re.findall(r'(\w+) = "(\w+)"', block))

    # ---- enemies
    for e in enc:
        if e['kind'] != 'enemy':
            continue
        r = Row('enemy', e['id'])
        sd = e.get('source_definition')
        if sd:
            r.match(name=sd['name'], region=sd['region'], habitat=sd['habitat'], mechanic=sd['mechanic'],
                    telegraph=sd['telegraph'], counter=sd['counter'], pool=sd['dropPool'],
                    guardType=enemy_types.get(sd['mechanic'], '?'))
            r.want(present=True, guardOk=True, poolLive=True, bestiary='Bestiary', flagOn=True)
            # 0.46 CAT.en.2 bound it to the shared Guards type of its mechanic + a text board; OB-E-29
            # gives each its own behavior binding (Enemies047.Catalog: family handler, shaped tell from
            # its bible telegraph, counter window) on that type: a finding unless the binding exists,
            # its family has a handler and it validates with the bible tell / counter / pool
            r.checks.append(('generic-type', lambda rt: rt.get('family', '') != '' and rt.get('handler') is True
                             and rt.get('bindingOk') is True and rt.get('bindingFlagOn') is True,
                             'runs the shared Guards type of its mechanic (8 types for 32 enemies): the bible tell '
                             'and counter are a text board, not a distinct telegraphed behavior'))
        else:
            s = e['stats_candidate']
            r.match(name=e['name'], region=e['region'], district=e['district_id'], family=e['behavior_family'],
                    habitat=e['habitat'], hp=s['hp'], damage=s['base_damage'], telegraph=s['telegraph_seconds'],
                    cooldown=s['attack_cooldown_seconds'], leash=s['leash_studs'], rare=join(e['rare_variants']),
                    pool=e['reward_pool'], guardHp=s['hp'], guardDamage=s['base_damage'],
                    guardFamily=e['behavior_family'])
            r.want(present=True, habitatBuilt=True, poolLive=True, handler=True, bestiary='Bestiary', flagOn=True)
            pool_check(r)
        rows.append(r)

    # ---- elites
    for el in load(bible, E + 'Elite_Profiles_4.json'):
        r = Row('elite', el['id'])
        m = el['modifier']
        r.match(telegraph=el['telegraph'], mechanic=el['mechanic'], counter=el['counter'],
                hpPct=m.get('hp_pct', ''), damagePct=m.get('damage_pct', ''), speedPct=m.get('ground_speed_pct', ''))
        r.want(present=True, flagOn=True)
        r.checks.append(('used', lambda rt: rt.get('users', 0) > 0, 'no enemy can roll this profile'))
        rows.append(r)

    # ---- bosses
    summons = {s['boss_id']: s for s in load(bible, E + 'Boss_Summon_Contracts_16.json')}
    wander = {w['boss_id']: w for w in load(bible, E + 'Wandering_Boss_Variants_4.json')}
    for e in enc:
        if e['kind'] != 'permanent_boss':
            continue
        r = Row('boss', e['id'])
        sd = e.get('source_definition')
        if sd:
            r.match(name=sd['name'], region=sd['region'], arena=sd['arena'], phases=len(sd['phases']))
        else:
            s = e['stats_candidate']
            r.match(name=e['name'], region=e['region'], district=e['district_id'], family=e['behavior_family'],
                    habitat=e['habitat'], hp=s['hp'], damage=s['base_damage'], telegraph=s['telegraph_seconds'],
                    cooldown=s['attack_cooldown_seconds'], leash=s['leash_studs'], phases=len(e['phases']),
                    thresholds=join(num(p['hp_above']) for p in e['phases']))
            r.want(habitatBuilt=True, encounterBound=True)
            r.bible['exitAnchor'] = e['exit']
            r.checks.append(('exit-anchor', lambda rt, x=e['exit']: rt.get('exit') == x,
                             f'arena exit does not resolve to the bible exit anchor {e["exit"]} (its site / room is '
                             f'not built: the arena fails closed)'))
        r.match(ritual=summons[e['id']]['ritual_id'], pool=f"GDE.BossPool.{e['id']}")
        title = e['expansion_challenge']['title']
        r.bible['challengeTitle'] = title
        prev = e.get('previous_display_name')
        if prev and title == f'{prev} Witness':
            # the bible renamed the boss (previous_display_name) but its title text still
            # names the old name: the runtime title follows the current boss name
            r.notes.append(f'title: bible "{title}" names the pre-rename boss "{prev}"; runtime keeps the '
                           f'current name (interpretation, founder review)')
            r.checks.append(('title', lambda rt: rt.get('titleName', '') != '', 'no challenge title'))
        else:
            r.checks.append(('title', lambda rt, t=title: rt.get('titleName') == t, 'challenge title is not the '
                             'bible title'))
        w = wander.get(e['id'])
        if w:
            r.match(wandering=w['id'], wanderRoute=join(w['route']), wanderEvent=w['eligible_event'],
                    wanderChance=w['spawn_probability_candidate'])
            r.want(wanderEventLive=True, wanderLinked=True)
        else:
            r.match(wandering='')
        r.want(present=True, challenge=True, phasesDistinct=True, ritualBuilt=True, bestiary='Bestiary', flagOn=True)
        r.checks.append(('respawn', lambda rt: isinstance(rt.get('respawn'), (int, float)) and rt['respawn'] > 0,
                         'no respawn time'))
        r.checks.append(('seal', lambda rt: rt.get('seal', '') != '', 'no Witness Seal'))
        # OB-E-30a: its own body (Config/BossBodies047, Enemies/BossBody) read from the bible art text
        # (new: art_identity; inherited: presentation_and_counterplay); the Config/Guards type (`body`)
        # still drives the base AI. Founder FA-0.47-08: a representative greybox is accepted until the
        # 0.5 visual update (OB-E-30b, does not block 0.47 H); BossAssets/<id> is the model drop-in.
        r.checks.append(('stand-in-body', lambda rt: rt.get('ownBody', '') != '',
                         'the body is still the shared Config/Guards stand-in type (no Config/BossBodies047 body)'))
        r.notes.append('body: own representative greybox (Config/BossBodies047) accepted until the 0.5 visual '
                       'update (FA-0.47-08, OB-E-30b); a ServerStorage.BossAssets model named by the boss id '
                       'replaces it; the Config/Guards type still drives the base AI')
        rows.append(r)

    # ---- boss pools + every entry
    items = {x['id']: x for x in load(bible, C + 'Items_1500.json')}
    pools = load(bible, E + 'Boss_Reward_Pools_16.json')
    challenge_reward = {}
    for e in enc:
        if e['kind'] == 'permanent_boss':
            challenge_reward[e['id']] = e['expansion_challenge']['challenge_reward_id']
    kind_of = {'Wand': 'Wand', 'Armor': 'Armor', 'material': 'Material'}
    for p in pools:
        r = Row('bossPool', p['id'])
        r.match(boss=p['boss_id'], denominator=p['denominator'])
        r.want(present=True, flagOn=True)
        core = join(f"{x['item_id']}:{x['weight']}{':C' if x['requires_challenge'] else ''}" for x in p['entries'])
        r.bible['entriesCore'] = core
        r.notes.append('echo: the Perfect Echo entry carries excluded = "jackpot": FA-0.47-05 path (a 0.5 share '
                       'of the boss jackpot outcome, rates unchanged), never a signature weight')
        r.checks.append(('entries', lambda rt, core=core: rt.get('entries', '').replace(':X', '') == core,
                         'pool entries / weights / challenge flags differ from the bible'))
        listed_weight = sum(x['weight'] for x in p['entries'])
        r.checks.append(('empty', lambda rt, w=listed_weight, d=p['denominator'], e=p['empty_weight']: d - w == e,
                         'bible empty weight inconsistent'))
        rows.append(r)
        for x in p['entries']:
            b = items[x['item_id']]
            r = Row('bossReward', x['item_id'], {'boss': p['boss_id']})
            r.match(name=b['name'], rarity=b['rarity'], tier=b['tier'], kind=kind_of.get(b['subtype'], 'Valuable'))
            r.bible['subtype'] = b['subtype']
            r.bible['use'] = b['use']
            r.want(template=True, sourcePending=False, seam='')
            if b['rarity'] == 'Mythical':
                want_path = 'jackpot'
            elif x['requires_challenge']:
                want_path = 'challenge'
                assert challenge_reward[p['boss_id']] == x['item_id'], x
            else:
                want_path = 'signature'
            r.bible['path'] = want_path
            r.checks.append(('reachable', lambda rt, w=want_path: w in rt.get('paths', '').split(','),
                             f'not reachable through its {want_path} path'))
            r.checks.append(('grimoire', lambda rt: rt.get('grimoire', '') != '', 'no Grimoire entry'))
            st = b['subtype']
            if st in ('Wand', 'Armor'):
                r.checks.append(('trait', lambda rt: rt.get('function', '').startswith('trait:'),
                                 'boss piece without its FA-0.47-06 trait'))
                r.notes.append(f'trait: bible sidegrade candidate "{b["use"]}" is superseded by its FA-0.47-06 '
                               f'boss trait (E/BOSS_REWARDS.md)')
            elif st == 'valuable':
                r.notes.append('emblem: bible "Appraise, trade or exhibit original provenance": appraisal '
                               '(AppraisalService, collection + lore lines) and trade work; exhibit = trophy wall')
            elif st == 'material':
                r.checks.append(('material-consumer', lambda rt: not rt.get('function', '').endswith('OB-F-04'),
                                 'boss material has no consuming recipe yet (OB-F-04)'))
                r.checks.append(('material-distinct', lambda rt: rt.get('distinct') is True,
                                 'boss material aliases a base material'))
            elif st == 'furniture':
                # bible: "Display a miniature of the defeated arena": a placeable display (F housing)
                r.checks.append(('diorama-display', lambda rt: rt.get('display') is True,
                                 'bible furniture display; runtime is a bag Valuable with no placeable display'))
            elif st == 'trophy':
                r.checks.append(('trophy-display', lambda rt: rt.get('display') is True,
                                 'bible "challenge achievement display"; no dedicated display (only the generic '
                                 'value trophy wall)'))
            rows.append(r)

    # ---- boss materials + seals
    sinks = {s['id']: s for s in load(bible, F + 'Material_Service_Sinks.json')}
    for p in pools:
        for x in p['entries']:
            b = items[x['item_id']]
            if b['subtype'] != 'material':
                continue
            r = Row('bossMaterial', x['item_id'])
            role = 'Core' if 'Core Fragment' in b['name'] else 'Plate'
            sink = sinks.get(f"GDE.Service.Material.{x['item_id']}")
            r.match(boss=p['boss_id'], role=role, kind='Material', name=b['name'],
                    commission=sink['id'] if sink else '', commissionSite=sink['site_id'] if sink else '')
            r.want(template=True, listed=True, distinct=True, dropped=True, sourcePending=False)
            r.checks.append(('material-consumer', lambda rt: rt.get('gearProject') or rt.get('masterworks', '') != ''
                             or rt.get('forge', '') != '',  # 0.47 F recipes: the boss forge
                             'no consuming recipe / upgrade yet (OB-F-04)'))
            rows.append(r)
        r = Row('witnessSeal', p['boss_id'])
        r.want(present=True, template=True, kind='Material', challengeGrant=True, notForNonChallenger=True,
               consumer=True, sourcePending=False)
        r.checks.append(('grimoire', lambda rt: rt.get('grimoire', '') != '', 'no Grimoire entry'))
        rows.append(r)

    # ---- events
    caravans = load(bible, E + 'Caravans_8.json')
    hazards = load(bible, E + 'Natural_Hazard_Contracts_16.json')
    escort_of, hazards_of, wander_of = {}, {}, {}
    for v in caravans:
        escort_of.setdefault(v['escort_event'], []).append(v['id'])
    for h in hazards:
        hazards_of.setdefault(h['event_id'], []).append(h['id'])
    for w in wander.values():
        wander_of[w['eligible_event']] = w['id']
    for ev in load(bible, E + 'Events_80.json'):
        if 'source_key' in ev:
            v = ev['source_variant']
            r = Row('event', ev['source_key'], {'kind': 'inherited'})
            r.match(region=v['region'], district=v['district'], name=v['name'], reward=v['reward'],
                    runtime=ev['source_key'].replace(':', '.'))
            r.want(present=True, poolLive=True, runner=True, flagOn=True)
            pool_check(r)
            rows.append(r)
            continue
        chain = ev['kind'] == 'chain'
        r = Row('event', ev['id'], {'kind': 'chain' if chain else 'district'})
        trig = ev['trigger']
        if chain:
            trigger, anomaly = 'chain', ''
            r.match(predecessors=join(ev['predecessors']))
            r.bible['activation'] = trig  # rule pinned by tests/Seams047E "OB-E-10 chain start = predecessors resolved"
        elif trig == 'eligible local server event schedule':
            trigger, anomaly = 'schedule', ''
        else:
            trigger, anomaly = 'anomaly', trig
        r.match(region=ev['region'], district=ev['district_id'], kind=ev['kind'], trigger=trigger, anomaly=anomaly,
                seconds=ev['duration_seconds'], rewardPool=ev['reward_pool'], phases=len(ev['phases']),
                phaseSites=join(p.get('site_id') or p.get('site') for p in ev['phases']),
                encounter=ev.get('candidate_encounter_id', ''),
                escort=join(escort_of.get(ev['id'], [])), hazards=join(hazards_of.get(ev['id'], [])),
                wander=wander_of.get(ev['id'], ''))
        if not chain:
            r.match(phaseTargets=join(p['target_id'] for p in ev['phases']))
        ok_min = re.search(r'for (\d+) minutes', ev['state_on_success'])
        if ok_min:
            r.match(successSeconds=int(ok_min.group(1)) * 60)
        bad_min = re.search(r'for (\d+) minutes', ev['state_on_failure'])
        if bad_min:
            r.match(failureSeconds=int(bad_min.group(1)) * 60)
        r.bible['stateOnSuccess'] = ev['state_on_success']
        r.bible['stateOnFailure'] = ev['state_on_failure']
        r.want(present=True, sitesBuilt=True, verbsHandled=True, kindPhase=True, poolLive=True, flagOn=True)
        pool_check(r)
        if ev.get('candidate_encounter_id'):
            r.checks.append(('encounter', lambda rt: rt.get('encounterType', '') != '',
                             'candidate encounter has no runtime type'))
        rows.append(r)

    # ---- hazards
    recipes = {x['id']: x for x in load(bible, F + 'Recipes_201.json')}
    counter_items = {}
    for h in hazards:
        rec = recipes.get(h['counter_recipe_id'], {})
        out = rec.get('output_item_id') or rec.get('output')
        if isinstance(out, dict):
            out = out.get('item_id')
        r = Row('hazard', h['id'], {'counterItem': out} if out else {})
        if out:
            counter_items[out] = h['id']
        radius = re.search(r'(\d+)-stud radius', h['geometry'])
        r.match(event=h['event_id'], site=h['site_id'], kind=h['kind'], damagePerTick=h['damage_per_tick'],
                tickSeconds=h['tick_interval_s'] if h['tick_interval_s'] is not None else '',
                maxExposure=h['max_exposure_s'], speedPct=h['movement_speed_pct'], duration=h['duration_s'],
                warning=h['warning_s'], radius=int(radius.group(1)) if radius else '',
                counterRecipe=h['counter_recipe_id'])
        r.bible['counterItem'] = out or ''
        r.want(present=True, siteBuilt=True, eventLive=True, linked=True, flagOn=True)
        r.checks.append(('counter-item', lambda rt: rt.get('counterWorks') is True,
                         'the bible counter recipe\'s item is not a live protection against this hazard'))
        rows.append(r)

    # ---- caravans
    for v in caravans:
        r = Row('caravan', v['id'])
        r.match(name=v['name'], route=join(v['route']), schedule=join(v['schedule']), stock=join(v['stock_item_ids']),
                stockCap=v['stock_cap'], priceBounds=join(num(x) for x in v['price_bounds']),
                escortEvent=v['escort_event'])
        r.want(present=True, routeOk=True, escortChain=True, escortLinked=True, flagOn=True)
        r.checks.append(('stock-missing', lambda rt: rt.get('stockMissing', '') == '',
                         'stock ids with no item template (not sold)'))
        rows.append(r)

    # ---- wildlife
    for w in load(bible, D + 'Wildlife_32.json'):
        r = Row('wildlife', w['id'])
        r.match(name=w['name'], district=w['district_id'], habitat=w['habitat'], behavior=w['behavior'],
                anchor=w['observation_anchor'], rare=w['rare_variant'], noDamage=w['no_damage'])
        r.want(present=True, habitatBuilt=True, bestiary='Bestiary', flagOn=True)
        rows.append(r)

    # ---- bestiary
    for b in load(bible, E + 'Bestiary_80.json'):
        r = Row('bestiary', b['id'], {'subject': b['encounter_id']})
        r.match(subject=b['encounter_id'], name=b['name'], lore=b['lore'], counter=b['counterplay'])
        r.want(present=True, live=True, grimoire='Bestiary', flagOn=True)
        rows.append(r)

    # ---- quest finale branches
    for q in load(bible, D + 'Quests_400.json'):
        for i, o in enumerate(q.get('objectives', []), 1):
            enc_id = o.get('candidate_encounter_id')
            if not enc_id or o['kind'] != 'branch':
                continue
            for b in o['branches']:
                r = Row('questEncounter', f"{q['id']}.S{i}#{b['id']}",
                        {'step': f"{q['id']}.S{i}", 'branch': b['id']})
                r.bible['action'] = b['action']
                r.bible['candidate'] = enc_id
                src = by_enc.get(enc_id)
                expected = enc_id
                if src and src.get('source_definition') and src['kind'] == 'enemy':
                    expected = enemy_types.get(src['source_definition']['mechanic'], '?')
                r.bible['expectedType'] = expected
                r.want(present=True, quest=q['id'], blocked='', seam='', flagOn=True)
                r.checks.append(('quest-type', lambda rt, ex=expected, c=enc_id: rt.get('kind') != 'defeat' or (
                    rt.get('enemyType') == ex and rt.get('encounter') == c and rt.get('typeLive') is True),
                    'defeat branch does not bind its named encounter'))
                rows.append(r)

    # ---- buildings
    for b in load(bible, D + 'Buildings_280.json'):
        home = '.HOME.' in b['id']
        removed = home and int(b['id'].rsplit('.', 1)[1]) in (3, 4, 5, 9)
        # founder FA-0.47-11: the public crafting / research / garden / restoration briefs were removed
        r = Row('building', b['id'], {'home': home, 'removed': 'FA-0.47-11'} if removed else {'home': home})
        pl = b['placement']
        fp = pl.get('suggested_footprint_studs') or [None, None]
        if removed:
            r.bible['name'] = b['name']
            r.notes.append('removed: public facility removed by founder FA-0.47-11 (house ownership unlocks it)')
        elif home:
            r.bible['name'] = b['name']
            r.checks.append(('home-brief', lambda rt: rt.get('present') is True,
                             'neighborhood brief building not built'))
        else:
            r.match(district=b['district_id'], sizeX=fp[0], sizeZ=fp[1], floor=pl['floor'],
                    rooms=join(sorted(x['id'] for x in b['rooms'])))
            r.want(present=True, flagOn=True)
        rows.append(r)

    # ---- special loot (FA-0.47-05) + unidentified (FA-0.47-07)
    special = set(index['special'])
    for x in items.values():
        if x['id'].startswith('GDE.Flex.') or (x['id'].startswith('GDE.Boss.') and x['rarity'] in ('Mythical', 'Divine')):
            special.add(x['id'])
    unident = set(index['unidentified'])
    for sid in sorted(special):
        b = items.get(sid)
        fam = 'unidentified' if sid in unident else 'special'
        r = Row(fam, sid)
        if b:
            r.match(name=b['name'], rarity=b['rarity'])
        r.want(template=True, listed=True, resolves=True, sourcePending=False, seam='', flagOn=True)
        if fam == 'unidentified':
            r.want(inSet=True, unidentified=True)
        else:
            r.want(unidentified=False)
        r.checks.append(('function', lambda rt: rt.get('function', '') != '', 'no function / collectible purpose'))
        r.checks.append(('grimoire', lambda rt: rt.get('grimoire', '') != '', 'no Grimoire entry'))
        rows.append(r)

    # ---- field kit (runtime protections / marks / tools) + their bible kin
    kin = re.compile(r'(Warmth Elixir|Clarity Tea|Survey Chalk|Signal Chalk|Inspection Lens|Alignment Plumb)$')
    fk = set(index['fieldKit']) | set(counter_items)
    for x in items.values():
        if kin.search(x['name']):
            fk.add(x['id'])
    for fid in sorted(fk):
        b = items.get(fid)
        r = Row('fieldKit', fid)
        if b:
            r.match(name=b['name'])
            r.bible['use'] = b.get('use', '')
        if fid in counter_items:
            r.bible['counterFor'] = counter_items[fid]
        r.want(template=True, works=True, sourcePending=False, seam='', flagOn=True)
        r.checks.append(('sources', lambda rt: rt.get('sources', '') != '', 'no live source'))
        rows.append(r)

    # ---- site counters + site tools
    # OB-F-60 (F closure): the M.D03 laboratory counter also sells a research
    # specimen record through the same SiteCounterService framework
    f_counters = {'GDE.VendorBinding.ThermalWitnessStrip'}
    for v in load(bible, C + 'Vendors.json'):
        if v['item_id'] not in fk and v['id'] not in f_counters:
            continue
        r = Row('siteCounter', v['id'])
        r.match(site=v['site_id'], npc=v['npc_id'], stock=f"{v['item_id']}@{v['price_gold_candidate']}")
        r.want(present=True, siteBuilt=True, roomBuilt=True, flagOn=True)
        rows.append(r)
    for tool in index['siteTool']:
        r = Row('siteTool', tool)
        r.want(present=True, itemTemplate=True, siteBuilt=True, roomBuilt=True, flagOn=True)
        rows.append(r)
    return rows


def pool_check(row):
    row.checks.append(('pool-items', lambda rt: rt.get('poolItems', 1) > 0,
                       'reward pool has no bound item (generic theme loot only)'))


def evaluate(row):
    rt = row.runtime
    if rt.get('present') is False or rt.get('template') is False:
        row.findings.append({'rule': 'missing', 'bible': 'runtime record', 'runtime': 'none'})
        return
    for k, v in row.bible.items():
        if k in rt and rt[k] != v and not (isinstance(v, (int, float)) and isinstance(rt[k], (int, float))
                                            and abs(rt[k] - v) < 1e-9):
            row.findings.append({'rule': f'match:{k}', 'bible': v, 'runtime': rt[k]})
    for k, v in row.expect.items():
        if rt.get(k) != v:
            row.findings.append({'rule': f'expect:{k}', 'bible': v, 'runtime': rt.get(k)})
    for rule, fn, msg in row.checks:
        if not fn(rt):
            row.findings.append({'rule': rule, 'note': msg})


def classify(row, ob_f01):
    """Attach an OB row to each finding, or leave it unmapped (the run fails)."""
    rt = row.runtime
    for f in row.findings:
        rule = f['rule']
        ob = KNOWN.get((row.family, rule))
        if row.family == 'building' and rule == 'missing' and row.bind.get('removed'):
            # founder FA-0.47-11: a removed public facility brief (ACCEPTED_BLOCKED)
            ob = 'OB-F-61'
        if row.family == 'fieldKit' and rule == 'missing':
            # a bible field-kit item whose only bible source is an F recipe (Recipes_201)
            ob = 'OB-F-03' if row.seam_owner == 'F' else ('OB-E-28' if row.craft_only else None)
        if row.family == 'fieldKit' and row.craft_only and rule in ('expect:sourcePending', 'sources'):
            # 0.47 F items: the template exists (Config/Items/Crafted047F); 0.47 F recipes
            # bound every bible recipe (OB-F-21), and what is left waits on a recipe input
            # with no live source yet (OB-F-32)
            ob = 'OB-F-32'
        if row.family == 'caravan' and rule == 'stock-missing':
            missing = set(filter(None, rt.get('stockMissing', '').split(',')))
            ob = 'OB-F-01' if missing <= ob_f01 else None
            f['note'] = 'not sold: ' + ', '.join(sorted(missing))
        f['ob'] = ob


def status_of(row, bench):
    rt = row.runtime
    if row.bind.get('removed') and all(f.get('ob') == 'OB-F-61' for f in row.findings):
        return 'ACCEPTED_BLOCKED'
    if rt.get('present') is False or rt.get('template') is False:
        return 'OPEN'
    if row.findings or rt.get('flagOn') is not True:
        return 'IMPLEMENTED'
    if row.id in bench:
        return 'RUNTIME_VERIFIED'
    return 'INTEGRATED'


def obligations(repo):
    text = (repo / 'docs/audits/0.47/OBLIGATIONS.md').read_text(encoding='utf-8')
    out = {}
    for line in text.splitlines():
        m = re.match(r'\| (OB-[A-Z]-\d+[a-z]?) \|', line)
        if m:
            cells = [c.strip() for c in line.split('|')]
            out[m.group(1)] = cells[6] if len(cells) > 6 else ''
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--bible', required=True)
    ap.add_argument('--lune', required=True)
    ap.add_argument('--repo', default='.')
    args = ap.parse_args()
    repo = Path(args.repo).resolve()
    with tempfile.TemporaryDirectory() as scratch:
        idx = Path(scratch) / 'index.json'
        subprocess.run([args.lune, 'run', 'tools/audit/e047_catalogue', 'index', str(idx)], cwd=repo, check=True,
                       capture_output=True)
        index = json.loads(idx.read_text(encoding='utf-8'))
        rows = build(args.bible, index, repo)
        req = Path(scratch) / 'requests.json'
        req.write_text(json.dumps({'rows': [{'family': r.family, 'id': r.id, 'bind': r.bind} for r in rows]}),
                       encoding='utf-8')
        out = Path(scratch) / 'facts.json'
        subprocess.run([args.lune, 'run', 'tools/audit/e047_catalogue', 'facts', str(req), str(out)], cwd=repo,
                       check=True, capture_output=True)
        facts = json.loads(out.read_text(encoding='utf-8'))['rows']
    assert len(facts) == len(rows)
    seams = {}
    seam_src = (repo / 'src/shared/Config/ItemSeams047.luau').read_text(encoding='utf-8')
    for sid, owner in re.findall(r'\["([^"]+)"\] = \{\n\t\tcategory = "[^"]*",\n\t\towner = "(\w)"', seam_src):
        seams[sid] = owner
    ob_text = (repo / 'docs/audits/0.47/OBLIGATIONS.md').read_text(encoding='utf-8')
    f01 = next(line for line in ob_text.splitlines() if line.startswith('| OB-F-01 |'))
    ob_f01 = {f'GDE.Material.{n}' for n in re.findall(r'`(?:GDE\.Material\.)?(\d{4})`', f01)}
    craft_only = set()
    item_rows = {x['id']: x for x in load(args.bible, C + 'Items_1500.json')}
    for rid, x in item_rows.items():
        if (x.get('acquisition') or {}).get('kind') == 'craft':
            craft_only.add(rid)
    bench_text = ''.join(p.read_text(encoding='utf-8') for p in (repo / 'docs/audits/0.47/runtime').glob('E-BENCH-*'))
    bench = {r.id for r in rows if bench_text and r.id in bench_text}
    obs = obligations(repo)
    for r, f in zip(rows, facts):
        assert f['family'] == r.family and f['id'] == r.id
        r.runtime = f['runtime']
        r.seam_owner = seams.get(r.id, '')
        r.craft_only = r.family == 'fieldKit' and r.id in craft_only
        evaluate(r)
        classify(r, ob_f01)
    # runtime records no bible row names
    named = Counter()
    extra = []
    for r in rows:
        named[(r.family, r.id)] += 1
    fam_alias = {'special': ('special', 'unidentified'), 'unidentified': ('unidentified',)}
    for fam, ids in index.items():
        if fam in ('bossMaterial',):
            continue
        for i in ids:
            fams = fam_alias.get(fam, (fam,))
            if fam == 'bestiary':
                ok = any(r.family == 'bestiary' and r.id == i for r in rows)
            else:
                ok = any((x, i) in named for x in fams)
            if not ok:
                extra.append(f'{fam}:{i}')
    unmapped = [(r.family, r.id, f) for r in rows for f in r.findings if not f.get('ob')]
    missing_ob = sorted({f['ob'] for r in rows for f in r.findings if f.get('ob') and f['ob'] not in obs})
    fixture = []
    for r in rows:
        fixture.append(OrderedDict([
            ('family', r.family), ('id', r.id), ('bind', r.bind), ('bible', r.bible), ('expect', r.expect),
            ('runtime', r.runtime), ('findings', r.findings), ('notes', r.notes), ('status', status_of(r, bench)),
        ]))
    # one row per line (reviewable diffs)
    body = ',\n'.join(json.dumps(row, ensure_ascii=False, separators=(',', ':')) for row in fixture)
    (repo / FIXTURE).write_text('{"version":1,"extra":' + json.dumps(extra) + ',"rows":[\n' + body + '\n]}\n',
                                encoding='utf-8', newline='\n')
    report(repo, rows, fixture, extra, obs)
    print(f'{len(rows)} rows; findings {sum(len(r.findings) for r in rows)}; unmapped {len(unmapped)}; '
          f'runtime-only {len(extra)}; unknown OB {missing_ob}')
    for fam, rid, f in unmapped[:80]:
        print('  UNMAPPED', fam, rid, f)
    for e in extra[:40]:
        print('  RUNTIME-ONLY', e)
    return 1 if unmapped or extra or missing_ob else 0


def cell(v):
    s = str(v)
    return s.replace('|', '\\|').replace('\n', ' ')


def report(repo, rows, fixture, extra, obs):
    by_fam = OrderedDict((f, []) for f in FAMILIES)
    for r, fx in zip(rows, fixture):
        by_fam[r.family].append((r, fx['status']))
    lines = [
        '# 0.47 Chapter E: full catalogue audit (FA-0.47-03)',
        '',
        'GENERATED by `tools/audit/e047_catalogue.py` (do not edit; re-run it, see "Reproduce" below).',
        'Every bible record of the Chapter E catalogue, and the C / D records Chapter E binds, is compared',
        'bible source -> runtime config -> runtime consumer binding. Fixture: `tests/fixtures/Catalogue047E.json`;',
        '`tests/Catalogue047E.spec.luau` recomputes every row\'s runtime facts on each check, so the audit',
        're-runs with the suite and fails on any unaudited drift.',
        '',
        'Status levels (FA-0.47-03): `OPEN` (no runtime record), `IMPLEMENTED` (record exists; a binding is',
        'missing and registered in `OBLIGATIONS.md`, or its flag is not in the Gameplay profile), `INTEGRATED`',
        '(record + every binding + flag on in the Gameplay profile), `RUNTIME_VERIFIED` (a',
        '`runtime/E-BENCH-*` record names it: none exists yet), `ACCEPTED_BLOCKED` (a neighborhood brief whose public',
        'facility founder FA-0.47-11 removed, OB-F-61). `ACCEPTED` is never self-issued.',
        '',
        '## Summary',
        '',
        '| Family | Records | OPEN | IMPLEMENTED | INTEGRATED | RUNTIME_VERIFIED | ACCEPTED_BLOCKED | Findings | '
        'Obligations |',
        '|---|---|---|---|---|---|---|---|---|',
    ]
    total = Counter()
    for fam, items in by_fam.items():
        c = Counter(s for _, s in items)
        nf = sum(len(r.findings) for r, _ in items)
        ob = sorted({f['ob'] for r, _ in items for f in r.findings if f.get('ob')})
        lines.append(f'| {FAMILIES[fam]} | {len(items)} | {c["OPEN"]} | {c["IMPLEMENTED"]} | {c["INTEGRATED"]} | '
                     f'{c["RUNTIME_VERIFIED"]} | {c["ACCEPTED_BLOCKED"]} | {nf} | {", ".join(ob) or "-"} |')
        total.update(c)
        total['records'] += len(items)
        total['findings'] += nf
    lines.append(f'| **All** | {total["records"]} | {total["OPEN"]} | {total["IMPLEMENTED"]} | {total["INTEGRATED"]} '
                 f'| {total["RUNTIME_VERIFIED"]} | {total["ACCEPTED_BLOCKED"]} | {total["findings"]} | |')
    lines += ['', f'Runtime records that no bible record names: {len(extra)}' + (
        ' (' + ', '.join(extra) + ')' if extra else '.'), '']
    lines += ['## Findings', '',
              "Every finding is registered: its OB row (and that row's status) in `OBLIGATIONS.md`. One line per",
              'rule; the per-entity list is in "Per-family detail" and in the fixture.', '',
              '| Family | Rule | Count | What | Ids | OB (status) |', '|---|---|---|---|---|---|']
    groups = OrderedDict()
    for fam, items in by_fam.items():
        for r, _ in items:
            for f in r.findings:
                key = (fam, f['rule'], f.get('ob'))
                groups.setdefault(key, {'ids': [], 'what': f.get('note') or f'bible / expected `{f.get("bible")}`, '
                                                                         f'runtime `{f.get("runtime")}`'})
                groups[key]['ids'].append(r.id)
    for (fam, rule, ob), g in groups.items():
        ids = g['ids']
        shown = ', '.join(f'`{i}`' for i in ids[:12]) + (f' ... (+{len(ids) - 12})' if len(ids) > 12 else '')
        lines.append(f'| {fam} | {rule} | {len(ids)} | {cell(g["what"])} | {shown} | {ob or "UNMAPPED"} '
                     f'({obs.get(ob, "?")}) |')
    interp = OrderedDict()
    for fam, items in by_fam.items():
        for r, _ in items:
            for n in r.notes:
                interp.setdefault((fam, n.split(':', 1)[0]), []).append((r.id, n))
    lines += ['', '## Documented interpretations (not findings)', '',
              'Deliberate, documented adaptations of a bible field (founder authority or a recorded `[DEFAULT]`).',
              'They are listed so that nothing deviates silently.', '']
    for (fam, kind), entries in interp.items():
        lines.append(f'- **{fam} / {kind}** ({len(entries)}): ' + '; '.join(
            f'`{rid}`: {cell(n.split(":", 1)[1].strip())}' for rid, n in entries[:4]) + (
            f'; ... (+{len(entries) - 4}, see the fixture `notes`)' if len(entries) > 4 else ''))
    lines += [''] + NOTES.strip('\n').split('\n') + ['']
    lines += ['', '## Per-family detail', '']
    for fam, items in by_fam.items():
        lines += [f'### {FAMILIES[fam]} ({len(items)})', '',
                  'Checked: ' + checked_text(fam), '',
                  '| Id | Status | Findings |', '|---|---|---|']
        for r, s in items:
            fs = '; '.join(f['rule'] for f in r.findings) or '-'
            lines.append(f'| `{r.id}` | {s} | {fs} |')
        lines.append('')
    (repo / REPORT).write_text('\n'.join(lines), encoding='utf-8', newline='\n')


NOTES = """
## How to read this audit

- **Three-way check.** Every row holds the bible values that must hold at runtime (`bible`), the runtime facts
  computed from the loaded config and its consumers (`runtime`: built site, Guards type, family handler, district
  pool, event link, Grimoire chapter, Gameplay-profile flag ...), the expectations (`expect`) and the findings.
- **Behaviour is pinned by the lane specs**, not re-implemented here: enemy families (`Enemies047`), boss phases,
  challenge, summons, wandering, signature + jackpot draw (`Bosses047`, `Seams047E` OB-E-06 / 10 / 11, `BossGear047`),
  event lifecycle and chain start = predecessors resolved (`Events047`, `Seams047E` "OB-E-10 chain start"), caravans
  and hazards (`Caravans047`, `ItemSeams047E`), wildlife (`Seams047E` OB-E-05 / 13), special loot and custody
  (`SpecialLoot047`, `Custody047E`, `Closure047E`), sites (`Sites047`, `World047D`). This audit checks that every
  catalogue record is bound to those systems.
- **Chain activation / completion.** Bible trigger "prior eligible district event success or failure" = runtime
  `trigger = "chain"` with the bible predecessors; a chain opens once both predecessors resolved and a phase whose
  predecessor failed needs `ChainFailedExtra` more targets (`World.DistrictEvents`); it completes when its two phases
  are done within the bible duration. District events: success restores the public route for the bible 10 minutes
  (`RouteRestoredSeconds` 600), failure keeps the hazard zone 5 minutes (`HazardSeconds` 300).
- **Reachability of boss rewards.** `signature` = in the plain signature roll; `challenge` = only in the challenged
  roll (all 16 Witness Trophies; every boss has a challenge); `jackpot` = the Perfect Echo share of that boss's
  jackpot outcome (`Config/SpecialLoot047`). The 16 Witness Seals are granted only to challengers and consumed by
  Witness attunement.

## Fixed by this audit

- **Inherited boss challenge titles.** The 8 inherited bosses had a working challenge (OB-E-11) but granted no
  title, although the bible names one (`expansion_challenge.title`, e.g. "Bellkeeper Under the Weir Witness"): the
  authored reward was disconnected. Now `Config/Bosses047.InheritedTitles` + 8 `Config/Cosmetics` titles (bible
  text) and `Util/BossRules047.challengeTitle` (EncounterService grants it on a passed challenge, same idempotent
  unlock as the new bosses). Test: `Catalogue047E` "fix: the eight inherited bosses grant their bible challenge title".

## New obligations registered (OBLIGATIONS.md)

- **OB-F-08** (F): Arena Dioramas (bible furniture) and Witness Trophies (bible display) need a home display.
- **OB-E-28** (F): 21 craft-only field-kit items (14 hazard counter recipe outputs, 7 survey chalks).
- **OB-E-29** (E closure): the 32 inherited catalog enemies run the shared Guards type of their mechanic.
- **OB-E-30a** (E closure, code): own boss bodies + caravan road pathing (IMPLEMENTED); **OB-E-30b** (0.5 visual
  update, FA-0.47-08): the real models (drop-in), does not block 0.47 H.
- **OB-E-31** (E closure): the 8 new bosses' bible exit anchors (recovery lane + gate face the built exit room).

## Deliberate adaptations not counted as findings (recorded [DEFAULT]s, calibration 0.65)

- Item gold values and bag slots: boss and special items clamp into the inherited tier x rarity band
  (`bosses047.py`, `items047.py`; C decision "valuables stay in the inherited value band"); the bible
  `gold_value` is a candidate.
- Boss pieces: the bible sidegrade candidate (`use`) is replaced by the FA-0.47-06 trait (row notes).
- Event phase verbs and boss / enemy shapes, numbers marked [DEFAULT] in the lane notes (E/EVENTS.md,
  E/BOSSES.md, E/ENEMIES.md); new-boss challenge title text (row notes: the bible title names the pre-rename boss).

## Reproduce

```
rojo sourcemap default.project.json -o sourcemap.json
python -I -X utf8 tools/audit/e047_catalogue.py --bible <bible root> --lune <shared-toolchain>/lune.exe
```
Also run by `tools/audit/regen047.py` (last generator step). Exit 1 = a finding with no OB row, a runtime record
no bible record names, or an OB id missing from the register. `tests/Catalogue047E.spec.luau` fails until the audit
is re-run after any change to the audited config.
"""


CHECKED = {
    'enemy': 'inherited: catalog name / region / habitat district / mechanic / telegraph / counter / drop pool, Guards '
             'type of its mechanic, pool live, Bestiary entry, flag, own behavior binding (`Enemies047.Catalog`: family + '
             'handler, valid shaped tell, bible telegraph / counter / pool, flag Enemies047; OB-E-29); GDE.Enemy: name, region, district, behavior '
             'family + its handler (`Enemies/Families`), habitat site built, stats_candidate = config and Guards '
             'type, rare variants, reward pool bound (`LootTables.DistrictPools`), Bestiary entry, flag.',
    'elite': 'telegraph, mechanic, counter and modifier = bible; at least one enemy lists it; flag.',
    'boss': 'name / region / arena (inherited) or district / habitat built / stats / phase thresholds (new); three '
            'distinct phase mechanics, challenge hooked (inherited: hooked verbs, new: mechanic + title), respawn '
            'time, summon ritual = bible and built, signature pool, Witness Seal, wandering variant = bible and '
            'linked to its live event, Bestiary entry, flags.',
    'bossPool': 'boss, denominator and every entry\'s weight / challenge flag = bible (the Perfect Echo `excluded` '
                'marker is the FA-0.47-05 jackpot path), flag.',
    'bossReward': 'template exists with bible name / rarity / tier / kind, not sourcePending, no seam; acquisition '
                  'path reachable (signature roll, challenge-only roll, or the boss jackpot for Perfect Echo); '
                  'function: Focus / Wardcoat trait (FA-0.47-06), material with a consumer, collectible purpose; '
                  'Grimoire entry.',
    'bossMaterial': 'distinct Material template (no Essence / Metal alias), dropped by its boss, bible commission + '
                    'site, consumer (GearProjects / bible masterwork) or OB-F-04.',
    'witnessSeal': 'template, granted only through a passed challenge, consumed by Witness attunement, Grimoire.',
    'event': 'inherited: crosswalk row = bible variant (district, name, reward), catalog runner, reward pool; '
             'district / chain: region, district, kind, trigger (schedule / anomaly / chain predecessors), '
             'duration, reward pool live, named encounter -> runtime type, every phase site = bible and built, phase '
             'verbs handled by `DistrictEventField047`, the kind on one phase, success / failure state durations = '
             'bible, escort / hazard / wandering links = bible.',
    'hazard': 'event, site (built), kind, damage / tick, tick, max exposure, speed, duration, warning, radius, '
              'counter recipe = bible; linked to its event; the counter recipe\'s item is a live protection of its '
              'class.',
    'caravan': 'name, route (districts exist), schedule, stock, stock cap, price bounds, escort chain = bible; every '
               'stock id resolves (OB-F-01 otherwise).',
    'wildlife': 'name, district, habitat (built), behavior, observation anchor, rare variant, no damage = bible; '
                'Bestiary entry.',
    'bestiary': 'subject, name, lore, counter notes = bible; live Grimoire Bestiary entry.',
    'questEncounter': 'every branch of the 40 finale objectives that name an encounter: the step exists, the quest '
                      'is offered (not blocked, no seam), and a defeat branch binds its named encounter\'s runtime '
                      'type (GDE ids themselves, catalog enemies their mechanic\'s Guards type).',
    'building': 'Exploration047 site with the bible footprint, floor, rooms and district; *.HOME.* briefs: Config/HomeSites047 (built); HOME.3 / 4 / 5 / 9 removed by founder FA-0.47-11 (OB-F-61, ACCEPTED_BLOCKED).',
    'special': 'template with bible name / rarity, SpecialLoot047 source that resolves (boss pool / secret / socket '
               '/ event / district pool / shop), function or collectible purpose, Grimoire entry, no seam, always '
               'identified.',
    'unidentified': 'as special, plus listed in `Unidentified047` (FA-0.47-07).',
    'fieldKit': 'template with bible name, a working field-kit effect or site tool, a live source, no seam; bible kin '
                'items (Warmth Elixirs, Clarity Teas, chalks) and the hazard counter recipe outputs are included.',
    'siteCounter': 'bible Vendors.json site, keeper, item and price; site and room built.',
    'siteTool': 'item template bound to the tool, site and room built.',
}


def checked_text(fam):
    return CHECKED.get(fam, '')


if __name__ == '__main__':
    sys.exit(main())
