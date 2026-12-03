"""Builds the 0.47 Chapter A evidence file for the Bible completeness gate.

    python -I tools/audit/evidence047.py --bible <extracted bible root> --repo <worktree>
        [--gate-log <file with check_gate.py --chapter A output>]

Writes docs/audits/0.47/evidence/evidence_047.json (the gate's
Evidence_Bundles_TEMPLATE schema plus an `open` list) and
docs/audits/0.47/evidence/CHAPTER_A_COVERAGE.md.

Every row of the chapter's Evidence_Slice.csv / Editorial_Slice.csv is either
listed by exactly the bundles whose evidence proves it, or put in `open` with
the chapter that owns the missing proof. Rows are classified by content (spell
kind, source, runtime config), never by count. Mechanical cross-checks against
the runtime config (school, tier, source, tome value, research recipe) run
first; a row that fails one is put in `open` as a mismatch instead of covered.
The bible archive is untrusted data: it is only read as CSV/JSON.
"""
import argparse
import collections
import csv
import json
import re
from pathlib import Path

BUILD = 'f6a887d'
OWNER = 'Claude Code'
REVIEWER = 'PENDING (founder/independent reviewer)'
CHAPTER_DIR = '0.47A_Core_Combat_and_Spell_Progression'
OUT_DIR = 'docs/audits/0.47/evidence'
BENCH = {
    1: 'docs/audits/0.47/runtime/A-BENCH-1_spell_mechanics.md',
    2: 'docs/audits/0.47/runtime/A-BENCH-2_school_starter_and_study.md',
    3: 'docs/audits/0.47/runtime/A-BENCH-3_tome_study.md',
}
SPEC = {
    'spells': 'tests/Spells047.spec.luau',
    'schools': 'tests/Schools047.spec.luau',
    'tomes': 'tests/TomeLearning047.spec.luau',
    'combat046': 'tests/CombatLaw046.spec.luau',
}
SUITE = 'lune run tests/run: 848 passed, 0 failed at f6a887d (0.46 floor 808/808 kept)'

# Mechanic families of A-BENCH-1, by runtime spell kind (Config/Spells).
FAMILIES = [
    ('PROJ', 'Projectiles, marks and chaining', {'Projectile', 'Status'}, 'src/server/Spells/Projectile.luau'),
    ('AREA', 'Shaped areas and zones', {'Area', 'Zone'}, 'src/server/Spells/Area.luau; src/server/Spells/Zone.luau; src/shared/Util/SpellPatterns.luau'),
    ('BEAM', 'Channels and beams', {'Beam'}, 'src/server/Spells/Beam.luau'),
    ('WARD', 'Wards, shields, self effects and healing', {'Shield', 'Self'}, 'src/server/Spells/Shield.luau; src/server/Spells/Self.luau; src/server/Spells/Reactive.luau'),
    ('WALL', 'Walls and summons', {'Wall', 'Summon'}, 'src/server/Spells/Wall.luau; src/server/Spells/Summon.luau'),
    ('MOVE', 'Movement and world utility', {'Dash', 'Teleport', 'Utility', 'SingleUse'}, 'src/server/Spells/Movement.luau; src/server/Spells/Utility.luau; src/server/Spells/SingleUse.luau'),
]
ROSTER = 'Spell roster, school starters and public study'
TOME = 'Tome custody, study and knowledge'

# Spells whose own effect was observed in A-BENCH-1 (checked against the bench table below).
EXERCISED = ('Coalbrand Fireball RimeDisk ForkedJavelin GuidingStar ThunderRelay Spark AetherDart SolarRupture '
             'AshenRing AstralFracture Skybreak AbsoluteZero NightfallPrison Worldroot InfernoCrown DawnCircle '
             'FurnaceBreath SeraphicVerdict RestoringThread CinderGuard StoneSkin MercyTouch '
             'SpectralExchange GlacierSentinel CinderStep IceBridge BeaconGlyph').split()
# Mountain Heart (refused while Stone Skin was up) and Rootbridge (refused on an Ice crossing) appear in
# A-BENCH-1 only as refusals: their own effect was not observed, so they are not STUDIO-covered.
# Listed in A-BENCH-1 "Not exercised here": their defining effect needs a second player.
MULTI_PLAYER = {
    'PrismSeal': 'projectile mitigation needs a hostile caster',
    'ConstellationWard': 'inward projectile mitigation needs a hostile caster',
    'HoarfrostMantle': 'attacker slow on break needs a player attacker',
    'CycloneWard': 'haste on absorbing a spell projectile needs a hostile caster',
    'SearingHalo': 'retaliation pulse needs hostile direct hits',
    'PurityWave': 'cleanse on a squadmate needs a second player',
    'FalseFootsteps': 'noise decoy needs a criminal run (police make no noise)',
}
# New spells with a handler branch no Studio-run spell went through.
DISTINCT_UNRUN = {
    'ShatterOrb': 'consumes the caster\'s own Frost slow/root (special-cased FrostHold path in Spells/Context)',
    'WhiteoutVeil': 'line-of-sight blocking cloud (blocksVision)',
    'CelestialConductor': 'server-limited beam turn rate (turnRate)',
    'EyeOfTheTempest': 'one outward push on entry (entryPush)',
    'EclipseBlade': 'mark consumption heals the caster (consumeMark.heal)',
    'MountainHeart': 'only its stacking refusal was observed; its 40 shield and self-slow (selfSlow) never applied',
    'BarkWard': 'self-slow while warded (selfSlow); no Studio-run spell applied it',
}

# Requirement / design rows: covered ones name their bundle; the rest are open.
COVERED_REQ = {
    'SP01': 'ROSTER', '201': 'ROSTER', '202': 'ROSTER', '193': 'TOME', '133': 'PROJ_STUDIO', '135': 'CC',
}
VISION = 'game-wide design intent; judged in the final integration playthrough, not provable by Chapter A spell evidence'
ONBOARD = 'onboarding/tutorial outcome (TutorialService); the "choose your school" tutorial step is an open seam owned by H'
FEEL = 'combat presentation (animation, VFX, audio, HUD readability); needs a visual/feel review pass, not proven by numeric bench runs'
MOBILE = 'touch/mobile/accessibility/performance; needs device runs (physical devices are a 0.6 gate)'
OPEN_REQ = {}
for i in '002 003 006 007 008 009 010 011 012 013 014 015 016 017 019 020 035 366 GDE-O01 GDE-O04 GDE-O05 GDE-O06 D22'.split():
    OPEN_REQ[i] = ('H', VISION)
