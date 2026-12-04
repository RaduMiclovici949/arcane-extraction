"""0.47 H05 acceptance crosswalk: the 484 SP and crafting acceptance records.

    rojo sourcemap default.project.json -o sourcemap.json
    python -I -X utf8 tools/audit/h047_acceptance.py --bible <bible root> --lune <lune(.exe)> [--repo .]

Bible `Chapters/0.47H_.../Data/SP_and_Crafting_Acceptance_Tests.json` (484
records: id, chapter, target_id, steps, expected) is read as DATA only. For
every record this builds one crosswalk row:

  runtime   does the target exist? facts computed from the real config through
            tests/lib/Acceptance047H.luau (which reuses the E / F catalogue
            libraries), dumped by tools/audit/h047_acceptance.luau
  clauses   the record's clauses: its expected clause(s) (record-specific) and
            the legs its steps name (family legs). Every clause has exactly one
            kind of evidence:
              test        named tests (spec file + exact `it` name) that ASSERT
                          the clause; every cited name must exist in its spec
              runtime     a docs/audits/0.47/runtime/*-BENCH-* line naming the
                          record's target (+ the tests)
              baseline    accepted 0.46 evidence reused unchanged (H05)
              superseded  a founder decision / the bible's own source policy
                          replaces the clause (cited)
              gated       B1 / B2 / A24 / physical device / multi-client
              missing     not covered: an OBLIGATIONS.md row (OB-H-100..149)
              blocked     FA-0.47-09 (fishing) / FA-0.47-11 (public stations)
  status    ACCEPTED_BLOCKED  a blocked clause (FA-0.47-09 / FA-0.47-11)
            GAP               target unresolved, or no clause covered
            PARTIAL           some clause missing (named, with its OB row)
            GATED             only gated clauses left
            RUNTIME_VERIFIED  everything covered and a bench line names it
            AUTOMATED_COVERED everything covered by tests / baseline
  specific  the same rule over the record-specific clauses only (so a family
            leg that is open for every record never hides what is proven)

No blanket PASS: a record is never covered by its name alone; a clause cites
the test that asserts it, and a cited name that no spec contains fails the run.
Writes tests/fixtures/Acceptance047H.json and docs/audits/0.47/H/ACCEPTANCE.md;
tests/Acceptance047H.spec.luau recomputes every row's runtime facts, re-checks
every citation and the status rules.
"""
import argparse
import json
import re
import subprocess
import sys
import tempfile
from collections import Counter, OrderedDict
from pathlib import Path

H = 'Chapters/0.47H_Remaining_Content_and_Integration/Data/SP_and_Crafting_Acceptance_Tests.json'
A = 'Chapters/0.47A_Core_Combat_and_Spell_Progression/Data/'
FIXTURE = 'tests/fixtures/Acceptance047H.json'
REPORT = 'docs/audits/0.47/H/ACCEPTANCE.md'
OBLIGATIONS = 'docs/audits/0.47/OBLIGATIONS.md'
RUNTIME_DIR = 'docs/audits/0.47/runtime'
SCHOOLS = ['Fire', 'Frost', 'Storm', 'Arcane', 'Shadow', 'Earth', 'Light']
STATUSES = ['AUTOMATED_COVERED', 'RUNTIME_VERIFIED', 'PARTIAL', 'GAP', 'GATED', 'ACCEPTED_BLOCKED']
COVERED = {'test', 'runtime', 'baseline', 'superseded'}


def load_json(path):
    return json.loads(Path(path).read_text(encoding='utf-8'))


def family_of(rec):
    rid = rec['id']
    if rid.startswith('SP04.Spell.'):
        return 'spell'
    if rid.startswith('SP04.'):
        return 'journey'
    if rid.startswith('SP.Research.Test.'):
        return 'research'
    if rid.startswith('SP.Craft.FirstKnown.'):
        return 'inscription'
    if rid.startswith('CRAFT.Use.'):
        return 'recipe'
    if rid.startswith('CRAFT.Quest.'):
        return 'questCraft'
    if rid.startswith('CRAFT.Hazard.'):
        return 'hazard'
    if rid.startswith('SP.Station.Test.'):
        return 'station'
    raise SystemExit(f'unknown record family: {rid}')


def requests(bible, repo, records):
    """One Lune request per record: family, id and the bind the facts need."""
    journeys = {j['school']: j for j in load_json(Path(bible) / A / 'School_Journeys_7.json')}
    catF = {(r['family'], r['id']): r for r in load_json(repo / 'tests/fixtures/Catalogue047F.json')['rows']}
    catE = {(r['family'], r['id']): r for r in load_json(repo / 'tests/fixtures/Catalogue047E.json')['rows']}

    def cat(table, family, rid):
        row = table.get((family, rid))
        if not row:
            raise SystemExit(f'no catalogue row {family} {rid}')
        return {'family': family, 'id': rid, 'bind': row['bind']}

    out = []
    for rec in records:
        fam = family_of(rec)
        target = rec['target_id']
        if fam == 'journey':
            school, tier = rec['id'].split('.')[1], int(rec['id'].split('.')[2][1:])
            step = next(s for s in journeys[school]['steps'] if s['tier'] == tier)
            bind = {'school': school, 'tier': tier, 'spells': step['spell_ids'], 'site': step['site_id']}
        elif fam == 'spell':
            bind = {'spell': target}
        elif fam == 'research':
            bind = {'spell': target, 'cat': cat(catF, 'research', target)}
        elif fam in ('inscription', 'recipe'):
            bind = {'cat': cat(catF, 'recipe', target)}
        elif fam == 'questCraft':
            bind = {'cat': cat(catF, 'questCraft', target)}
        elif fam == 'station':
            bind = {'cat': cat(catF, 'publicStation', target)}
        else:
            bind = {'cat': cat(catE, 'hazard', target)}
        out.append({'family': fam, 'id': rec['id'], 'bind': bind})
    return out


def run_lune(lune, repo, reqs):
    with tempfile.TemporaryDirectory() as scratch:
        src, dst = Path(scratch) / 'requests.json', Path(scratch) / 'facts.json'
        src.write_text(json.dumps({'rows': reqs}), encoding='utf-8')
        res = subprocess.run([lune, 'run', 'tools/audit/h047_acceptance', str(src), str(dst)], cwd=repo,
                             capture_output=True, text=True, encoding='utf-8', errors='replace')
        if res.returncode != 0:
            raise SystemExit(f'lune failed:\n{res.stdout}\n{res.stderr}')
        return {r['id']: r['runtime'] for r in load_json(dst)['rows']}




# ===== evidence =====
def T(spec, name):
    """A cited test: spec file (under tests/) + its exact `it` name."""
    return {'spec': spec, 'name': name}


def REF(file, term):
    """A cited document line (baseline register row, founder decision, bible policy)."""
    return {'file': file, 'term': term}


BASE = 'docs/BASELINE_0.46/01-requirements-by-system.md'
STATE = 'docs/audits/0.47/EXECUTION_STATE.md'
DECISIONS = 'docs/audits/0.47/FOUNDER_DECISIONS.md'
ACC = 'Acceptance047H.spec.luau'

# --- shared citations (every name is checked against its spec file) ---
ROUTES = [T('Spells047.spec.luau', 'every ordinary spell has a tome item; Buy spells are sold, Research spells have a recipe, Loot spells drop'),
          T('TomeLoot047.spec.luau', "every Research spell's tome has at least one live loot source")]