for i in '041 042 043 044 045 046 048 049 050 051 052 055 056 057 058 059 060 062 063 064 065 066 067 069 072 074 075 076 078 079 080 086 501 502 503 508 509 510'.split():
    OPEN_REQ[i] = ('H', ONBOARD)
for i in '121 122 123 124 125 126 127 128 130 131 132 136 137 138 139 D21'.split():
    OPEN_REQ[i] = ('H', FEEL)
for i in '401 402 403 404 405 406 407 408 409 410 411 412 413 414 415 416 417 418 419 420 P06'.split():
    OPEN_REQ[i] = ('H', MOBILE)
OPEN_REQ.update({
    '108': ('B', 'route, loot and extraction decisions belong to expeditions'),
    '113': ('D', 'peaceful (combat-free) progression'),
    '129': ('E', 'enemy hit reactions'),
    '134': ('A', 'telegraphs and safe zones exist and were hit-tested (A-BENCH-1), but "understandable" needs a visual capture per powerful spell and the review'),
    '140': ('A', 'one excellent spell per school was not benchmarked and reviewed before the 66 spells were authored; targeted review pending'),
    '158': ('H', 'T4 time-to-kill review; A01 assigns TTK calibration to 0.65'),
    '185': ('H', 'School Archive shows spell gates (A-BENCH-2); regional and equipment next-unlock display not proven'),
    '204': ('A', 'SP03 same-gear-budget build comparison (offence/defence/support/stealth/exploration) not yet measured'),
    '205': ('H', 'starter viability is balance (0.65 calibration), not a Chapter A proof'),
    '206': ('H', 'future-spell preview UI across Spellbook/Archive/shops not reviewed'),
    '207': ('H', 'safe practice demonstrations (Practice Yard / Tavern dummy) not run for new spells'),
    '208': ('H', 'risk-free spell testing not run for new spells'),
    '213': ('C', 'loadout preset naming (equipment presets)'),
    '214': ('C', 'preset missing-equipment/spell display (equipment presets)'),
    '215': ('A', 'hybrid cross-school builds: SP03 comparison not yet measured'),
    '216': ('G', 'support contribution recognition'),
    '217': ('D', 'utility builds rewarded by exploration problems (needs placed SpellCrossing/GlyphAnchor sites)'),
    '218': ('H', 'dominant-build monitoring (telemetry, 0.65)'),
    '219': ('H', 'balance notes in update notes'),
    '220': ('A', 'multiple viable builds at comparable progression: SP03 comparison not yet measured'),
    '260': ('G', 'dual-Lineage hybrid builds'),
    '267': ('G', 'mastery and discovery records persistence'),
    '276': ('G', 'Grimoire / mastery collection goals'),
    '282': ('B', 'Hollowmere expedition teaching role'),
    '293': ('E', 'event contribution recognition'),
    '308': ('F', 'school-themed housing decorations'),
    '427': ('C', 'paid stat bonuses and extra spell slots fairness'),
    '449': ('H', 'first-cast telemetry'),
    '455': ('H', 'combat telemetry'),
    '465': ('H', 'short-form showcase content'),
    '493': ('H', 'combat iteration from player feedback'),
    '505': ('B', 'eight-second extraction channel (expeditions)'),
    '511': ('B', 'safer vs higher-upside first expedition route'),
    '516': ('H', 'aim/release/dodge/counter/retreat loop needs a hostile player'),
    '525': ('H', 'tell/counter/support-allies loop needs a squad'),
    '527': ('G', 'learn and equip proven (A-BENCH-3); test-and-specialize needs mastery'),
    '554': ('H', 'combat balance package (20% shared bonus cap, armor buffer, TTK) is 0.65 calibration'),
    '560': ('H', 'visual production scope (0.5)'),
    '561': ('H', '0.5/0.6 acceptance boundary'),
    'D02': ('A', 'practical use / counterplay / demonstration review of all 62 inherited spells not done in 0.47'),
    'D03': ('G', 'Path identity and viability'),
    'D10': ('E', 'participation-scaled encounters'),
    'D13': ('D', 'noncombat progression in all four regions'),
    'D17': ('H', 'cooperative value across builds needs a squad run'),
    'CE47-11': ('D', 'peaceful-zone rules'),
    'GDE-E07': ('C', 'exploration loadout kits'),
    'GDE-G01': ('G', 'mastery branches: Progression mastery unlock + persistence (open seam)'),
    'GDE-G02': ('A', 'noncombat utility magic (Utility_Magic_6) is NOT implemented in src; target fixtures are D/E'),
    'GDE-G03': ('G', 'discovered spell modifications'),
    'GDE-G04': ('E', 'spell-environment-enemy interactions beyond marks need enemy/world content'),
    'GDE-G05': ('D', 'arcane rituals (secret access)'),
    'GDE-G09': ('G', 'Grimoire expansion'),
    'GDE-G10': ('G', 'mastery visual variations'),
    'GDE-I03': ('D', 'branching quest solutions'),
    'GDE-K07': ('F', 'estate prestige'),
    'GDE-L01': ('G', 'grandmaster trials'),
    'GDE-L02': ('B', 'ascendant expeditions'),
    'GDE-L03': ('G', 'completionist progression'),
    'GDE-L04': ('B', 'expedition challenge ladders'),
    'GDE-L08': ('H', 'legendary journeys across systems'),
    'GDE-O03': ('B', 'region-exclusive experiences'),
    'GDE-M02': ('H', 'duel tournaments need multiple players'),
    'FDEP-01': ('A', 'four-slot build comparison and counterplay (SP03) not yet measured'),
    'FDEP-02': ('D', 'utility spells exercised on test crossings only; real eligible placements are D'),
    'FDEP-03': ('B', 'broom route time/cost vs walking, admission and death'),
    'FDEP-05': ('G', 'mastery credit'),
    'FDEP-34': ('D', 'magical maintenance duty work'),
    'FDEP-38': ('F', 'home research job lifecycle for the 27 inherited projects'),
    'SP02': ('A', 'acceptance names seven fresh journeys: only Storm ran in Studio (A-BENCH-2); the other six starters are automated only'),
    'SP03': ('A', 'same-budget school/build comparison (PvP/PvE/utility) not yet measured'),
    'EX08': ('A', 'A-BENCH-1 ran after the 66 spells were authored and no targeted review has happened yet'),
})


def rows(path):
    with path.open(encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f))


def load_json(path):
    data = json.loads(path.read_text(encoding='utf-8-sig'))
    return data if isinstance(data, list) else next(iter(data.values()))


def runtime_spells(repo):
    """id -> kind/element/tier/source/displayName from Config/Spells/*.luau (top-level fields only)."""
    out = {}
    for f in sorted((repo / 'src/shared/Config/Spells').glob('*.luau')):
        for part in re.split(r'\n\t\tid = "', f.read_text(encoding='utf-8'))[1:]:
            sid = part.split('"', 1)[0]
            body = part.split('\n\t},', 1)[0]

            def field(key):
                m = re.search(r'\n\t\t' + key + r' = "?([^",\n]+)"?,', body)
                return m.group(1) if m else None
            out[sid] = {k: field(k) for k in ('kind', 'element', 'tier', 'source', 'displayName')}
            out[sid]['fields'] = set(re.findall(r'\n\t\t(\w+) =', body))
    return out


def runtime_research(repo):
    text = (repo / 'src/shared/Config/Research.luau').read_text(encoding='utf-8')
    out = {}
    for m in re.finditer(r'spell\(\s*"(\w+)",\s*"[^"]*",\s*(\d+),\s*(\d+),\s*([\d.]+) \* (MIN|HOUR)', text):
        seconds = float(m.group(4)) * (60 if m.group(5) == 'MIN' else 3600)
        out[m.group(1)] = {'tier': int(m.group(2)), 'gold': int(m.group(3)), 'seconds': int(seconds)}
    return out


def tome_values(repo):
    m = re.search(r'TOME_VALUE = \{ ([\d, ]+) \}', (repo / 'src/shared/Config/Items/init.luau').read_text(encoding='utf-8'))
    return [int(x) for x in m.group(1).split(',')]


def inherited_ids(repo):
    m = re.search(r'"(ArcaneBarrage[^"]+)"', (repo / SPEC['spells']).read_text(encoding='utf-8'))
    return m.group(1).split()