NO_DUP_STUDY = [T('TomeLearning047.spec.luau', 'studying several copies of one spell is offered once'),
                T(ACC, 'a learned spell is refused a second study, for all 57 (no duplicate first grant)')]
PROTECTED = [T('Law03.spec.luau', 'every attacker/victim state pair')]
ADMISSION = [T('Expedition03.spec.luau', 'higher-tier gear may be owned but not deployed (A03)'),
             T('Expedition03.spec.luau', 'wizard level gate')]
SCHOOL_LOCK = [T('Schools047.spec.luau', 'gates by school knowledge, lesson level 10/35/60 and extraction proof'),
               T(ACC, "learning one school never locks another: a wizard of every school may study each school's tier 2")]
MASTERY = [T('Mastery047G.spec.luau', 'every bible record (fixture) is in the config and names a real spell'),
           T(ACC, 'every SP04 spell has its mastery record (mastery eligibility)')]
MASTERY_PROOF = [T('Mastery047G.spec.luau', 'a region trial completes at rank, once, as a permanent unlock')]
RECOVERY = [T('Economy047.spec.luau', 'the free starter kit is always there after a death'),
            T('Completeness046.spec.luau', 'research teaches the spell; knowledge survives losing every tome (death)')]
INSCRIPTION = [T('Recipes047F.spec.luau', '21 tome inscriptions: first learning needs starter + lesson + proof and pays more; known = replacement'),
               T('Recipes047F.spec.luau', 'an inscription charges the first-learning fee, then the known-replacement fee'),
               T(ACC, 'each of the 21 inscriptions: first-learning fee, one tome per receipt, then the known fee')]
VALIDATE = [T('Logic.spec.luau', 'rejects NaN and huge vectors (exploit input)'),
            T('Security.spec.luau', 'every Request* remote has a server handler'),
            T('CombatLaw046.spec.luau', 'the wind-up slows its caster and the service re-checks everything when it lands')]
INTERRUPT = [T('CombatLaw046.spec.luau', 'hard CC statuses interrupt casts, channels and scrolls'),
             T('CombatLaw046.spec.luau', 'basic spells are instant; tier 3-4 attack spells wind up; defensive and movement kinds never do')]
BIND_SPELL = [T('Spells047.spec.luau', 'every ordinary spell has a tome item; Buy spells are sold, Research spells have a recipe, Loot spells drop'),
              T(ACC, 'each record binds its exact runtime spell: ordinary = tome + a no-premium route; Watch-issued = neither')]
WATCH = [T('TomeLearning047.spec.luau', 'loot-exclusive spells keep their own pool; shop spells stay shop-only; Watch spells have no tome'),
         T('Schools047.spec.luau', 'a Watch-issued spell never counts as knowing a school')]
RECONNECT_SPELL = [T('Completion03.spec.luau', 'a disconnect death marker is taken once and must match the run'),
                   T('Completeness046.spec.luau', 'research teaches the spell; knowledge survives losing every tome (death)')]
CRAFT_SERVICE = [T(ACC, 'every recipe: too little gold is refused with nothing taken; paid, it makes exactly its count')]
CRAFT_DUP = [T('Recipes047F.spec.luau', 'a timed job pays at start, claims once (no duplicate on retry), and overflows to the inbox'),
             T(ACC, 'a duplicate request never makes an output without taking its inputs again')]
CRAFT_MISSING = [T('Recipes047F.spec.luau', 'missing inputs: refused, nothing taken, no output'),
                 T(ACC, 'every recipe: too little gold is refused with nothing taken; paid, it makes exactly its count')]
CRAFT_FULL = [T('Recipes047F.spec.luau', 'a full stash: a canonical recipe still refuses exactly as in 0.46 (no overflow field)'),
              T('Recipes047F.spec.luau', 'a timed job pays at start, claims once (no duplicate on retry), and overflows to the inbox')]
SALE_LOOP = [T(ACC, "no sale loop: a crafted output never sells to a merchant for more than its recipe's gold fee"),
             T('Economy.spec.luau', 'salvage gives ~1 material per 10 gold, split by theme, never for non-valuables')]
HOME_STATION = [T('HouseUnlock047F.spec.luau', 'Regression | FA-0.47-11: every Chapter F recipe needs a home facility at its facility tier'),
                T('Recipes047F.spec.luau', 'home: the facility tier must reach the recipe tier (M8.17)')]
INPUTS = [T('Recipes047F.spec.luau', 'every input is obtainable: a live source, or an OPEN row with its owner (F-professions / G)')]

# use class of a crafted output -> the tests that assert that use works
USE = {
    'Consumable:Heal': [T('Items047F.spec.luau', 'every tonic heals its bible amount over its bible seconds; full health = refused')],
    'Consumable:Mana': [T('Items047F.spec.luau', 'every draught restores its bible mana (instant or over time), never past max; full = refused')],
    'Consumable:Plate': [T('Items047F.spec.luau', 'hostile damage ends a breakOnDamage restore; the rest is lost'),
                         T('CombatLaw046.spec.luau', 'plate damage is kept per armor piece; re-equipping never repairs it')],
    'Consumable:NaturalWard': [T('Items047F.spec.luau', "every hazard's counter recipe output is a template whose effect covers exactly that hazard"),
                               T('Items047F.spec.luau', 'a ward is a buff of the bible size and time; a tea cleanses only its own hazard'),
                               T('ItemSeams047E.spec.luau', 'a ward cuts a tick of its class only, never past MaxWardPct')],
    'Consumable:NaturalCleanse': [T('Items047F.spec.luau', 'a ward is a buff of the bible size and time; a tea cleanses only its own hazard'),
                                  T('ItemSeams047E.spec.luau', 'a tea cleanses one live natural debuff once; nothing to cleanse = nothing used')],
    'Consumable:RouteMark': [T('Items047F.spec.luau', 'a chalk marks only beside a visited site anchor, with its bible audience, time and cap'),
                             T('ItemSeams047E.spec.luau', 'only the owner ever sees a mark (privacy)')],
    'Tool:Lens': [T('Items047F.spec.luau', 'each lens appraises its bible tiers and classes only, instead of the fee'),
                  T('SpecialLoot047.spec.luau', 'the real AppraisalService takes the lens instead of the fee, in one step')],
    'Wand': [T('Items047F.spec.luau', '30 crafted traits: fixed, never rerolled, own tier, a bible trade-off, real stats'),
             T('Items047F.spec.luau', "school scope: a scoped trait's spell stats act only on its element; max mana stays global")],
    'Runestone': [T('Gear047.spec.luau', 'a runestone fits one socket of an eligible slot of its own tier only'),
                  T('Gear047.spec.luau', 'socketing takes the runestone + fee and saves `rs` on the same item')],
    'Broom': [T('Items047F.spec.luau', 'templates: bible slot, tier and plates; gear score counts their tier; brooms carry the bible trait'),
              T('SpecialLoot047.spec.luau', 'the broom in the bag is the one flown: tier speed scaled by its trait, its handling sent')],
    'Spell': [T('TomeLearning047.spec.luau', 'a secured, unbound ordinary tome in the stash can be studied'),
              T('TomeLearning047.spec.luau', 'after studying, knowledge is permanent and the normal replacement price applies')],
    'Unlock': [T('Housing047F.spec.luau', '268 rows: 220 furniture, 16 finishes, 32 boss displays, each a placeable piece'),
               T('Housing046.spec.luau', 'furniture comes from gold, mock Robux, crafting, loot and achievements, all wired')],
}
USE['Trinket'] = USE['Wand']
USE['Armor'] = USE['Wand']
# the 24 inherited 0.46 recipes (bible legacy_reference): their use is the accepted 0.46 behaviour
LEGACY_USE = {
    'Tool': [REF(BASE, '| GC.B.17 |')],
    'Consumable:Heal': [REF(BASE, '| M5.14 |')],
    'Consumable:Mana': [REF(BASE, '| M5.1 |')],
    'Consumable:Plate': [REF(BASE, '| M5.2 |')],
    'Wand': [REF(BASE, '| M5.E3 |')],
    'Trinket': [REF(BASE, '| M5.E3 |'), REF(BASE, '| A05 |')],
    'Armor': [REF(BASE, '| M5.E3 |'), REF(BASE, '| M5.2 |')],
}
LEGACY_TESTS = [T('Recipes047F.spec.luau', 'the 24 bible audit rows match their canonical recipe exactly; the 12 extra stay; no 0.47 field'),
                T('Gear047.spec.luau', 'every 0.46 trait combination stays above the new floors (legacy unchanged)')]