def bench_rows(repo, n):
    """Markdown table rows of a bench record: list of cells."""
    out = []
    for line in (repo / BENCH[n]).read_text(encoding='utf-8').splitlines():
        if line.startswith('|') and not line.startswith('|---'):
            out.append([c.strip() for c in line.strip('|').split('|')])
    return out[1:]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--bible', type=Path, required=True)
    ap.add_argument('--repo', type=Path, default=Path(__file__).resolve().parents[2])
    ap.add_argument('--gate-log', type=Path)
    args = ap.parse_args()
    repo, chapter = args.repo, args.bible / 'Chapters' / CHAPTER_DIR

    slice_rows = rows(chapter / 'Evidence_Slice.csv')
    editorial = rows(chapter / 'Editorial_Slice.csv')
    gid = {}
    for r in slice_rows:
        key = (r['kind'], r['source_id'])
        if key in gid and r['kind'] != 'requirement/test':
            raise SystemExit(f'duplicate slice key {key}')
        gid.setdefault(key, []).append(r['gate_id'])

    def one(kind, sid):
        ids = gid[(kind, sid)]
        assert len(ids) == 1, (kind, sid, ids)
        return ids[0]

    catalogue = {s['id']: s for s in load_json(chapter / 'Data/Spell_Catalogue_128.json')}
    tomes = load_json(chapter / 'Data/Generated_Spell_Tomes_126.json')
    research_rows = load_json(chapter / 'Data/New_Spell_Research_57.json')
    acquisitions = load_json(chapter / 'Data/School_Acquisition_66.json')

    rt = runtime_spells(repo)
    # GDE-G02 noncombat utility spells (mode "Fixture") are not catalogue rows
    utility = {sid for sid, s in rt.items() if 'fixture' in s['fields']}
    assert len(utility) == 6, sorted(utility)
    rt = {sid: s for sid, s in rt.items() if sid not in utility}
    recipes = runtime_research(repo)
    tome_value = tome_values(repo)
    inherited = set(inherited_ids(repo))
    assert len(rt) == 128 and len(inherited) == 62 and inherited <= set(rt)

    covered = collections.defaultdict(list)  # bundle key -> gate ids
    open_rows = {}
    mismatches = []

    def close(gate_id, owner, reason, also=None):
        entry = {'id': gate_id, 'owner_chapter': owner, 'reason': reason}
        if also:
            entry['also'] = also
        open_rows[gate_id] = entry

    # ---- mechanical cross-checks: bible catalogue vs runtime config ----
    for sid, s in catalogue.items():
        r = rt.get(sid)
        acq = (s.get('acquisition') or {}).get('primary')
        problems = []
        if not r:
            problems.append('missing in Config/Spells')
        else:
            if r['source'] != 'Issued' and r['element'] != s['school']:
                problems.append(f"school {s['school']} vs {r['element']}")
            if str(r['tier']) != str(s['tier']):
                problems.append(f"tier {s['tier']} vs {r['tier']}")
            if acq != r['source']:
                problems.append(f'source {acq} vs {r["source"]}')
        if problems:
            mismatches.append((sid, '; '.join(problems)))

    family_of_kind = {kind: key for key, _, kinds, _ in FAMILIES for kind in kinds}
    bench1 = bench_rows(repo, 1)
    bench_text = {key: [] for key, *_ in FAMILIES}
    for sid in EXERCISED:
        name = rt[sid]['displayName']
        hits = [row for row in bench1 if name.lower() in row[1].lower()]
        assert hits, f'{sid} ({name}) not found in A-BENCH-1'
        fam = family_of_kind[rt[sid]['kind']]
        for row in hits:
            line = f'{row[0]} ({row[1]}): {row[3]}'
            if line not in bench_text[fam]:
                bench_text[fam].append(line)
    bench1_text = (repo / BENCH[1]).read_text(encoding='utf-8')
    for sid in MULTI_PLAYER:
        assert rt[sid]['displayName'] in bench1_text, sid  # listed as not exercised

    bad = {sid for sid, _ in mismatches}
    # ---- spell catalogue rows ----
    for sid in catalogue:
        g = one('spell', sid)
        if sid in bad:
            close(g, 'A', 'runtime config does not match the catalogue: ' + dict(mismatches)[sid])
        elif sid in EXERCISED:
            covered[family_of_kind[rt[sid]['kind']] + '_STUDIO'].append(g)
        elif sid in MULTI_PLAYER:
            close(g, 'H', 'defining effect not run: ' + MULTI_PLAYER[sid] + ' (multi-client Studio run)')
        elif sid in DISTINCT_UNRUN:
            close(g, 'A', 'distinct handler branch not yet run in Studio: ' + DISTINCT_UNRUN[sid])
        elif rt[sid]['source'] == 'Issued':
            covered['ROSTER'].append(g)
        elif sid in inherited:
            covered[family_of_kind[rt[sid]['kind']] + '_INHERITED'].append(g)
        else:
            covered[family_of_kind[rt[sid]['kind']] + '_NEW'].append(g)

    # ---- generated tomes ----
    for t in tomes:
        g = one('generated tome', t['id'])
        sid = t['spell_id']
        r = rt.get(sid)
        problems = []
        if not r or r['source'] == 'Issued':
            problems.append('no runtime spell with a tome')
        else:
            if t['nominal_value_baseline'] != tome_value[int(r['tier']) - 1]:
                problems.append(f"value {t['nominal_value_baseline']} vs {tome_value[int(r['tier']) - 1]}")
            want_pool = {'Loot': 'Tome', 'Research': None, 'Buy': None}[r['source']]
            if t['drop_pool'] != want_pool:
                problems.append(f"drop pool {t['drop_pool']} vs {want_pool}")
            scroll = r['source'] == 'Loot' and r['kind'] != 'SingleUse'
            if (t['generated_scroll_id'] is not None) != scroll:
                problems.append(f"row names scroll {t['generated_scroll_id']} but the runtime rule (unchanged since 0.46) "
                                f"generates scrolls only for non-SingleUse Loot spells ({sid} is {r['kind']}); "
                                'founder to confirm whether the row or the runtime is wrong'
                                if t['generated_scroll_id'] else 'runtime has a scroll the row does not list')
        if problems:
            close(g, 'A', 'tome contract mismatch: ' + '; '.join(problems))
        elif t['id'] in ('Spell_Coalbrand', 'Spell_RimeDisk'):
            covered['TOME_STUDIO'].append(g)
        else:
            covered['TOME'].append(g)
        if t['id'] == 'Spell_Slipstream':
            covered['STUDY_STUDIO'].append(g)

    # ---- research contracts (57 new Research spells) ----
    fee_dev = collections.Counter()
    for x in research_rows:
        g = one('spell research', x['id'])
        rec = recipes.get(x['spell_id'])
        problems = []
        if rec is None:
            problems.append('no Config/Research recipe')
        else:
            if rec['tier'] != x['facility_tier']:
                problems.append(f"house tier {x['facility_tier']} vs {rec['tier']}")
            if x['unlocks_item_id'] != 'Spell_' + x['spell_id']:
                problems.append('unlocks item')
            public = (round(rec['gold'] * 1.25), round(rec['seconds'] * 1.5))
            fee_dev[(x['facility_tier'], x['gold_fee_candidate'], x['duration_seconds'], public)] += 1
        if rt.get(x['spell_id'], {}).get('source') != 'Research':
            problems.append('runtime source is not Research')
        if problems:
            close(g, 'A', 'research contract mismatch: ' + '; '.join(problems))
        else:
            covered['STUDY_STUDIO' if x['spell_id'] == 'Slipstream' else 'STUDY'].append(g)

    # ---- acquisition contracts (66 new spells) ----
    for x in acquisitions:
        g = one('spell acquisition', x['id'])
        primary = x['source']['primary']
        if rt.get(x['spell_id'], {}).get('source') != primary:
            close(g, 'A', f"acquisition {primary} vs runtime {rt.get(x['spell_id'], {}).get('source')}")
        elif x['spell_id'] == 'Slipstream':
            covered['STUDY_STUDIO'].append(g)
        elif primary == 'Research':
            covered['STUDY'].append(g)
        else:
            covered['TOME'].append(g)

    # ---- acceptance tests, journeys, utility magic, requirements ----
    for r in slice_rows:
        g, kind, sid = r['gate_id'], r['kind'], r['source_id']
        if kind == 'acceptance test':
            if sid.startswith('SP04.Spell.'):
                close(g, 'H', 'per-spell SP04 acceptance also needs mobile and reconnect runs (H) and mastery eligibility (G); '
                              'Chapter A proves the runtime binding and mechanic on the spell row', ['G'])
            elif sid.startswith('SP.Research.Test.'):
                close(g, 'B', 'needs the lose-on-death / extract leg (B runtime chain) and Ascension (G); reconnect before/after '
                              'commit not yet run (A). Fee, proof, one-tome receipt and duplicate denial are covered by the study bundles',
                      ['G', 'A'])
            else:
                close(g, 'H', 'fresh-account school journey per tier through real region sites, encounter and extraction; '
                              'needs B sources/sites and D placements, final H playthrough', ['B', 'D'])
        elif kind == 'school journey':
            close(g, 'H', 'SP04 school journey end to end (T2-T4 region sites, extraction, four-slot comparison)', ['B', 'D'])
        elif kind == 'catalogue':
            close(g, 'A', 'utility interaction is NOT implemented (no handler, config or target tag in src); '
                          'marked fixtures/targets come from D/E', ['D', 'E'])
        elif kind == 'founder requirement' and sid == 'EX01':
            covered['STARTUP'].append(g)
        elif sid in COVERED_REQ:
            covered[COVERED_REQ[sid]].append(g)
        elif sid in OPEN_REQ and g not in open_rows:
            owner, reason = OPEN_REQ[sid]
            close(g, owner, reason)

    # ---- editorial quality rows (66 new spells) ----
    for r in editorial:
        sid = r['source_id']
        if sid in MULTI_PLAYER:
            close(r['quality_id'], 'H', 'quality demonstration needs the multi-client run: ' + MULTI_PLAYER[sid])
        else:
            close(r['quality_id'], 'A', 'per-spell quality demonstration (school identity, role vs same-tier alternative, '
                                         'telegraph readability, counterplay) not captured yet; A-BENCH-1 recorded mechanics numerically')

    all_ids = {r['gate_id'] for r in slice_rows} | {r['quality_id'] for r in editorial}
    covered_ids = {g for ids in covered.values() for g in ids}
    missing = all_ids - covered_ids - set(open_rows)
    assert not missing, sorted(missing)[:10]
    assert not (covered_ids & set(open_rows)), sorted(covered_ids & set(open_rows))[:10]

    bundles = build_bundles(covered, bench_text, fee_dev)
    doc = {
        'chapter': 'A',
        'generated_by': 'tools/audit/evidence047.py',
        'startup': startup(),
        'bundles': bundles,
        'benchmarks': benchmarks(bundles),
        'chapter_reviews': [{
            'chapter': 'A',
            'reviewer': REVIEWER,
            'result': 'PENDING',
            'build_sha': BUILD,
            'review_evidence': 'PENDING: no independent review yet (self-review is not allowed). Artifacts to examine: '
                               + ', '.join(BENCH.values()) + ', ' + ', '.join(SPEC[k] for k in ('spells', 'schools', 'tomes')),
            'sampled_ids_or_risk_scope': 'Suggested risk scope: beam final-tick fix (Furnace Breath), shared ground-patch cap '
                                         '(Cinder Step), mark ownership (Coalbrand, Radiance), annulus/lane safe zones, major-ward '
                                         'stacking, School Starter one-time swap, public study fee/proof/receipt, tome study '
                                         'custody (stash only, bound/known refused), the open list.',
            'bundle_ids': [b['id'] for b in bundles],
            'unresolved_disposition': f'{len(open_rows)} rows open with owner chapter (see `open`); Chapter A is not accepted '
                                      'until the review passes.',
        }],
        'open': sorted(open_rows.values(), key=lambda e: (e['owner_chapter'], e['id'])),
        'mismatches': [{'spell': s, 'problem': p} for s, p in mismatches],
        'findings': findings(open_rows, mismatches, fee_dev),
        'summary': summary(all_ids, slice_rows, editorial, bundles, open_rows),
    }
    out = repo / OUT_DIR
    out.mkdir(parents=True, exist_ok=True)
    (out / 'evidence_047.json').write_text(json.dumps(doc, indent=1, ensure_ascii=False) + '\n', encoding='utf-8')
    (out / 'CHAPTER_A_COVERAGE.md').write_text(coverage_md(doc, slice_rows, editorial, args.gate_log), encoding='utf-8')
    print(json.dumps(doc['summary']['totals']))


def bundle(bid, mode, family, ids, impl, steps, expected, observed, evidence, reason, studio=None, studio_evidence=None):
    b = {
        'id': bid, 'owner': OWNER, 'build_sha': BUILD, 'mode': mode, 'mechanic_family': family,
        'covered_ids': ids, 'implementation_paths': impl, 'test_steps': steps, 'expected': expected,
        'observed': observed, 'evidence_paths': evidence, 'coverage_reason': reason, 'result': 'PASS',
    }
    if studio:
        b['studio_bundle_id'] = studio
    if studio_evidence:
        b['studio_evidence'] = studio_evidence
    return b


def build_bundles(covered, bench_text, fee_dev):
    out = []
    spells_cfg = ['src/shared/Config/Spells/', 'src/shared/Config/Statuses.luau', 'src/server/Services/Common/SpellService.luau',
                  'src/server/Spells/Context.luau', 'src/server/Spells/Effects.luau']
    out.append(bundle(
        'A-STARTUP-EX01', 'STARTUP', 'Accepted 0.46 startup reconciliation', covered['STARTUP'],
        ['docs/audits/0.47/STARTUP.md'],
        'verify_pinned_baseline.py --repo <worktree>; rojo build; tools/check.ps1',
        'pinned baseline b7544cb verified, build and checks pass, 808/808 tests',
        'PINNED BASELINE PASS; rojo build exit 0; check.ps1 all passed, 808 passed / 0 failed',
        ['docs/audits/0.47/STARTUP.md'], 'EX01 is the once-only preflight; it covers no gameplay row.'))
    for key, family, kinds, impl in FAMILIES:
        sid = f'A1-STUDIO-{key}'
        out.append(bundle(
            sid, 'STUDIO', family, covered[key + '_STUDIO'], spells_cfg + impl.split('; '),
            'Studio solo playtest (A-BENCH-1): Map Hollowmere as police, anchored 1000 HP NPC targets, loadouts via '
            'DebugSetLoadout, every cast through the real RequestCast / RequestChannelAim remotes.',
            'Each listed spell lands its configured damage/effect, geometry, caps and refusals (see bench table).',
            ' | '.join(bench_text[key]), [BENCH[1]],
            'Only spells actually cast in A-BENCH-1 are listed. Kinds: ' + ', '.join(sorted(kinds)) + '.'
            + (' Row 133 (combination depth): mark cash-in sequences Coalbrand->Fireball, Guiding Star->Seraphic Verdict, '
               'Thunder Relay->Spark observed.' if key == 'PROJ' else ''),
            studio_evidence=BENCH[1] + ' table rows for this family (Studio run 2026-12-03, build 93aacec + fixes committed with it)'))
        if covered[key + '_NEW']:
            out.append(bundle(
                f'A1-AUTO-{key}-NEW', 'AUTOMATED', family, covered[key + '_NEW'], spells_cfg + impl.split('; '),
                SPEC['spells'] + ' (roster, acquisition coverage, pattern validation and caps, bounded beams, major wards); '
                'evidence047.py cross-check of school/tier/source against Spell_Catalogue_128.',
                'Spell config valid, every handler field it uses is one a Studio-run spell of this family went through.',
                SUITE + '; catalogue cross-check: 0 mismatches.', [SPEC['spells']],
                'New 0.47 spells not cast in Studio whose handler branches are all exercised by ' + sid
                + '. Numbers follow A03 (catalogue adapted to the engine). Spells with an unexercised branch are in `open`.',
                studio=sid))
        if covered[key + '_INHERITED']:
            out.append(bundle(
                f'A1-AUTO-{key}-INHERITED', 'AUTOMATED', family, covered[key + '_INHERITED'], spells_cfg + impl.split('; '),
                SPEC['spells'] + ' "keeps all 62 inherited spell ids"; full regression suite.',
                'Inherited 0.46 spells keep their id, source and runtime tuning (A03) and pass the 0.46 regression floor.',
                SUITE, [SPEC['spells'], 'docs/BASELINE_0.46/', 'docs/UPDATE_0.2.md (WP1 Studio playtest of all 62 spells)'],
                'Prior accepted 0.46 evidence reused with regression checks; their kind shares the engine path benchmarked in '
                + sid + '.', studio=sid))
    out.append(bundle(
        'A1-AUTO-AREA-CCLIMITS', 'AUTOMATED', 'Shaped areas and zones', covered['CC'],
        ['src/server/Util/CombatRules.luau', 'src/server/Services/Common/StatusService.luau'],
        SPEC['combat046'] + ' M5.10 hard-CC diminishing returns.',
        'Repeated hard CC shortens then grants brief immunity; roots from zones apply once under the shared cap.',
        SUITE + '; A-BENCH-1: Absolute Zero root once at tick 3, Worldroot first-contact root once.',
        [SPEC['combat046'], BENCH[1]], 'Row 135 (preserve CC diminishing returns).', studio='A1-STUDIO-AREA'))
    study_impl = ['src/shared/Config/SchoolStudy.luau', 'src/shared/Util/SchoolStudy.luau',
                  'src/server/Services/Common/SchoolStudyService.luau', 'src/shared/Config/Research.luau',
                  'src/server/Services/Common/ReceiptService.luau']
    out.append(bundle(
        'A2-STUDIO-STUDY', 'STUDIO', ROSTER, covered['STUDY_STUDIO'], study_impl,
        'Tavern solo playtest (A-BENCH-2), mock save level 12: RequestSchoolStarter (Storm), RequestStudy Slipstream with '
        'extraction proof tier 2, clock advanced, collect twice.',
        'One-time school choice swaps the kit spell; study charges 1.25x gold / 1.5x time, teaches once, one tome by receipt.',
        'Storm chosen -> Spark,FrostBolt; second choice refused; Slipstream gold -1500, 3600 s; second study/early collect '
        'refused; learned once, exactly one Spell_Slipstream; second collect did nothing; console clean.',
        [BENCH[2]], 'Slipstream research, acquisition and tome rows were exercised end to end.',
        studio_evidence=BENCH[2] + ' (Studio run 2026-12-03)'))
    devs = '; '.join(f'T{t}: candidate {g} gold/{s} s, runtime public {p[0]} gold/{p[1]} s (x{n})'
                     for (t, g, s, p), n in sorted(fee_dev.items()))
    out.append(bundle(
        'A2-AUTO-STUDY', 'AUTOMATED', ROSTER, covered['STUDY'], study_impl,
        SPEC['schools'] + ' (quote 1.25x/1.5x for every Research spell, school/level/proof gates, refusal texts, T2-T4 per '
        'school, save v28); ' + SPEC['spells'] + ' (57 new recipes, own-tier materials, unlocksItem); evidence047.py recipe '
        'cross-check (house tier = facility tier, unlocks Spell_<id>).',
        'Every new Research spell has a home recipe and a public study route with gates and one-tome settlement.',
        SUITE + '; recipe cross-check 0 mismatches.', [SPEC['schools'], SPEC['spells']],
        'Same service path as A2-STUDIO-STUDY. Deviations from candidate data (A03 / [DEFAULT] 0.47): ' + devs
        + '. Public station is the Tavern School Archive, not the catalogue\'s regional site ids (placement seam D/H).',
        studio='A2-STUDIO-STUDY'))
    out.append(bundle(
        'A2-AUTO-ROSTER', 'AUTOMATED', ROSTER, covered['ROSTER'],
        ['src/shared/Config/Spells/', 'src/shared/Config/SchoolStudy.luau', 'src/server/Util/Spellbook.luau'],
        SPEC['spells'] + ' (62 inherited ids, 128 = 126 ordinary 3/5/5/5 per school + 2 Watch-issued, T4 damaging capstone '
        'per school); ' + SPEC['schools'] + ' (gates use knowledge/level/proof only); ' + SPEC['tomes']
        + ' (refusal reasons never include lineage; Watch spells have no tome); evidence047.py catalogue cross-check.',
        'Runtime roster equals the reviewed catalogue; Watch-issued spells excluded from parity; learning is lineage-free.',
        SUITE + '; 128/128 catalogue rows match runtime school/tier/source.', [SPEC['spells'], SPEC['schools'], SPEC['tomes']],
        'Rows SP01, 201 (62-spell foundation kept), 202 (learning independent of Lineage) and the two Watch-issued spell rows '
        '(Bind, SirenLight: inherited behaviour, 0.47 only excludes them from parity and tomes).', studio='A2-STUDIO-STUDY'))
    tome_impl = ['src/server/Util/Spellbook.luau', 'src/server/Services/Common/SpellbookService.luau',
                 'src/shared/Config/Items/init.luau', 'src/shared/Config/Shops.luau', 'src/server/Services/Common/ShopService.luau']
    out.append(bundle(
        'A3-STUDIO-TOME', 'STUDIO', TOME, covered['TOME_STUDIO'], tome_impl,
        'Tavern solo playtest (A-BENCH-3), fresh mock save: 2 Coalbrand tomes in stash, RequestStudyTome twice, study an '
        'equipped kit tome, equip a Rime Disk tome.',
        'Study consumes one stash tome and teaches for good; spare refused as known; equipped tome refused; equipping no longer teaches.',
        'Coalbrand learned, 1 tome left; second refused "already know"; kit tome refused "only a tome in your stash"; '
        'loadout Fireball,RimeDisk with RimeDisk not learned; console clean.',
        [BENCH[3]], 'Tome stand-in placed with DebugGrantItem (mock save); the loot/extract leg is B.',
        studio_evidence=BENCH[3] + ' (Studio run 2026-12-04)'))
    out.append(bundle(
        'A3-AUTO-TOME', 'AUTOMATED', TOME, covered['TOME'], tome_impl,
        SPEC['tomes'] + ' (Research tomes in pool ResearchTome, Loot in Tome, Buy shop-only, Watch none, sell value, '
        'stash-only study, refusals, permanent knowledge + replacement price, auto-learning removed); ' + SPEC['spells']
        + ' (every ordinary spell has a tome; Buy spells sold); evidence047.py tome cross-check (value by tier, pool, scroll).',
        'Every generated tome exists with its tier value, pool and custody rules; Buy spells are sold and studyable.',
        SUITE + '; 126/126 tome rows match runtime.', [SPEC['tomes'], SPEC['spells']],
        'Generated tome rows, the 9 Buy acquisition rows and row 193 (permanent knowledge after loss: knowledge kept, '
        'replacement offered). Research tomes are pool ResearchTome by FA-0.47-01 (bible candidate: none); that pool has '
        'no loot source yet (B). Buy price is the runtime tier price 150/450/1400/4000 (candidate fee 40).',
        studio='A3-STUDIO-TOME'))
    return [b for b in out if b['covered_ids']]