# spell kind -> the tests that assert its family's behaviour (geometry, caps, channels, wards)
KIND = {
    'pattern': [T('Spells047.spec.luau', 'every pattern is valid and per-target caps never exceed the sum of their strikes'),
                T('Spells047.spec.luau', 'caps damage per target and rejects malformed strikes')],
    'Beam': [T('Spells047.spec.luau', 'channels are bounded: every new beam has maxDuration and a cap')],
    'mark': [T('Spells047.spec.luau', "marks are caster-specific statuses consumed by their element; consumers name real statuses")],
    'major': [T('Spells047.spec.luau', 'major shields are exactly Stone Skin, Mountain Heart and Solar Aegis')],
    'Utility': [T('UtilityMagic047.spec.luau', 'the Utility handler dispatches mode Fixture to FixtureService')],
}
NUMBERS_NEW = [T(ACC, "every number a new spell's expected clause states is in its runtime definition, or the clause is a registered gap")]
INHERITED_KEPT = [T('Spells047.spec.luau', 'keeps all 62 inherited spell ids'),
                  T('Completion03.spec.luau', 'the v0.1 balance covers all 62 spells and only real ids')]

QUEST_CRAFT = [T('Recipes047F.spec.luau', 'each maps onto its existing quest: exact binding, count and anchors'),
               T('Recipes047F.spec.luau', 'the output is quest custody: exact input, one per requirement, no duplicate, never an item')]
QUEST_FACT = [T('AuthoredQuestEvidence.spec.luau', 'accepts a committed fact only for the correct player, quest instance and target, once'),
              T('AuthoredQuestEvidence.spec.luau', 'registers an authoritative runtime binding for every catalogue quest')]

HAZ_BOUND = [T('Caravans047.spec.luau', 'damage ticks each interval and is capped at max exposure per player per instance'),
             T('Caravans047.spec.luau', 'debuffs slow through the existing Slow magnitude, capped the same way')]
HAZ_PHASE = [T('Caravans047.spec.luau', 'pulses: warning first, then active, then calm, until the instance ends'),
             T('Caravans047.spec.luau', '16 contracts, every one valid and bound to a real district and event')]
HAZ_NATURAL = [T('ItemSeams047E.spec.luau', 'the services wire it through NaturalHazardService + StatusService, never around them'),
               T('ItemSeams047E.spec.luau', 'a ward never makes a Ghost eligible: the environment rule is unchanged')]
HAZ_EXIT = [T('Caravans047.spec.luau', 'never near a mandatory exit, Waygate or spawn: placement refuses those spots'),
            T('Caravans047.spec.luau', 'never on Ghosts: an ineligible player takes nothing and uses no exposure')]
HAZ_DENIAL = [T('ItemSeams047E.spec.luau', 'a tea cleanses one live natural debuff once; nothing to cleanse = nothing used'),
              T('ItemSeams047E.spec.luau', 'a ward cuts a tick of its class only, never past MaxWardPct')]
HAZ_RECIPE = [T('Items047F.spec.luau', "every hazard's counter recipe output is a template whose effect covers exactly that hazard")]

STATION = [T('HouseUnlock047F.spec.luau', 'Regression | FA-0.47-11: no public station config, rule, reach check or reading-room window'),
           T('Recipes047F.spec.luau', 'the bible public station is only recorded (fixture), never a runtime field')]

# OBLIGATIONS rows this crosswalk registers (OB-H-100..149) or reuses
OB_JOURNEY = 'OB-H-100'   # fresh-account integrated Studio journeys (encounter, extraction, timings, recovery)
OB_NUMBERS = 'OB-H-101'   # per-spell catalogue numbers with no runtime field
OB_BUILD = 'OB-H-102'     # same-budget four-slot build comparison (SP03)
OB_COMPARE = 'OB-H-103'   # crafted output vs nearest substitute, cost / time comparison
OB_FISHING = 'OB-F-26'
OB_PUBLIC = 'OB-F-61'
OB_INPUT = 'OB-F-50'


def clause(key, text, kind, specific, tests=None, bench=None, refs=None, gate=None, ob=None, **extra):
    c = OrderedDict([('key', key), ('text', text), ('kind', kind), ('specific', specific)])
    if tests:
        c['tests'] = tests
    if bench:
        c['bench'] = bench
    if refs:
        c['refs'] = refs
    if gate:
        c['gate'] = gate
    if ob:
        c['ob'] = ob
    c.update(extra)
    return c


def covered(key, text, specific, tests=None, bench=None, refs=None, kind=None, **extra):
    k = kind or ('runtime' if bench else ('test' if tests else 'baseline'))
    return clause(key, text, k, specific, tests=tests, bench=bench, refs=refs, **extra)


# ===== bench records (docs/audits/0.47/runtime/*-BENCH-*) =====
NOT_EVIDENCE = re.compile(r'\bnot (run|covered|exercised)\b', re.I)


def bench_lines(repo):
    """(file, line number, text) of every line that is runtime evidence: a section
    headed "Not run / covered / exercised", a line starting "Not ...", and a
    section marked superseded by FA-0.47-11 are not."""
    out = []
    for path in sorted((repo / RUNTIME_DIR).glob('*-BENCH-*.md')):
        skip, heading = False, False
        for n, line in enumerate(path.read_text(encoding='utf-8').split('\n'), 1):
            if line.startswith('#'):
                skip, heading = bool(NOT_EVIDENCE.search(line)), True
                continue
            if heading and line.strip():
                heading = False
                if line.startswith('> **Superseded by FA-0.47-11'):
                    skip = True
            if skip or re.match(r'\s*(- )?\**Not ', line) or line.startswith('|---'):
                continue
            out.append((path.name, n, line))
    return out


def whole(text, term):
    """`term` as a whole id / name in `text` (not a prefix of a longer id)."""
    return re.search(r'(?<![\w.])' + re.escape(term) + r'(?![\w]|\.[\w])', text) is not None