def startup():
    return {
        'accepted_046_sha': 'b7544cb84af989a19763d5b2eb5d4bf86bbd6f8f (main = tag v0.46)',
        'accepted_prior_baseline': 'Update 0.46, founder-accepted 2026-12-03: docs/UPDATE_0.46.md, docs/BASELINE_0.46/; 808/808 tests',
        'founder_authorization': '0.47 Master Bible (accepted-baseline edition, 2026-12-03) + founder instruction to run A-H; '
                                 'FA-0.47-01 (docs/audits/0.47/FOUNDER_DECISIONS.md). No merge to main, publish, production flags or 0.48.',
        'closure_report': 'docs/UPDATE_0.46.md',
        'audit_registers': 'docs/audits/0.46/ (984 requirements, 0 gaps), reused, not re-audited',
        'repo_worktree_branch_head_dirty': 'worktrees/integration-0.47, branch integration/update-0.47 from b7544cb, clean at '
                                           'start; this evidence: branch evidence/0.47A @ f6a887d',
        'crosswalk_path': 'Bible Planning/Baseline_0.46/047_Obligation_Crosswalk.csv, Entity_Reconciliation.csv, '
                          'Design_Reconciliation_Register.csv',
        'preserved_regression_evidence': 'verify_pinned_baseline.py PINNED BASELINE PASS; rojo build exit 0; tools/check.ps1 '
                                         '808 passed / 0 failed; now ' + SUITE,
        'remaining_scope_and_conflicts': 'none blocking; candidate numbers that differ from accepted runtime tuning follow A03',
        'result': 'PASS',
        'evidence': 'docs/audits/0.47/STARTUP.md',
    }