def bench_for(lines, files, terms, table_only=False):
    hits = []
    for name, n, line in lines:
        if not any(name.startswith(f) for f in files):
            continue
        if table_only and not line.startswith('|'):
            continue
        for term in terms:
            if whole(line, term):
                hits.append({'file': name, 'line': n, 'term': term})
                break
    return hits


# ===== spell numbers =====
def fmt(v):
    v = round(v, 6)
    if v == int(v) and abs(v) < 1e15:
        return str(int(v))
    return '%.6g' % v


def expected_numbers(expected):
    """Every number the effect part of an SP04 expected clause states, each with
    its accepted runtime spellings (n; n % as a fraction, a multiplier left or
    a multiplier added)."""
    text = expected.split('; counter:')[0]
    text = re.sub(r'(max|cap)(\d)', r'\1 \2', text)
    out = []
    for m in re.finditer(r'(?<![A-Za-z0-9.])\d+(?:\.\d+)?', text):
        n = float(m.group(0))
        alts = [fmt(n)]
        for v in (n / 100, 1 - n / 100, 1 + n / 100):
            if fmt(v) not in alts:
                alts.append(fmt(v))
        if alts not in out:
            out.append(alts)
    return out


# ===== clauses per family =====
def journey_clauses(rec, f, ctx):
    routes_ok = f.get('present') and not f.get('noRoute') and f.get('damaging', 0) > 0
    tier = f.get('tier')
    run = bench_for(ctx['bench'], ('H-BENCH-',), [rec['id']])
    cs = [
        covered('routes', 'each tier spell route available, no premium', True, detail=f.get('routes'),
                tests=ROUTES + [T(ACC, "every tier step's spells are of its school and tier, each with a no-premium route, one damaging at least")])
        if routes_ok else clause('routes', 'each tier spell route available, no premium', 'missing', True, ob=OB_JOURNEY,
                                 detail=f.get('noRoute') or f.get('mismatched')),
        covered('noDuplicate', 'no duplicate grant', True, tests=NO_DUP_STUDY),
        covered('schoolLock', 'no school lock', True, tests=SCHOOL_LOCK),
        covered('protected', 'no protected-target bypass', True, tests=PROTECTED),
        covered('admission', 'no admission bypass', True, tests=ADMISSION),
        clause('build', 'viable measured same-budget build (four-slot comparison)', 'missing', True, ob=OB_BUILD),
        covered('timings', 'fresh-account integrated run: offensive use, encounter and extraction; observed timings / costs',
                True, bench=run) if run else
        clause('timings', 'fresh-account integrated run: offensive use, encounter and extraction; observed timings / costs',
               'missing', True, ob=OB_JOURNEY),
        covered('recovery', 'recovery after loss (free starter kit, knowledge kept)', False, tests=RECOVERY),
        covered('mastery', 'mastery proof', False, tests=MASTERY_PROOF),
        covered('craftAlternative', 'craft alternative (inscriptions, rechecked F)', False, tests=INSCRIPTION),
    ]
    return cs


def spell_clauses(rec, f, ctx):
    target = rec['target_id']
    cat = ctx['catalogue'][target]
    inherited = cat['source_policy'].startswith('Preserve')
    issued = f.get('source') == 'Issued'
    cs = []
    expect_numbers = []
    if inherited:
        cs.append(clause('numbers', 'every number the effect states (inherited spell: the catalogue marks them historical candidates, live tuning kept)',
                         'superseded', True, tests=INHERITED_KEPT, refs=[REF(STATE, 'Runtime tuning of the 62 inherited spells is kept (A03)')]))
    else:
        expect_numbers = expected_numbers(rec['expected'])
        have = set((f.get('numbers') or '').split(','))
        unmatched = [alts[0] for alts in expect_numbers if not (set(alts) & have)]
        measured = bench_for(ctx['bench'], ('H-BENCH-',), [rec['id']])
        if unmatched and measured:
            cs.append(covered('numbers', 'every number the effect states is in the runtime definition', True,
                              tests=NUMBERS_NEW, bench=measured, unmatched=','.join(unmatched)))
        elif unmatched:
            cs.append(clause('numbers', 'every number the effect states is in the runtime definition', 'missing', True,
                             ob=OB_NUMBERS, unmatched=','.join(unmatched), tests=NUMBERS_NEW))
        else:
            cs.append(covered('numbers', 'every number the effect states is in the runtime definition', True,
                              tests=NUMBERS_NEW, unmatched=''))
    kinds = []
    if f.get('pattern'):
        kinds.append('pattern')
    if f.get('kind') == 'Beam' and not inherited:
        kinds.append('Beam')
    if f.get('mark'):
        kinds.append('mark')
    if f.get('major'):
        kinds.append('major')
    if f.get('kind') == 'Utility' and f.get('mode') == 'Fixture':
        kinds.append('Utility')
    tests = [t for k in kinds for t in KIND[k]] + INTERRUPT
    bench = bench_for(ctx['bench'], ('A-BENCH-1', 'A-BENCH-4', 'A-BENCH-5'), [cat['name'], target], table_only=True)
    text = 'behaviour, geometry, cap and counters of the effect'
    if inherited:
        cs.append(covered('behaviour', text, True, tests=tests, bench=bench,
                          refs=[REF('docs/UPDATE_0.2.md', 'WP1')] if not bench else None))
    else:
        cs.append(covered('behaviour', text, True, tests=tests, bench=bench))
    cs += [
        covered('bind', 'exact runtime spell + generated tome (none for Watch-issued)', False, tests=BIND_SPELL),
        covered('validate', 'valid use and denial (server validation, wind-up re-check)', False, tests=VALIDATE),
        covered('protected', 'protected targets', False, tests=PROTECTED),
        covered('mastery', 'mastery eligibility', False, tests=MASTERY),
        covered('reconnect', 'reconnect keeps knowledge and the run state', False, tests=RECONNECT_SPELL,
                refs=[REF(BASE, '| M3.14 |')]),
        covered('mobileTouch', 'mobile: touch Cast (hold) / Swap reach every spell (emulator, 0.46 run)', False,
                kind='baseline', refs=[REF('docs/audits/0.46/runtime/wp16-housing.md', 'Cast (90 px) and Swap (70 px) touch buttons were present.')]),
        clause('mobileDevice', 'mobile: a physical phone run', 'gated', False, gate='physical device (H04)'),
    ]
    if issued:
        cs.append(covered('watch', 'Watch abilities issued only', False, tests=WATCH))
    return cs, expect_numbers