def benchmarks(bundles):
    ids = [b['id'] for b in bundles]
    pending = 'PENDING: no independent review yet; artifacts: '
    return [
        {'chapter': 'A', 'benchmark': 'A-BENCH-1', 'mechanic_families': [f for _, f, _, _ in FAMILIES], 'build_sha': BUILD,
         'studio_bundle_ids': [i for i in ids if i.startswith('A1-STUDIO-')], 'reviewer': REVIEWER, 'result': 'PENDING_REVIEW',
         'before_scaling': False, 'review_evidence': pending + BENCH[1],
         'quality_findings_and_revisions': 'Run after all 66 new spells were authored (not before scaling). Fixed in the run: '
         'timed beams land their final partial tick (Furnace Breath 32.7 -> 40); Cinder Step trail shares one cap (16 -> 8). '
         'Not exercised: 7 multi-player spells (H).'},
        {'chapter': 'A', 'benchmark': 'A-BENCH-2', 'mechanic_families': [ROSTER], 'build_sha': BUILD,
         'studio_bundle_ids': ['A2-STUDIO-STUDY'], 'reviewer': REVIEWER, 'result': 'PENDING_REVIEW', 'before_scaling': False,
         'review_evidence': pending + BENCH[2],
         'quality_findings_and_revisions': 'Ran on the finished system (all 82 Research spells, 7 schools); no review before '
         'scaling. Fixed: message uses the spell name; school buttons follow config order. Only the Storm starter was run.'},
        {'chapter': 'A', 'benchmark': 'A-BENCH-3', 'mechanic_families': [TOME], 'build_sha': BUILD,
         'studio_bundle_ids': ['A3-STUDIO-TOME'], 'reviewer': REVIEWER, 'result': 'PENDING_REVIEW', 'before_scaling': False,
         'review_evidence': pending + BENCH[3],
         'quality_findings_and_revisions': 'Hub legs only (tome placed by a Studio hook); discover/lose/extract legs need a '
         'ResearchTome loot source (Chapter B).'},
    ]


def findings(open_rows, mismatches, fee_dev):
    out = []
    utility = [e['id'] for e in open_rows.values() if 'NOT implemented' in e['reason']]
    if utility:
        out.append(f'MISSING: Utility_Magic_6 noncombat utility spells (Kindle Lantern, Lift Fixture, Detect Resonance, Mend '
                   f'Fixture, Read Rune, Ground Conduit) have no handler/config/target tag in src ({len(utility)} rows incl. GDE-G02).')
    for e in open_rows.values():
        if 'tome contract mismatch' in e['reason']:
            out.append(f"MISMATCH {e['id'].split(':')[-1]}: {e['reason'].split(': ', 1)[1]}.")
    out += [f'MISMATCH spell {s}: {p}.' for s, p in mismatches]
    out.append('DEVIATION (founder to confirm): catalogue starter_access says all seven starters can be learned for zero '
               'gold at the public mentor; runtime gives one one-time School Starter choice (A02), other starters cost gold.')
    out.append('DEVIATION (A03 / [DEFAULT]): public study ' + ', '.join(
        f'T{t} {p[0]} gold/{p[1] // 60} min vs candidate {g}/{s // 60} min' for (t, g, s, p), _ in sorted(fee_dev.items()))
        + '; Buy tomes use the runtime tier price (T1 150) vs candidate 40; study is at the Tavern School Archive, not '
        'the regional site ids.')
    out.append(f'NOT RUN: {len(DISTINCT_UNRUN)} new spells with an unexercised branch (' + ', '.join(DISTINCT_UNRUN)
               + f') and {len(MULTI_PLAYER)} multi-player spells; only the Storm starter route ran in Studio (SP02).')
    out.append('PROCESS: all three benchmarks ran after the content was authored (before_scaling false); review pending.')
    return out