def research_clauses(rec, f, ctx):
    target = rec['target_id']
    ok = f.get('cat.present') and f.get('cat.unlocksItemOk') and f.get('tome')
    bench = bench_for(ctx['bench'], ('A-BENCH-2',), [ctx['catalogue'][target]['name']], table_only=True)
    cs = []
    if not ok:
        cs.append(clause('target', 'research project unlocks its tome', 'missing', True, ob=OB_JOURNEY))
    cs.append(covered('settlement', 'one knowledge entitlement + the first physical tome, atomic receipt, no duplicate first grant', True,
                      tests=[T('Research047F.spec.luau', 'offline completion settles each unlock kind once under one receipt; lore is granted'),
                             T(ACC, 'each unlocks exactly its own tome through exactly one research project')] + NO_DUP_STUDY,
                      bench=bench))
    cs.append(covered('replacement', 'known replacement uses the normal tier-priced route', True,
                      tests=[T(ACC, 'after learning, each lost tome is replaced at the normal tier price (never free)'),
                             T('TomeLearning047.spec.luau', 'after studying, knowledge is permanent and the normal replacement price applies')]))
    cs.append(covered('custody', 'ordinary tomes keep the inherited custody and equip restrictions', True,
                      tests=[T('TomeLearning047.spec.luau', 'a tome carried on an expedition is never studyable (only the stash is secured)'),
                             T('TomeLearning047.spec.luau', 'free-kit, loot-exclusive, locked and already-known tomes are refused with a reason')]))
    if f.get('public'):
        cs.append(covered('study', 'eligible public study: fee and proof', False, bench=bench,
                          tests=[T('Schools047.spec.luau', 'teaches exactly the Research spells, at 1.25x gold and 1.5x time of home research'),
                                 T('Schools047.spec.luau', 'gates by school knowledge, lesson level 10/35/60 and extraction proof'),
                                 T(ACC, 'tier 1-2 projects are studied at the public Archive once eligible; tier 3-4 only at home (FA-0.47-10)')]))
    else:
        cs.append(covered('study', 'eligible public study: fee and proof (tier 3-4: home Arcane Library, FA-0.47-10 / FA-0.47-11)', False,
                          kind='superseded', refs=[REF(DECISIONS, '## FA-0.47-10')],
                          tests=[T('Schools047.spec.luau', 'Regression | FA-0.47-10 (OB-F-42): the public Archive teaches tiers 1-2 only; tier 3-4 is home research'),
                                 T('Research047F.spec.luau', 'Regression | FA-0.47-11: no home Arcane Library = refused, nothing taken; with it the project starts')]))
    cs += [
        covered('reconnect', 'reconnect before / after commit (a refused claim is retried, an applied one is not)', False,
                tests=[T('Research047F.spec.luau', 'a missing effect (refused claim) is retried; an applied one is not')]),
        covered('useTome', 'claim and use the tome', False,
                tests=[T('TomeLearning047.spec.luau', 'a secured, unbound ordinary tome in the stash can be studied')]),
        covered('loseRecover', 'lose and recover knowledge / replacement', False, tests=RECOVERY),
        covered('ascension', 'Ascension keeps knowledge', False,
                tests=[T(ACC, 'Ascension keeps every learned spell and finished research; physical tomes leave with the stash')]),
    ]
    return cs


def craft_core(f, rec, ctx, specific_purpose):
    """Legs shared by CRAFT.Use and SP.Craft (steps of both families)."""
    cs = []
    pending = f.get('cat.pendingInputs') or ''
    if pending:
        cs.append(clause('inputs', 'exact inputs via lawful sources', 'missing', False, ob=OB_INPUT, detail=pending))
    else:
        cs.append(covered('inputs', 'exact inputs via lawful sources', False, tests=INPUTS))
    station = covered('station', 'craft at the legitimate station (home facility FA-0.47-11 / Tavern workbench / Community Hall)',
                      False, tests=HOME_STATION + CRAFT_SERVICE)
    cs += [station,
           covered('insufficient', 'insufficient funds / items: refused, nothing taken', False, tests=CRAFT_MISSING),
           covered('duplicate', 'duplicate request / replayed claim', False, tests=CRAFT_DUP),
           covered('fullInventory', 'full inventory', False, tests=CRAFT_FULL),
           covered('cancelReconnect', 'cancel / reconnect: a paid job is never lost (finishes in real time, claimed once; no cancel path exists)',
                   False, tests=[T('Recipes047F.spec.luau', 'a timed job pays at start, claims once (no duplicate on retry), and overflows to the inbox')]),
           covered('saleLoop', 'no sale / salvage loop', False, tests=SALE_LOOP)]
    return cs


def recipe_clauses(rec, f, ctx):
    if f.get('cat.blocked'):
        return [clause('blocked', 'fishing bait recipe never built (founder FA-0.47-09)', 'blocked', True, ob=OB_FISHING,
                       tests=[T('Catalogue047F.spec.luau', 'FA-0.47-09: no fishing record has a template, recipe, research, node or substitute')])]
    if not f.get('cat.present') or not f.get('cat.outputTemplate'):
        return [clause('target', 'recipe and output template exist', 'missing', True, ob=OB_COMPARE)]
    use = f.get('use') or ''
    legacy = ctx['catF'][rec['target_id']]['bind'].get('origin') == 'legacy'
    bench = bench_for(ctx['bench'], ('F-BENCH-',), [rec['target_id']])
    if legacy:
        cls = use.split(':')[0] if use.split(':')[0] in ('Tool', 'Wand', 'Trinket', 'Armor') else use
        purpose = covered('purpose', 'the output serves its stated purpose', True, detail='inherited 0.46 recipe',
                          tests=LEGACY_TESTS + USE.get(cls if cls in USE else use, []), bench=bench,
                          refs=LEGACY_USE.get(cls, []) or None)
    elif use in USE:
        purpose = covered('purpose', 'the output serves its stated purpose', True, detail=use, tests=USE[use], bench=bench)
    else:
        purpose = clause('purpose', 'the output serves its stated purpose', 'missing', True, ob=OB_COMPARE, detail=use)
    cs = [purpose]
    if rec['target_id'].startswith('SP.Recipe.'):
        cs.append(covered('inscription', 'deterministic tome: same spell, no added power; first / known fees', True, tests=INSCRIPTION))
    cs += craft_core(f, rec, ctx, purpose)
    cs.append(clause('compare', 'compare the nearest substitute and cost / time (measured)', 'missing', False, ob=OB_COMPARE))
    return cs


def inscription_clauses(rec, f, ctx):
    if not f.get('cat.present') or not f.get('cat.spell'):
        return [clause('target', 'inscription recipe exists', 'missing', True, ob=OB_COMPARE)]
    cs = [
        covered('fees', 'first and replacement fees correctly authorized', True, tests=INSCRIPTION),
        covered('onePerReceipt', 'only one physical output per successful receipt', True,
                tests=[T(ACC, 'each of the 21 inscriptions: first-learning fee, one tome per receipt, then the known fee')] + CRAFT_DUP),
        covered('noForcedUnlock', 'no forced paid unlock (research and loot stay the routes)', True,
                tests=ROUTES + [T('TomeLearning047.spec.luau', 'every Research spell keeps its research recipe AND has a lootable tome (pool ResearchTome)')]),
        covered('noSaleLoop', 'no sale loop', True, tests=SALE_LOOP),
        covered('noExtraPower', 'no extra permanent power (the same spell; learning is once)', True,
                tests=NO_DUP_STUDY[:1] + INSCRIPTION[:1]),
        covered('learnOnce', 'learn once, then craft the replacement at the known quote', False,
                tests=NO_DUP_STUDY[:1] + INSCRIPTION[2:]),
        covered('transfer', 'transfer: a tome trades and sells like any ordinary item', False,
                tests=[T('TomeLearning047.spec.luau', 'a looted duplicate keeps a real economic value (tomes sell and trade like any item)')]),
        covered('crossTier', 'cross-tier equip: owned but not deployed above the region tier', False, tests=ADMISSION[:1]),
    ]
    cs += [c for c in craft_core(f, rec, ctx, None) if c['key'] in ('inputs', 'insufficient', 'fullInventory', 'duplicate')]
    return cs


def quest_clauses(rec, f, ctx):
    if not f.get('cat.present') or not f.get('cat.catalogQuest') or not f.get('cat.consumer'):
        return [clause('target', 'quest craft binding resolves', 'missing', True, ob=OB_JOURNEY)]
    return [
        covered('custody', 'the stated quest output: exact quantity, quest-bound custody, never a saleable / generic item', True, tests=QUEST_CRAFT),
        covered('anchors', 'deliver to the required anchors; deny wrong quest / repeated receipt', False, tests=QUEST_CRAFT[:1] + QUEST_FACT),
        covered('ids', 'canonical station / item ids and migration', False,
                tests=[T('AuthoredQuestEvidence.spec.luau', 'loads every authored quest with its exact evidence requirements')]),
    ]


def hazard_clauses(rec, f, ctx):
    ok = all(f.get(k) for k in ('cat.present', 'cat.linked', 'cat.siteBuilt', 'cat.eventLive', 'cat.counterWorks'))
    if not ok:
        return [clause('target', 'hazard contract linked to its event, site and counter', 'missing', True, ob=OB_JOURNEY)]
    bench = bench_for(ctx['bench'], ('E-BENCH-',), [rec['target_id']])
    return [
        covered('bounded', 'bounded natural-only effect', True, tests=HAZ_BOUND + HAZ_NATURAL, bench=bench),
        covered('noConsumable', 'no required consumable: walking out / waiting always works', True, tests=HAZ_EXIT),
        covered('denial', 'correct denial outside the event', True, tests=HAZ_DENIAL),
        covered('event', 'spawn the actual event: warning and natural tag', False, tests=HAZ_PHASE, bench=bench),
        covered('recipe', 'exercise the counter recipe benefit', False, tests=HAZ_RECIPE),
        covered('playerHazards', 'player-generated hazards do not qualify', False, tests=HAZ_NATURAL[:1]),
    ]


def station_clauses(rec, f, ctx):
    if f.get('cat.blocked') and not f.get('cat.config') and not f.get('cat.siteStands'):
        return [clause('blocked', 'public station removed by founder FA-0.47-11 (house ownership unlocks crafting / research)',
                       'blocked', True, ob=OB_PUBLIC, tests=STATION)]
    return [clause('target', 'public station blocked but a runtime record exists', 'missing', True, ob=OB_PUBLIC)]


def status_of(clauses, resolved):
    kinds = {c['kind'] for c in clauses}
    if 'blocked' in kinds:
        return 'ACCEPTED_BLOCKED'
    if not resolved:
        return 'GAP'
    if 'missing' in kinds:
        return 'PARTIAL' if kinds & COVERED else 'GAP'
    if 'gated' in kinds:
        return 'GATED'
    if any(c['kind'] == 'runtime' and c['specific'] for c in clauses):
        return 'RUNTIME_VERIFIED'
    return 'AUTOMATED_COVERED'


def resolved_of(fam, f):
    if fam == 'journey':
        return bool(f.get('present'))
    if fam == 'spell':
        return bool(f.get('present'))
    if fam in ('station',):
        return True  # blocked records resolve to their proof of absence
    if fam == 'recipe' and f.get('cat.blocked'):
        return True
    return bool(f.get('cat.present'))


# ===== citation checks (the spec re-checks the same) =====
IT = re.compile(r'\bit\(\s*"([^"]*)"')


def spec_names(repo):
    out = {}
    for path in (repo / 'tests').glob('*.spec.luau'):
        out[path.name] = set(IT.findall(path.read_text(encoding='utf-8')))
    return out


def obligations(repo):
    out = {}
    for line in (repo / OBLIGATIONS).read_text(encoding='utf-8').split('\n'):
        m = re.match(r'^\| (OB-[A-Z]-\d+[a-z]?) \|', line)
        if m:
            cells = [c.strip() for c in line.split('|')]
            out[m.group(1)] = cells[6] if len(cells) > 6 else ''
    return out


def check(rows, repo):
    names, obs = spec_names(repo), obligations(repo)
    errors = []
    for row in rows:
        for c in row['clauses']:
            for t in c.get('tests', []):
                if t['name'] not in names.get(t['spec'], set()):
                    errors.append(f'{row["id"]} {c["key"]}: no test "{t["name"]}" in tests/{t["spec"]}')
            for r in c.get('refs', []):
                path = repo / r['file']
                if not path.exists() or r['term'] not in path.read_text(encoding='utf-8'):
                    errors.append(f'{row["id"]} {c["key"]}: {r["file"]} does not contain "{r["term"]}"')
            if c['kind'] in ('missing', 'blocked') and c.get('ob') not in obs:
                errors.append(f'{row["id"]} {c["key"]}: OB row {c.get("ob")} is not in {OBLIGATIONS}')
    return errors


# ===== the report =====
FAMILY_TITLES = OrderedDict([
    ('journey', 'SP04 school journeys (`SP04.<School>.T<n>`)'),
    ('spell', 'SP04 per-spell records (`SP04.Spell.*`)'),
    ('research', 'School research projects (`SP.Research.Test.*`)'),
    ('inscription', 'First-known tome inscriptions (`SP.Craft.FirstKnown.*`)'),
    ('station', 'Public stations (`SP.Station.Test.*`)'),
    ('recipe', 'Recipe use (`CRAFT.Use.*`)'),
    ('questCraft', 'Quest crafts (`CRAFT.Quest.*`)'),
    ('hazard', 'Hazard recipes (`CRAFT.Hazard.*`)'),
])


def cite(c):
    parts = []
    for t in c.get('tests', [])[:2]:
        parts.append(f'`{t["spec"].replace(".spec.luau", "")}` "{t["name"]}"')
    more = len(c.get('tests', [])) - 2
    if more > 0:
        parts.append(f'+{more}')
    for b in c.get('bench', [])[:2]:
        parts.append(f'`{b["file"]}:{b["line"]}`')
    for r in c.get('refs', [])[:1]:
        parts.append(f'`{r["file"]}` {r["term"].strip("| ")}')
    return '; '.join(parts)