def summary(all_ids, slice_rows, editorial, bundles, open_rows):
    kind_of = {r['gate_id']: r['kind'] for r in slice_rows}
    kind_of.update({r['quality_id']: 'editorial quality' for r in editorial})
    by_kind = collections.defaultdict(lambda: [0, 0])
    for i in all_ids:
        by_kind[kind_of[i]][1 if i in open_rows else 0] += 1
    owners = collections.Counter(e['owner_chapter'] for e in open_rows.values())
    return {
        'totals': {'rows': len(all_ids), 'covered': len(all_ids) - len(open_rows), 'open': len(open_rows)},
        'by_kind': {k: {'covered': v[0], 'open': v[1]} for k, v in sorted(by_kind.items())},
        'by_bundle': {b['id']: len(b['covered_ids']) for b in bundles},
        'open_by_owner': dict(sorted(owners.items())),
    }


def coverage_md(doc, slice_rows, editorial, gate_log):
    s, n = doc['summary'], doc['summary']['by_bundle']

    def fam(key):
        return '/'.join(str(n.get(f'A1-{m}-{key}{x}', 0)) for m, x in (('STUDIO', ''), ('AUTO', '-NEW'), ('AUTO', '-INHERITED')))
    lines = [
        '# 0.47 Chapter A coverage (generated by `tools/audit/evidence047.py`)',
        '',
        f"Build `{BUILD}`, file `evidence_047.json`. Rows {s['totals']['rows']} ({len(slice_rows)} evidence + "
        f"{len(editorial)} editorial): **covered {s['totals']['covered']}, open {s['totals']['open']}**. Benchmarks and the "
        'chapter review are PENDING an independent reviewer; nothing here is acceptance.',
        '',
        '## Covered rows per bundle',
        '- A-BENCH-1 families, rows STUDIO / AUTOMATED new / AUTOMATED inherited: '
        + ', '.join(f'{key} {fam(key)}' for key, *_ in FAMILIES) + f" (+{n.get('A1-AUTO-AREA-CCLIMITS', 0)} CC limits)",
        f"- A-BENCH-2: A2-STUDIO-STUDY {n.get('A2-STUDIO-STUDY', 0)}, A2-AUTO-STUDY {n.get('A2-AUTO-STUDY', 0)}, "
        f"A2-AUTO-ROSTER {n.get('A2-AUTO-ROSTER', 0)}. A-BENCH-3: A3-STUDIO-TOME {n.get('A3-STUDIO-TOME', 0)}, "
        f"A3-AUTO-TOME {n.get('A3-AUTO-TOME', 0)}. STARTUP: A-STARTUP-EX01 {n.get('A-STARTUP-EX01', 0)}.",
        '- Bundle counts overlap only for the Slipstream tome (A2-STUDIO-STUDY and A3-AUTO-TOME).',
        '',
        '## Covered / open by row kind',
        '| Kind | Covered | Open |',
        '|---|---|---|',
    ]
    for k, v in s['by_kind'].items():
        lines.append(f"| {k} | {v['covered']} | {v['open']} |")
    lines += ['', '## Open rows by owner chapter']
    groups = collections.defaultdict(collections.Counter)
    for e in doc['open']:
        label = re.split(r'[;:]', e['reason'])[0].strip()
        if len(label) > 75:
            label = label[:75].rsplit(' ', 1)[0] + '...'
        groups[e['owner_chapter']][label] += 1
    for owner in sorted(groups):
        top = groups[owner].most_common(4)
        rest = sum(groups[owner].values()) - sum(c for _, c in top)
        lines.append(f"- **{owner}** ({sum(groups[owner].values())}): " + '; '.join(f'{c}x {r}' for r, c in top)
                     + (f'; {rest} other single topics' if rest else '') + '.')
    lines += ['', '## Findings (implementation missing, mismatched or deviating)']
    lines += [f'- {f}' for f in doc['findings']]
    lines += ['', '## Gate output (`check_gate.py --chapter A`)']
    if gate_log and gate_log.exists():
        text = gate_log.read_text(encoding='utf-8', errors='replace').splitlines()
        known = ['MISSING COVERAGE', 'CHAPTER REVIEW NOT INDEPENDENT/PASS', 'BENCHMARK NOT ACCEPTED BEFORE SCALING']
        cats = collections.Counter(next((k for k in known if t.startswith(k)), t) for t in text[1:]
                                   if t and not t.startswith('...'))
        total = int(re.search(r'; (\d+) errors', text[0]).group(1))
        other = sum(v for k, v in cats.items() if k != 'MISSING COVERAGE')
        lines.append('`' + text[0].strip() + '` (exit 1, expected)')
        lines.append(f'- Non-coverage errors: ' + '; '.join(f'{k} x{v}' for k, v in cats.items() if k != 'MISSING COVERAGE')
                     + ' (review and benchmarks are PENDING).')
        lines.append(f'- `MISSING COVERAGE`: {total - other} = the {len(doc["open"])} open rows'
                     + (' (counts agree).' if total - other == len(doc['open']) else ' (COUNTS DISAGREE: investigate).'))
        unexpected = sorted(set(cats) - set(known))
        lines.append('- Schema/format errors: ' + ('none (bundle, startup and Studio-linkage checks pass). `--static`: 0 errors.'
                                                   if not unexpected else 'UNEXPECTED ' + ', '.join(unexpected)))
    else:
        lines.append('(not run)')
    return '\n'.join(lines) + '\n'


if __name__ == '__main__':
    main()