# The parent's Studio checklist (OB-H-100 / 101 / 102): a minimal representative
# set, one journey per school, every region (H x2, S x2, M x2, A x2 incl. the
# measurement passes) and every playstyle (legal Ghost PvE, criminal Red,
# Watch, crafting / housing, hazard / exploration, support). A run is recorded
# in docs/audits/0.47/runtime/H-BENCH-*.md naming the record ids it ran; the
# generator then cites that line (the `timings` / `numbers` clause turns runtime).
CHECKLIST = [
    ('S1', 'SP04.Fire.T1', 'legal Ghost PvE, fresh account, no premium; mobile emulator leg',
     'Fresh mock save (no StudioStartingLevel). Buy Ember Spray and Cinder Guard at the Tavern (Fireball is the kit spell); '
     'record the starting build (two slots). Map1 run as a Ghost: cast Fireball / Ember '
     'Spray on a lawful PvE target near the journey site, extract (8 s Waygate). Second run: die, reclaim the free Starter Kit. '
     'Repeat the cast leg in the Device Simulator (touch Cast hold for Ember Spray, Swap). Record time to first extraction and gold spent.'),
    ('S2', 'SP04.Frost.T2', 'criminal Red + public study',
     '`StudioStartingLevel = 10`; RequestSchoolStarter Frost; extract once from Silverport (proof tier 2); RequestStudy Rime Disk '
     'at the Tavern School Archive (1.25x gold / 1.5x time; fast-forward with `DebugTimeOffset`), collect once (second collect gives '
     'nothing), study the tome. Silverport run: break in (crime consent, Red), use Rime Disk / Frost Nova on a guard, extract. Record costs and timings.'),
    ('S3', 'SP04.Storm.T3', 'Watch (police) + home research',
     '`StudioStartingLevel = 35`, house tier 3 with an Arcane Library: research Forked Javelin at home (refused at the public '
     'Archive, FA-0.47-10). Moonspire run with `StudioRole = Police`: Chain Lightning / Forked Javelin on a Red NPC target; a Ghost '
     'player target is never hit (protected). Extract. Record timings.'),
    ('S4', 'SP04.Arcane.T4', 'loot route + admission + single-use extraction',
     '`StudioStartingLevel = 60`; deploy to the Astral Dominion with tier-4 gear (a tier-4 tome is refused below its region tier, '
     'A03). Search scholarly containers for a ResearchTome drop (or study a looted tome after extraction), use Astral Fracture '
     'on a PvE target, extract with Recall Sigil (single use, consumed once). Record timings.'),
    ('S5', 'SP04.Shadow.T2', 'stealth criminal + first-known inscription',
     'House with Wand Workshop at facility tier 2: craft `SP.Recipe.DuskNeedle` (first-learning fee 700 with Shadow Bolt known, '
     'lesson level and tier-2 proof), claim once (replay gives nothing), study it, craft again at the known fee 60. Silverport run: '
     'Mist Veil + Dusk Needle on a marked target as Red, extract. Closes the Studio leg of `SP.Craft.FirstKnown.DuskNeedle` too.'),
    ('S6', 'SP04.Earth.T3', 'exploration + natural hazard + crafted counter',
     '`StudioStartingLevel = 35`; craft `GDE.Recipe.003` (Warmth Elixir) at the home Cauldron; Moonspire run: `DebugHazard` '
     '`SP.Hazard.cold` at GDE.Site.M.D03.1 as Red: the ward cuts the tick, a Ghost takes nothing, the effect caps at its max '
     'exposure; leave the patch (no consumable needed). Use Living Bastion / Boulder Roll on a PvE target, extract. Mastery trial progress in M.'),
    ('S7', 'SP04.Light.T4', 'support / healer solo + Ascension preview',
     '`StudioStartingLevel = 60`; Astral run: Dawn Circle and Restoring Thread on self (no overheal), Daybreak on a PvE target, '
     'extract. AscensionService dry-run preview only (mock profile; never a real reset): learned spells and finished research are kept.'),
    ('M1', 'OB-H-101', 'measurement', 'A-BENCH style, through the real remotes: measure each OB-H-101 spell\'s unmatched number '
     '(listed in the gap list) and record met / deviation ([DEFAULT] for the founder) in an H-BENCH line naming the `SP04.Spell.*` id.'),
    ('M2', 'OB-H-102', 'measurement (solo PvE leg)', 'For each school, the bible early four-slot example vs the same PvE target at '
     'the same gear score: time to kill, damage taken, mana used. The duel leg waits for the 0.6 multi-client gate.'),
]


def report(rows, chapters):
    L = []
    w = L.append
    total = Counter(r['status'] for r in rows)
    w('# 0.47 H05 acceptance crosswalk: the 484 SP and crafting acceptance tests')
    w('')
    w('Generated by `tools/audit/h047_acceptance.py` (hooked into `tools/audit/regen047.py`); never edit by hand. '
      'Fixture `tests/fixtures/Acceptance047H.json`; `tests/Acceptance047H.spec.luau` recomputes every row\'s runtime facts, '
      're-checks every citation and the status rules, and holds the family clause tests this crosswalk cites.')
    w('')
    w('**Source:** bible `Chapters/0.47H_Remaining_Content_and_Integration/Data/SP_and_Crafting_Acceptance_Tests.json` '
      '(484 records, all `NOT_EXECUTED` in the bible). No blanket PASS: a record is never covered by its name; every clause '
      'cites the test that asserts it (the name must exist in its spec), a bench line that names the target, or an accepted '
      '0.46 register row reused unchanged (H05).')
    w('')
    w('## How a row is decided')
    w('')
    w('- **Runtime target:** the record\'s target is resolved against the real config by `tests/lib/Acceptance047H.luau` '
      '(it reuses the E / F catalogue libraries, so the crosswalk and the catalogue audits cannot disagree).')
    w('- **Clauses:** the record\'s expected clause(s) are *specific*; the legs its steps name are *family legs*. Each clause is '
      '`test`, `runtime` (a `docs/audits/0.47/runtime/*-BENCH-*` line naming the target; sections headed "Not run / covered / '
      'exercised" and FA-0.47-11 superseded sections never count), `baseline` (accepted 0.46 evidence), `superseded` (a founder '
      'decision or the bible\'s own source policy replaces it), `gated`, `missing` (an OBLIGATIONS row) or `blocked`.')
    w('- **Status:** `ACCEPTED_BLOCKED` (a blocked clause) > `GAP` (target unresolved / nothing covered) > `PARTIAL` (a missing '
      'clause, named) > `GATED` (only gated clauses left) > `RUNTIME_VERIFIED` (all covered and a bench line proves a specific '
      'clause) > `AUTOMATED_COVERED`. **Specific** applies the same rule to the specific clauses only, so an open family leg never '
      'hides what is proven, and a proven family leg never inflates a record.')
    w('')
    w('## Summary')
    w('')
    w('| Chapter | Family | Records | ' + ' | '.join(STATUSES) + ' |')
    w('|---|---|---|' + '---|' * len(STATUSES))
    for fam, title in FAMILY_TITLES.items():
        fr = [r for r in rows if r['family'] == fam]
        c = Counter(r['status'] for r in fr)
        w(f'| {chapters[fam]} | {title} | {len(fr)} | ' + ' | '.join(str(c.get(s, 0)) for s in STATUSES) + ' |')
    w(f'| | **Total** | **{len(rows)}** | ' + ' | '.join(f'**{total.get(s, 0)}**' for s in STATUSES) + ' |')
    w('')
    w('Record-specific clauses only (`specific`):')
    w('')
    w('| Family | ' + ' | '.join(STATUSES) + ' |')
    w('|---|' + '---|' * len(STATUSES))
    for fam, title in FAMILY_TITLES.items():
        c = Counter(r['specific'] for r in rows if r['family'] == fam)
        w(f'| {fam} | ' + ' | '.join(str(c.get(s, 0)) for s in STATUSES) + ' |')
    w('')
    w('## Family clauses and their evidence')
    w('')
    for fam, title in FAMILY_TITLES.items():
        fr = [r for r in rows if r['family'] == fam]
        w(f'### {title}')
        w('')
        w('| Clause | Specific | Kinds (records) | Evidence (first record of each kind) |')
        w('|---|---|---|---|')
        seen = OrderedDict()
        for r in fr:
            for c in r['clauses']:
                e = seen.setdefault(c['key'], {'text': c['text'], 'specific': c['specific'],
                                               'kinds': Counter(), 'cite': OrderedDict()})
                e['kinds'][c['kind']] += 1
                if c['kind'] not in e['cite']:
                    e['cite'][c['kind']] = cite(c) if c['kind'] not in ('missing', 'blocked', 'gated') else (
                        c.get('ob') or c.get('gate'))
        for key, e in seen.items():
            kinds = ', '.join(f'{k} {n}' for k, n in sorted(e['kinds'].items()))
            ev = ' / '.join(f'**{k}:** {v}' for k, v in e['cite'].items())
            w(f'| `{key}` {e["text"]} | {"yes" if e["specific"] else "leg"} | {kinds} | {ev} |')
        w('')
    w('## Gap list (every PARTIAL / GAP record, by obligation)')
    w('')
    by_ob = OrderedDict()
    for r in rows:
        for c in r['clauses']:
            if c['kind'] == 'missing':
                by_ob.setdefault(c['ob'], []).append((r, c))
    for ob, items in sorted(by_ob.items()):
        keys = Counter(c['key'] for _, c in items)
        w(f'- **{ob}** ({len(items)} clauses, {len({r["id"] for r, _ in items})} records; clauses: '
          + ', '.join(f'`{k}` {n}' for k, n in keys.items()) + ')')
        if ob == OB_NUMBERS:
            for r, c in items:
                w(f'  - `{r["id"]}`: unmatched {c["unmatched"]} (runtime numbers {r["runtime"]["numbers"]})')
        elif len(items) <= 12:
            w('  - ' + ', '.join(f'`{r["id"]}`' + (f' ({c["detail"]})' if c.get('detail') else '') for r, c in items))
    w('')
    w('## Studio checklist for the parent (representative journeys)')
    w('')
    w('One journey per school covers every region and playstyle (H05 benchmark exit: real Studio integrated journeys across all '
      'schools / regions / playstyles). Record each run in `docs/audits/0.47/runtime/H-BENCH-*.md` naming the record id; re-running '
      'the generator then cites it. Journeys not run stay `PARTIAL` (OB-H-100) unless the founder accepts the representative set.')
    w('')
    w('| # | Record | Region / site | Playstyle | Steps |')
    w('|---|---|---|---|---|')
    by_id = {r['id']: r for r in rows}
    for key, rid, style, steps in CHECKLIST:
        r = by_id.get(rid)
        where = f'{r["runtime"]["region"]} / `{r["runtime"]["site"]}`' if r else ''
        w(f'| {key} | `{rid}` | {where} | {style} | {steps} |')
    w('')
    gated = Counter(c['gate'] for r in rows for c in r['clauses'] if c['kind'] == 'gated')
    w('Gated legs (not claimed complete): ' + '; '.join(f'{g} ({n} records)' for g, n in gated.items()) + '.')
    w('')
    w('## All rows')
    w('')
    w('| Record | Target | Runtime | Status | Specific | Open clauses |')
    w('|---|---|---|---|---|---|')
    for r in rows:
        open_ = [f'{c["key"]} ({c.get("ob") or c.get("gate")})' for c in r['clauses'] if c['kind'] in ('missing', 'gated', 'blocked')]
        rt = 'resolved' if r['resolved'] else 'UNRESOLVED'
        runtime_lines = sorted({f'{b["file"].split("_")[0]}:{b["line"]}' for c in r['clauses'] for b in c.get('bench', [])})
        if runtime_lines:
            rt += ' · ' + ', '.join(runtime_lines)
        w(f'| `{r["id"]}` | `{r["target"]}` | {rt} | {r["status"]} | {r["specific"]} | {"; ".join(open_)} |')
    w('')
    return '\n'.join(L) + '\n'


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--bible', required=True)
    ap.add_argument('--lune', required=True)
    ap.add_argument('--repo', default='.')
    ap.add_argument('--dump', help='write the raw facts here and stop (debugging)')
    args = ap.parse_args()
    repo = Path(args.repo).resolve()
    records = load_json(Path(args.bible) / H)
    if len(records) != 484:
        raise SystemExit(f'expected 484 records, found {len(records)}')
    reqs = requests(args.bible, repo, records)
    facts = run_lune(args.lune, repo, reqs)
    if args.dump:
        Path(args.dump).write_text(json.dumps({'records': records, 'requests': reqs, 'facts': facts}, indent=1),
                                   encoding='utf-8')
        print(f'dumped {len(facts)} rows')
        return 0
    ctx = {
        'catalogue': {s['id']: s for s in load_json(Path(args.bible) / A / 'Spell_Catalogue_128.json')},
        'catF': {r['id']: r for r in load_json(repo / 'tests/fixtures/Catalogue047F.json')['rows'] if r['family'] == 'recipe'},
        'bench': bench_lines(repo),
    }
    chapters = {}
    rows = []
    for rec, req in zip(records, reqs):
        fam, f = req['family'], facts[rec['id']]
        chapters.setdefault(fam, rec['chapter'])
        expect_numbers = []
        if fam == 'journey':
            cs = journey_clauses(rec, f, ctx)
        elif fam == 'spell':
            cs, expect_numbers = spell_clauses(rec, f, ctx)
        elif fam == 'research':
            cs = research_clauses(rec, f, ctx)
        elif fam == 'inscription':
            cs = inscription_clauses(rec, f, ctx)
        elif fam == 'recipe':
            cs = recipe_clauses(rec, f, ctx)
        elif fam == 'questCraft':
            cs = quest_clauses(rec, f, ctx)
        elif fam == 'hazard':
            cs = hazard_clauses(rec, f, ctx)
        else:
            cs = station_clauses(rec, f, ctx)
        resolved = resolved_of(fam, f)
        row = OrderedDict([
            ('id', rec['id']), ('chapter', rec['chapter']), ('family', fam), ('target', rec['target_id']),
            ('bind', req['bind']), ('runtime', f), ('resolved', resolved), ('clauses', cs),
        ])
        if fam == 'spell':
            row['expectNumbers'] = expect_numbers
        row['status'] = status_of(cs, resolved)
        row['specific'] = status_of([c for c in cs if c['specific']], resolved)
        row['runtimeSpecific'] = any(c['kind'] == 'runtime' and c['specific'] for c in cs)
        rows.append(row)
    errors = check(rows, repo)
    if errors:
        print('\n'.join(errors[:60]))
        print(f'{len(errors)} citation error(s): fix the citation or register the gap')
        return 1
    fixture = OrderedDict([
        ('version', 1),
        ('generatedBy', 'tools/audit/h047_acceptance.py'),
        ('counts', OrderedDict((s, sum(1 for r in rows if r['status'] == s)) for s in STATUSES)),
        ('rows', rows),
    ])
    (repo / FIXTURE).write_text(json.dumps(fixture, indent=1, ensure_ascii=False) + '\n', encoding='utf-8',
                              newline='\n')
    (repo / REPORT).parent.mkdir(parents=True, exist_ok=True)
    (repo / REPORT).write_text(report(rows, chapters), encoding='utf-8', newline='\n')
    print('h047 acceptance: ' + ', '.join(f'{s} {n}' for s, n in fixture['counts'].items()))
    return 0


if __name__ == '__main__':
    sys.exit(main())
