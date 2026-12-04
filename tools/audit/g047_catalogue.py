"""0.47 Chapter G full catalogue audit (founder FA-0.47-03; also FA-0.47-02 / 08 / 09 / 13).

    rojo sourcemap default.project.json -o sourcemap.json
    python -I -X utf8 tools/audit/g047_catalogue.py --bible <bible root> --lune <lune(.exe)> [--repo .]

Same design as tools/audit/f047_catalogue.py. For EVERY record of the Chapter G
catalogue (Spell_Mastery_256_Choices: 128 records and their 256 choices,
Collections_24 and their 704 entries, Achievements_24, Legendary_Journeys_4,
Expedition_Ladders_12, Lineages (49), Paths (12)), plus the 12 Chapter C
Endgame_Equipment_Projects whose upgrade routes G04 completed, this compares
three things:

  bible source   the authoritative record (bible JSON, read as data only)
  runtime config the record the game loads (tests/lib/Catalogue047G.luau
                 computes its facts through Lune: tools/audit/g047_catalogue.luau)
  consumer       the runtime binding that makes it live (a mastery choice
                 resolves to an effective spell through SpellService's resolver,
                 a collection entry has a journal record with a live source, an
                 achievement / title is paid by a real fact, a ladder has its
                 route + modifier + pool, a journey step reads a fact, a lineage
                 evolution target resolves, flag in the Gameplay profile ...)

Runtime-only rows (no bible record of their own, each with its `runtime:` reason):
the 12 Path journeys (GDE-G06), the 64 collection titles (region-specific,
founder 2026-12-04), the veteran contract templates and the eight R18 / D05
veteran candidates (Config/Contracts, Config/Endgame047), the earned shard
sources (Config/Progression + Config/Endgame047.Shards) and the dual-lineage
rules (Config/Identity047.Dual, founder A2 / A3 / D04).

Writes
  tests/fixtures/Catalogue047G.json   one row per entity (bible fields, the
                 runtime facts, expectations, findings, OB row, status)
  docs/audits/0.47/G/CATALOGUE_AUDIT.md  summary per family + findings

tests/Catalogue047G.spec.luau recomputes every row's runtime facts on each
check: any config change that is not re-audited fails the suite.

Status (FA-0.47-03; never ACCEPTED here):
  OPEN              no runtime record
  IMPLEMENTED       runtime record, but a binding is missing (a finding with its
                    OBLIGATIONS.md row), or its flag is not in the Gameplay profile
  INTEGRATED        record + every binding + flag on in the Gameplay profile
  RUNTIME_VERIFIED  INTEGRATED and a docs/audits/0.47/runtime/G-BENCH-* record
                    names the id (read when the generator runs)
  ACCEPTED_BLOCKED  founder FA-0.47-09 (fishing stays retired: the 4 Fish
                    collections, their 16 entries and 4 achievements): never
                    built, no substitute (proved by the facts), with its
                    ACCEPTED_BLOCKED OB row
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

C = 'Chapters/0.47C_Equipment_and_Economy/Data/'
G = 'Chapters/0.47G_Collections_Mastery_and_Long_Term_Progression/Data/'
FIXTURE = 'tests/fixtures/Catalogue047G.json'
REPORT = 'docs/audits/0.47/G/CATALOGUE_AUDIT.md'
BENCH = 'G-BENCH-'
FA09 = 'founder FA-0.47-09: fishing stays retired; never built, no substitute'
REGIONS = {'H': 'Hollowmere', 'S': 'Silverport', 'M': 'Moonspire', 'A': 'Astral Dominion'}
NUMBERS = {'two': 2, 'three': 3, 'four': 4}  # the trial count rule of tools/audit/mastery047.py
RARITIES = ['Common', 'Uncommon', 'Rare', 'Epic', 'Legendary', 'Mythical', 'Divine']
EVOLVE_RANK = {'Uncommon': 1, 'Rare': 2, 'Epic': 3, 'Legendary': 5, 'Mythical': 7, 'Divine': 10}  # founder A1
ENTRY_KIND = {'Relics': 'item', 'BossRewards': 'item', 'Furniture': 'furniture', 'Secrets': 'secret',
              'Bestiary': 'bestiary'}

FAMILIES = OrderedDict([
    ('masteryRecord', 'Spell mastery records (Spell_Mastery_256_Choices: unlock, trial, art)'),
    ('mastery', 'Spell mastery choices (Spell_Mastery_256_Choices)'),
    ('collection', 'Regional collections (Collections_24)'),
    ('collectionEntry', 'Collection entries (Collections_24 entries)'),
    ('achievement', 'Completion achievements (Achievements_24)'),
    ('journey', 'Legendary journeys (Legendary_Journeys_4)'),
    ('ladder', 'Expedition ladders (Expedition_Ladders_12)'),
    ('lineage', 'Lineages (Lineages.json)'),
    ('path', 'Paths (Paths.json)'),
    ('endgameProject', 'Endgame equipment projects (C Endgame_Equipment_Projects, G04 upgrade routes)'),
    ('pathJourney', 'Path journeys (runtime-only, GDE-G06)'),
    ('title', 'Collection and journey titles (runtime-only, Collections047.Titles)'),
    ('veteran', 'Veteran contract templates (runtime-only, Config/Contracts)'),
    ('veteranCandidate', 'Veteran contract candidates (runtime-only, R18 / D05)'),
    ('shardSource', 'Earned shard sources (runtime-only)'),
    ('dualRule', 'Dual-lineage rules (runtime-only, Config/Identity047.Dual)'),
])

# the bible record count of each family (pinned by the spec: rows whose
# bind.origin is "bible"; runtime-only rows are not bible records)
BIBLE_COUNTS = OrderedDict([
    ('masteryRecord', 128), ('mastery', 256), ('collection', 24), ('collectionEntry', 704), ('achievement', 24),
    ('journey', 4), ('ladder', 12), ('lineage', 49), ('path', 12), ('endgameProject', 12),
])
RUNTIME_ONLY = ('pathJourney', 'title', 'veteran', 'veteranCandidate', 'shardSource', 'dualRule')

# Findings that an existing (or new) OBLIGATIONS.md row covers. key = (family, rule)
# -> OB id. A finding whose (family, rule) is not here fails the run.
KNOWN = {
    ('masteryRecord', 'expect:artDrawn'): 'OB-G-17',
    ('collection', 'accepted-blocked'): 'OB-G-21',
    ('collectionEntry', 'accepted-blocked'): 'OB-G-21',
    ('achievement', 'accepted-blocked'): 'OB-G-21',
    ('journey', 'expect:finaleScene'): 'OB-G-26',
}

# bible label -> runtime stat id (the same maps as tools/audit/identity047.py)
LINEAGE_SECONDARY = {
    'Burn damage resistance': 'burnResist', 'Slow duration resistance': 'slowDurationResist',
    'Ground movement speed': 'groundSpeed', 'Maximum mana': 'maxManaPct',
    'Movement noise reduction': 'noiseReduction', 'Maximum health': 'maxHealthPct',
    'Outgoing healing': 'healBonus',
}
FAMILY = {'Earth/Nature': 'Earth'}
PATH_PRIMARY = {
    'Fire damage': ('element', 'Fire'), 'Frost damage': ('element', 'Frost'), 'Storm damage': ('element', 'Storm'),
    'Arcane damage': ('element', 'Arcane'), 'Shadow damage': ('element', 'Shadow'),
    'Earth/Nature damage': ('element', 'Earth'), 'Light damage': ('element', 'Light'),
    'Outgoing healing': ('stat', 'healBonus'), 'Whitelisted trick effect magnitude': ('stat', 'trickMagnitude'),
    'Ground speed': ('stat', 'groundSpeed'), 'Shield effectiveness': ('stat', 'shieldBonus'),
    'Offensive damage': ('stat', 'damageBonus'),
}
PATH_SECONDARY = {
    'Burn damage': 'burnDamage', 'Slow effectiveness': 'slowBonus', 'Ground speed': 'groundSpeed',
    'Arcane mana discount': 'arcaneManaDiscount', 'Movement noise reduction': 'noiseReduction',
    'Armor restoration': 'armorRestore', 'Healing mana discount': 'healManaDiscount',
    'Shield effectiveness': 'shieldBonus', 'Trick cooldown reduction': 'trickCooldown',
    'Mobility mana discount': 'mobilityManaDiscount', 'Defensive mana discount': 'defensiveManaDiscount',
    'Critical chance percentage points': 'critChance',
}

# founder rules of dual identity (A2 / A3 / D04, 2026-12-04) and their [DEFAULT]s
DUAL = OrderedDict([
    ('Dual.UnlockRank', ({'value': 5}, {'eligibleBelow': False, 'eligibleAt': True},
                         'founder A2: the secondary is free at Ascension V')),
    ('Dual.Coefficient', ({'value': 0.5}, {'mismatches': 0},
                          'founder A2: the secondary\'s numeric effects x 0.5, once, before the shared caps')),
    ('Dual.PrimaryCoefficient', ({'value': 1}, {'mismatches': 0},
                                 'founder A2: the primary at 100 % (untouched for every ordered pair)')),
    ('Dual.SourcePrefix', ({}, {'mismatches': 0}, 'its own modifier source race2:<id> (applied once)')),
    ('Dual.Pairs', ({'value': 2058}, {'sameFamilyAllowed': 0},
                    'founder A2: a different family only; 49 x 48 - 7 x 7 x 6 = 2058 ordered pairs')),
    ('Dual.Binary', ({}, {'lineageFlagEffects': 0},
                     'founder D04: a binary (Flag) effect is disabled on the secondary, never halved')),
    ('Dual.ScoreWeight', ({}, {}, '[DEFAULT] (0.47 autonomous design, OB-G-65): the EffectivePower dual term '
                                  'weight; both lineages count toward gear score')),
    ('Dual.ScoreShareCap', ({}, {}, '[DEFAULT] (0.47 autonomous design, OB-G-65): the dual term share cap')),
    ('Dual.EarlyAccess', ({'value': 'mock'}, {'product': 'Entitlement:1', 'productPower': False},
                          'founder A3: premium early access is a MOCK entitlement only (OB-G-66); a live product '
                          'is gated by A24, so the Monetization flag stays off in the Gameplay profile')),
])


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


def pairs(d):
    return ','.join(f'{k}={num(d[k])}' for k in sorted(d))


def pct(text):
    return round(float(text) / 100, 6)


def trial_count(text):
    for word in re.findall(r'[a-z]+', text.lower()):
        if word in NUMBERS:
            return NUMBERS[word]
    return 1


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


def build(bible, index):
    rows = []

    # ---- spell mastery: 128 records (unlock / trial / art) and 256 choices
    mastery = load(bible, G + 'Spell_Mastery_256_Choices.json')
    for x in mastery:
        unlock = x['unlock']
        watch = x['school'] == ''
        r = Row('masteryRecord', x['id'], {'spell': x['base_spell']})
        r.match(spell=x['base_spell'], bibleMinRank=unlock['minimum_rank'], trial=unlock['verified_trial'],
                site=unlock.get('site_id', ''), region=unlock.get('eligible_region', ''),
                bibleCount=trial_count(unlock['verified_trial']), artName=x['art_variation']['name'],
                choices=len(x['choices']))
        if not watch:
            r.match(school=x['school'])
        r.want(present=True, spellExists=True, watch=watch, issued=watch, trialHook=True, artDrawn=True,
               flagOn=True)
        if 'site_id' in unlock:
            r.want(siteBuilt=True, siteRegion=unlock['site_id'].split('.')[2])
            r.notes.append('site: a GDE trial counts N meaningful uses inside its authored site footprint '
                           '(Exploration047 + AuthoredWorld on, no site fallback; Studio check OB-G-18)')
        else:
            r.notes.append(f'region: an SP trial is one meaningful use in a run in region {unlock["eligible_region"]}')
        if watch:
            r.notes.append('watch: the empty-school record is a Watch-issued Police spell (OB-G-16): watch = true, '
                           'equipped only by someone who served the Watch, runs only on a police run')
        r.notes.append(f'art: "{x["art_variation"]["name"]}" ({x["art_variation"]["unlock"]}) is recorded as '
                       f'artName; the masterwork look waits for the 0.5 art pass (FA-0.47-08, OB-G-17)')
        rows.append(r)
        for ch in x['choices']:
            c = Row('mastery', ch['id'], {'record': x['id']})
            c.match(record=x['id'], name=ch['name'], letter=ch['id'].rsplit('.', 1)[1],
                    bibleModifiers=pairs(ch['modifiers']), superseded=pairs(ch.get('superseded_modifiers', {})),
                    variant='behavioral_variant' in ch, variantText=ch.get('behavioral_variant', ''),
                    tradeoff=ch.get('tradeoff', ''))
            c.want(present=True, variantBuilt=True, effective=True, resolver=True, watch=watch, watchGate=True,
                   flagOn=True)
            c.checks.append(('blocked', lambda rt: rt.get('accounting') in ('live', 'adapted'),
                             'the choice resolves to no live definition on its real spell (FA-0.47-13: live or '
                             'adapted, never blocked)'))
            if ch.get('superseded_modifiers'):
                c.notes.append('superseded: the bible superseded_modifiers are recorded, never applied (OB-G-02)')
            if 'behavioral_variant' in ch:
                c.notes.append('variant: a behavioral variant runs as real handler behaviour (OB-G-04)')
            rows.append(c)

    # ---- collections, their entries, achievements, journeys
    collections = load(bible, G + 'Collections_24.json')
    for x in collections:
        fish = x['id'].endswith('.Fish')
        region = x['region']
        if fish:
            r = Row('collection', x['id'], {'blocked': True})
            r.bible.update(name=x['name'], region=region, entries=len(x['entries']))
            r.want(blocked=True, configBlocked='FA-0.47-09', live=0, titles=0)
            rows.append(r)
        else:
            kind = x['id'].rsplit('.', 1)[1]
            ms = {m['percent']: m['title'] for m in x['milestones']}
            r = Row('collection', x['id'])
            r.match(name=x['name'], region=region, kind=kind, entries=join(x['entries']),
                    milestonePcts=join(sorted(ms)))
            region_name = REGIONS[region]
            names = '|'.join(t if p == 100 else f'{region_name} {t}' for p, t in sorted(ms.items()))
            r.want(present=True, milestoneNames=names, titles=3, plaque=True, payHook=True, flagOn=True)
            r.checks.append(('live', lambda rt: isinstance(rt.get('live'), int) and rt['live'] > 0,
                             'no entry of the collection can be recorded'))
            r.notes.append('title: the region-less 25 / 50 % bible titles get their region prefixed (founder '
                           '2026-12-04, region-specific titles); 100 % keeps the bible name')
            r.notes.append('denominator: live entries only; a pending entry counts once its source goes live, a '
                           'paid milestone is never revoked (G/COLLECTIONS.md §3)')
            rows.append(r)
        for e in x['entries']:
            if fish:
                er = Row('collectionEntry', e, {'collection': x['id'], 'blocked': True})
                er.bible['collection'] = x['id']
                er.want(blocked=True, template=False, kind='', live=False, sources='')
            else:
                kind = ENTRY_KIND[x['id'].rsplit('.', 1)[1]]
                er = Row('collectionEntry', e, {'collection': x['id']})
                er.want(present=True, kind=kind, inCollection=True, live=True, flagOn=True)
                er.checks.append(('record', lambda rt: rt.get('recordKey', '') != '',
                                  'no journal record key (Grimoire / Atlas / Bestiary)'))
            rows.append(er)
    for x in load(bible, G + 'Achievements_24.json'):
        cond = x['condition']
        if cond['collection_id'].endswith('.Fish'):
            r = Row('achievement', x['id'], {'blocked': True})
            r.bible.update(title=x['title'], collection=cond['collection_id'])
            r.want(blocked=True, configBlocked='FA-0.47-09', title='', collectionLive=0)
            rows.append(r)
            continue
        r = Row('achievement', x['id'])
        r.match(displayName=x['title'], collection=cond['collection_id'], percent=cond['percent'],
                titleName=x['title'])
        r.want(present=True, payHook=True, badges=True, flagOn=True)
        r.notes.append('reward: the title + the display plaque (Plaque_<collection>), paid once by a receipt + a '
                       'permanent marker; listed on inspect badges and the Chronicle (OB-G-27), drawn on the home '
                       'plaque wall (OB-G-25)')
        rows.append(r)
    for x in load(bible, G + 'Legendary_Journeys_4.json'):
        steps = []
        for s in x['steps']:
            steps.append(f'{s["kind"]}:{s["target"]}' + (f':{s["threshold_percent"]}' if 'threshold_percent' in s
                                                         else ''))
        r = Row('journey', x['id'])
        r.match(name=x['name'], region=x['id'].rsplit('.', 1)[1], steps=join(steps), titleName=x['reward']['title'],
                finale=x['finale_design'])
        r.want(present=True, unresolved='', titleStats='', payHook=True, finaleScene=True, flagOn=True)
        r.notes.append('power: reward power 0 = a stat-less Title cosmetic (titleStats empty)')
        r.notes.append('finale: the finale_design is shown as journal text; the scene itself is OB-G-26 (H)')
        rows.append(r)

    # ---- expedition ladders
    for x in load(bible, G + 'Expedition_Ladders_12.json'):
        m = re.search(r'complete (GDE\.DeepRoute\.\S+) with (\d+) distinct', x['objective'])
        r = Row('ladder', x['id'])
        r.match(name=x['name'], region=x['region'], ascensionMin=x['requirements']['ascension_min'],
                modifier=x['modifiers'][0], route=m.group(1), stagesNeeded=int(m.group(2)),
                titleName=x['reward']['title'], pool=x['reward']['pool'],
                additionalRolls=x['reward']['additional_rolls'])
        r.want(present=True, modifierOk=True, routeOk=True, poolOk=True, titleStats='', verifyHook=True,
               flagOn=True)
        r.checks.append(('modifier-window', lambda rt: isinstance(rt.get('modifierWindows'), int)
                         and rt['modifierWindows'] > 0, 'the region schedule never runs the ladder modifier in a '
                                                        'week, so the ladder can never count'))
        r.notes.append('modifier: counts only when the route starts inside its modifier window (one modifier per '
                       'region by the clock, [DEFAULT], G/ENDGAME.md)')
        r.notes.append('settle: ladder facts come from the map server that ran the expedition; a run settled on '
                       'another server pays no ladder (fail closed, OB-G-52, H)')
        rows.append(r)

    # ---- lineages and Paths
    lineages = load(bible, G + 'Lineages.json')
    for x in lineages:
        a = x['source_numeric_attributes']
        family = FAMILY.get(x['family'], x['family'])
        r = Row('lineage', x['name'], {'runtime': x['name'].replace(' ', '')})
        r.match(displayName=x['name'], family=family, rarity=x['rarity'], elementBonus=pct(a['Elemental damage bonus %']),
                secondary=LINEAGE_SECONDARY.get(a['Secondary attribute'], a['Secondary attribute']),
                secondaryValue=pct(a['Secondary %']), gameplayOdds=float(a['Gameplay rarity odds %']),
                premiumOdds=float(a['Premium rarity odds %']))
        if x['rarity'] == 'Divine':
            r.want(evolveTarget='')
        else:
            nxt = RARITIES[RARITIES.index(x['rarity']) + 1]
            r.want(targetFamily=family, targetRarity=nxt, targetRank=EVOLVE_RANK[nxt])
        r.want(present=True, lore=True, evolveHook=True, flagOn=True)
        r.notes.append('evolution: same family, one step, from the active lineage at Ascension I / II / III / V / VII '
                       '/ X (founder A1); the ceremony and the visual growth by rarity are OB-G-63 (H, art 0.5)')
        r.notes.append('lore: lore_candidate and art_cue_candidate are text only (Config/IdentityLore047, D02-D06); '
                       'the art cue waits for the 0.5 visual update (FA-0.47-08)')
        if family != x['family']:
            r.notes.append(f'family: the bible label "{x["family"]}" is runtime family {family} (one element stat)')
        rows.append(r)
    for x in load(bible, G + 'Paths.json'):
        a = x['source_attributes']
        kind, target = PATH_PRIMARY.get(a['Primary attribute'], ('?', a['Primary attribute']))
        r = Row('path', x['name'])
        r.match(primaryKind=kind, primaryTarget=target, level1=pct(a['Level 1 %']), level50=pct(a['Level 50 %']),
                secondary=PATH_SECONDARY.get(a['Secondary attribute'], a['Secondary attribute']),
                secondary50=pct(a['Level 50 secondary %']))
        r.want(present=True, lore=True, journey=True, flagOn=True)
        rows.append(r)

    # ---- endgame equipment projects (Chapter C records, G04 upgrade routes)
    for x in load(bible, C + 'Endgame_Equipment_Projects.json'):
        steps = {s['kind']: s['target_id'] for s in x['steps']}
        r = Row('endgameProject', x['id'], {'recipe': x['recipe_id']})
        r.match(recipeOutput=x['output_item_id'], recipeQuest=steps['regional_chronicle'])
        r.want(present=True, recipe=True, upgradeHook=True, flagOn=True)
        boss = steps['boss_material']
        r.checks.append(('boss-input', lambda rt, b=boss: b in rt.get('bossInput', '').split(','),
                         f'the recipe does not consume its boss material {boss}'))
        if x['output_item_id'] == 'GDE.Equipment.0079':
            r.want(upgrade=False)
            r.notes.append('broom: project 08 (a travel broom) stays recipe-only: brooms have no enhancement and are '
                           'not upgrade gear (G/ENDGAME.md)')
        else:
            r.want(upgrade=True, upgradeOutput=x['output_item_id'], upgradeRecipe=x['recipe_id'],
                   upgradeQuest=steps['regional_chronicle'], upgradeTrophy=boss)
            r.notes.append('upgrade: the masterwork upgrade route (Config/GearProjects) upgrades an owned tier-3 '
                           'piece in place into the bible output; bases, materials and gold [DEFAULT]')
        rows.append(r)

    # ---- runtime-only rows
    for rid in index['pathJourney']:
        r = Row('pathJourney', rid, {'origin': 'runtime'})
        path = rid.split('.', 1)[1]
        r.want(present=True, path=path, unresolved='', titleName=f'{path} Grandmaster', titleStats='', payHook=True,
               flagOn=True)
        r.notes.append('runtime: GDE-G06 Path-specific journey built from the Path, its Field Notes research, '
                       'mastery 10 / 25, the Oath prerequisite and the Grandmaster Oath (D); the bible quest reward '
                       'title "<Path> Grandmaster" paid once')
        rows.append(r)
    for rid in index['title']:
        r = Row('title', rid, {'origin': 'runtime'})
        r.want(present=True, registered=True, titleStats='', flagOn=True)
        r.checks.append(('granted', lambda rt: rt.get('grantedBy', '') != '', 'no live milestone, achievement or '
                                                                            'journey grants it'))
        r.notes.append('runtime: a Title cosmetic of Collections047.Titles (region-specific milestone titles, '
                       'founder 2026-12-04; journey titles), stat-less, granted only by its collection fact')
        rows.append(r)
    for rid in index['veteran']:
        r = Row('veteran', rid, {'origin': 'runtime'})
        r.want(present=True, veteran=True, factProduced=True, boardHook=True, flagOn=True)
        r.checks.append(('candidate', lambda rt: rt.get('condition') == 'Duty'
                         or (isinstance(rt.get('candidate'), int) and rt['candidate'] > 0),
                         'no R18 / D05 veteran candidate (or the quiet-server Watch duty) lists this template'))
        if '.Vet.Duty.' in rid:
            r.notes.append('duty: the quiet-server Watch variant (OB-G-49): one officer alone, a duty shift ended by '
                           'extraction after 300 s [DEFAULT]; never needs another player or a fake criminal')
        r.notes.append('runtime: a veteran variant of an existing Daily / Weekly kind (bible R18 / D05, G04); the '
                       'baseline reward of the same kind and cycle; offered only to a veteran with the flag on')
        rows.append(r)
    for rid in index['veteranCandidate']:
        r = Row('veteranCandidate', rid, {'origin': 'runtime'})
        r.want(present=True, flagOn=True)
        r.checks.append(('open', lambda rt: rt.get('open', '') == '', 'the candidate is not activated (its OB row '
                                                                       'owns the missing predicate)'))
        r.checks.append(('templates', lambda rt: rt.get('never') is True or rt.get('open', '') != ''
                         or (rt.get('templates', '') != '' and rt.get('templates') == rt.get('liveTemplates')),
                         'a listed template is not a live veteran contract'))
        r.notes.append('runtime: one of the eight R18 / D05 veteran aspirations (Config/Endgame047.VeteranCandidates)'
                       '; candidate 8 (practice) is never rewarded by design')
        rows.append(r)
    for rid in index['shardSource']:
        r = Row('shardSource', rid, {'origin': 'runtime'})
        r.want(present=True, grantHook=True, flagOn=True)
        if rid == 'Shards.Veteran':
            r.checks.append(('divine', lambda rt: isinstance(rt.get('divineWeeks'), int) and rt['divineWeeks'] <= 52,
                             'a Divine lineage is not earnable within a year after Ascension X (OB-G-47)'))
        r.notes.append('runtime: an earned Aether Shard source (OB-G-47 earnability; G/ENDGAME.md "Shards")')
        rows.append(r)
    for rid in index['dualRule']:
        r = Row('dualRule', rid, {'origin': 'runtime'})
        rule = DUAL.get(rid)
        r.want(present=True, flagOn=True)
        if rule:
            r.match(**rule[0])
            r.want(**rule[1])
            r.notes.append(f'runtime: {rule[2]}')
        if rid in ('Dual.ScoreWeight', 'Dual.ScoreShareCap'):
            r.checks.append(('bounded', lambda rt: 1 < rt.get('factorMin', 0) and rt.get('factorMax', 9) <= 1.25,
                             'a secondary does not raise power, or raises it above +25 %'))
        if rid in ('Dual.UnlockRank', 'Dual.Coefficient', 'Dual.SourcePrefix', 'Dual.ScoreWeight',
                   'Dual.ScoreShareCap', 'Dual.EarlyAccess'):
            r.checks.append(('consumer', lambda rt: rt.get('consumers', '') != '', 'no runtime code reads it'))
        rows.append(r)
    return rows


def evaluate(row):
    rt = row.runtime
    if row.bind.get('blocked'):
        for k, v in row.expect.items():
            if rt.get(k) != v:
                row.findings.append({'rule': f'expect:{k}', 'bible': v, 'runtime': rt.get(k)})
        if not row.findings:
            row.findings.append({'rule': 'accepted-blocked', 'note': FA09})
        return
    if rt.get('present') is False:
        row.findings.append({'rule': 'missing', 'bible': 'runtime record', 'runtime': 'none'})
        return
    for k, v in row.bible.items():
        # every bible field has a runtime fact of the same key (a missing fact is a mismatch)
        got = rt.get(k)
        if got != v and not (isinstance(v, (int, float)) and isinstance(got, (int, float))
                             and abs(got - v) < 1e-9):
            row.findings.append({'rule': f'match:{k}', 'bible': v, 'runtime': got})
    for k, v in row.expect.items():
        if rt.get(k) != v:
            row.findings.append({'rule': f'expect:{k}', 'bible': v, 'runtime': rt.get(k)})
    for rule, fn, msg in row.checks:
        if not fn(rt):
            row.findings.append({'rule': rule, 'note': msg})


def annotate(row):
    """Notes that need the runtime facts (documented adaptations, not findings)."""
    rt = row.runtime
    if row.family == 'mastery' and rt.get('adapted'):
        row.notes.append(f'adapted: FA-0.47-13 re-design against the real spell: bible modifiers kept as adapted.from '
                         f'({rt.get("bibleModifiers")}), runs {rt.get("modifiers")}: {rt.get("adaptedReason")} '
                         f'[DEFAULT] (G/MASTERY.md)')
    if row.family == 'masteryRecord' and rt.get('present') and rt.get('minRank') != rt.get('bibleMinRank'):
        row.notes.append(f'gate: FA-0.47-13 single-event re-gate (OB-G-15 / OB-G-16): minimum rank '
                         f'{rt.get("bibleMinRank")} -> {rt.get("minRank")}, trial count {rt.get("bibleCount")} -> '
                         f'{rt.get("count")}, one use counts {rt.get("useWeight")} [DEFAULT] (G/MASTERY.md)')


def classify(row):
    """Attach an OB row to each finding, or leave it unmapped (the run fails)."""
    rt = row.runtime
    for f in row.findings:
        rule = f['rule']
        ob = KNOWN.get((row.family, rule))
        if row.family == 'collectionEntry' and rule == 'expect:live' and rt.get('sourcePending') is True:
            # OB-G-24: a relic whose acquisition source is still pending (outside the denominator until it binds)
            ob = 'OB-G-24'
            f['note'] = 'its acquisition source is pending (item template sourcePending)'
        if row.family == 'veteranCandidate' and rule == 'open' and rt.get('open', '').startswith('OB-'):
            ob = rt['open']
        if row.family == 'dualRule' and row.id == 'Dual.EarlyAccess' and rule == 'expect:flagOn':
            # A24: the Monetization flag stays off even in the intended configuration
            ob = 'OB-G-66'
            f['note'] = 'mock only: the Monetization flag is off in the Gameplay profile (A24 release gate)'
        f['ob'] = ob


def status_of(row, bench_text):
    rt = row.runtime
    if row.bind.get('blocked'):
        if all(f['rule'] == 'accepted-blocked' for f in row.findings):
            return 'ACCEPTED_BLOCKED'
        return 'OPEN'
    if rt.get('present') is False:
        return 'OPEN'
    if row.findings or rt.get('flagOn') is not True:
        return 'IMPLEMENTED'
    if bench_text and names(bench_text, row.id):
        return 'RUNTIME_VERIFIED'
    return 'INTEGRATED'


def names(text, rid):
    """Does `text` name `rid` as a whole id (GDE.Mastery.Fireball is not named by GDE.Mastery.Fireball.A)?"""
    return re.search(r'(?<![\w.])' + re.escape(rid) + r'(?![\w]|\.\w)', text) is not None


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
        subprocess.run([args.lune, 'run', 'tools/audit/g047_catalogue', 'index', str(idx)], cwd=repo, check=True,
                       capture_output=True)
        index = json.loads(idx.read_text(encoding='utf-8'))
        rows = build(args.bible, index)
        req = Path(scratch) / 'requests.json'
        req.write_text(json.dumps({'rows': [{'family': r.family, 'id': r.id, 'bind': r.bind} for r in rows]}),
                       encoding='utf-8')
        out = Path(scratch) / 'facts.json'
        subprocess.run([args.lune, 'run', 'tools/audit/g047_catalogue', 'facts', str(req), str(out)], cwd=repo,
                       check=True, capture_output=True)
        facts = json.loads(out.read_text(encoding='utf-8'))['rows']
    assert len(facts) == len(rows)
    bench_files = sorted((repo / 'docs/audits/0.47/runtime').glob(BENCH + '*'))
    bench_text = ''.join(p.read_text(encoding='utf-8') for p in bench_files)
    obs = obligations(repo)
    for r, f in zip(rows, facts):
        assert f['family'] == r.family and f['id'] == r.id
        r.runtime = f['runtime']
        evaluate(r)
        annotate(r)
        classify(r)
    named = {(r.family, r.id) for r in rows}
    extra = [f'{fam}:{i}' for fam, ids in index.items() for i in ids if (fam, i) not in named]
    unmapped = [(r.family, r.id, f) for r in rows for f in r.findings if not f.get('ob')]
    missing_ob = sorted({f['ob'] for r in rows for f in r.findings if f.get('ob') and f['ob'] not in obs})
    blocked_ob = sorted({f['ob'] for r in rows for f in r.findings if f['rule'] == 'accepted-blocked'
                         and not obs.get(f['ob'], '').startswith('ACCEPTED_BLOCKED')})
    fixture = []
    for r in rows:
        fixture.append(OrderedDict([
            ('family', r.family), ('id', r.id), ('bind', r.bind), ('bible', r.bible), ('expect', r.expect),
            ('runtime', r.runtime), ('findings', r.findings), ('notes', r.notes),
            ('status', status_of(r, bench_text)),
        ]))
    # one row per line (reviewable diffs)
    body = ',\n'.join(json.dumps(row, ensure_ascii=False, separators=(',', ':')) for row in fixture)
    (repo / FIXTURE).write_text('{"version":1,"bibleCounts":' + json.dumps(BIBLE_COUNTS) + ',"extra":'
                                + json.dumps(extra) + ',"rows":[\n' + body + '\n]}\n', encoding='utf-8',
                                newline='\n')
    report(repo, rows, fixture, extra, obs, [p.name for p in bench_files])
    print(f'{len(rows)} rows; findings {sum(len(r.findings) for r in rows)}; unmapped {len(unmapped)}; '
          f'runtime-only {len(extra)}; unknown OB {missing_ob}; blocked OB not ACCEPTED_BLOCKED {blocked_ob}')
    for fam, rid, f in unmapped[:80]:
        print('  UNMAPPED', fam, rid, f)
    for e in extra[:40]:
        print('  RUNTIME-ONLY', e)
    return 1 if unmapped or extra or missing_ob or blocked_ob else 0


def cell(v):
    s = str(v)
    return s.replace('|', '\\|').replace('\n', ' ')


STATUSES = ('OPEN', 'IMPLEMENTED', 'INTEGRATED', 'RUNTIME_VERIFIED', 'ACCEPTED_BLOCKED')


def report(repo, rows, fixture, extra, obs, bench_files):
    by_fam = OrderedDict((f, []) for f in FAMILIES)
    for r, fx in zip(rows, fixture):
        by_fam[r.family].append((r, fx['status']))
    lines = [
        '# 0.47 Chapter G: full catalogue audit (FA-0.47-03)',
        '',
        'GENERATED by `tools/audit/g047_catalogue.py` (do not edit; re-run it, see "Reproduce" below).',
        'Every bible record of the Chapter G catalogue (and the Chapter C endgame projects G04 completed) is',
        'compared bible source -> runtime config -> runtime consumer binding. Runtime-only rows (Path journeys,',
        'titles, veteran contracts, shard sources, dual-lineage rules) are listed with their reason. Fixture:',
        '`tests/fixtures/Catalogue047G.json`; `tests/Catalogue047G.spec.luau` recomputes every row\'s runtime facts',
        'on each check, so the audit re-runs with the suite and fails on any unaudited drift.',
        '',
        'Status levels (FA-0.47-03): `OPEN` (no runtime record), `IMPLEMENTED` (record exists; a binding is',
        'missing and registered in `OBLIGATIONS.md`, or its flag is not in the Gameplay profile), `INTEGRATED`',
        '(record + every binding + flag on in the Gameplay profile; the tool\'s rule, not a runtime claim),',
        '`RUNTIME_VERIFIED` (INTEGRATED and a `runtime/G-BENCH-*` record names the id), `ACCEPTED_BLOCKED`',
        '(founder FA-0.47-09 fishing: never built, no substitute, with its ACCEPTED_BLOCKED OB row). `ACCEPTED` is',
        'never self-issued.',
        '',
        'G-BENCH records read at generation: ' + (', '.join(f'`{n}`' for n in bench_files) if bench_files
                                                  else 'none yet') + '.',
        '',
        '## Summary',
        '',
        '| Family | Records | OPEN | IMPLEMENTED | INTEGRATED | RUNTIME_VERIFIED | ACCEPTED_BLOCKED | Findings | '
        'Obligations |',
        '|---|---|---|---|---|---|---|---|---|',
    ]
    total = Counter()
    for fam, entries in by_fam.items():
        c = Counter(s for _, s in entries)
        nf = sum(len(r.findings) for r, _ in entries)
        ob = sorted({f['ob'] for r, _ in entries for f in r.findings if f.get('ob')})
        lines.append(f'| {FAMILIES[fam]} | {len(entries)} | ' + ' | '.join(str(c[s]) for s in STATUSES)
                     + f' | {nf} | {", ".join(ob) or "-"} |')
        total.update(c)
        total['records'] += len(entries)
        total['findings'] += nf
    lines.append(f'| **All** | {total["records"]} | ' + ' | '.join(str(total[s]) for s in STATUSES)
                 + f' | {total["findings"]} | |')
    lines += ['', f'Runtime records that no catalogue row names: {len(extra)}' + (
        ' (' + ', '.join(extra) + ')' if extra else '.'), '']
    lines += ['## Findings', '',
              "Every finding is registered: its OB row (and that row's status) in `OBLIGATIONS.md`. One line per",
              'rule; the per-entity list is in "Per-family detail" and in the fixture.', '',
              '| Family | Rule | Count | What | Ids | OB (status) |', '|---|---|---|---|---|---|']
    groups = OrderedDict()
    for fam, entries in by_fam.items():
        for r, _ in entries:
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
    for fam, entries in by_fam.items():
        for r, _ in entries:
            for n in r.notes:
                interp.setdefault((fam, n.split(':', 1)[0]), []).append((r.id, n))
    lines += ['', '## Documented interpretations (not findings)', '',
              'Deliberate, documented adaptations of a bible field (founder authority or a recorded `[DEFAULT]`).',
              'They are listed so that nothing deviates silently.', '']
    for (fam, kind), entries in interp.items():
        lines.append(f'- **{fam} / {kind}** ({len(entries)}): ' + '; '.join(
            f'`{rid}`: {cell(n.split(":", 1)[1].strip())}' for rid, n in entries[:3]) + (
            f'; ... (+{len(entries) - 3}, see the fixture `notes`)' if len(entries) > 3 else ''))
    lines += [''] + NOTES.strip('\n').split('\n') + ['']
    lines += ['', '## Per-family detail', '']
    for fam, entries in by_fam.items():
        lines += [f'### {FAMILIES[fam]} ({len(entries)})', '',
                  'Checked: ' + CHECKED.get(fam, ''), '',
                  '| Id | Status | Findings |', '|---|---|---|']
        for r, s in entries:
            fs = '; '.join(f['rule'] for f in r.findings) or '-'
            lines.append(f'| `{r.id}` | {s} | {fs} |')
        lines.append('')
    (repo / REPORT).write_text('\n'.join(lines), encoding='utf-8', newline='\n')


NOTES = """
## How to read this audit

- **Three-way check.** Every row holds the bible values that must hold at runtime (`bible`), the runtime facts
  computed from the loaded config and its consumers (`runtime`), the expectations (`expect`) and the findings.
  `bible` keys starting with `bible` (`bibleMinRank`, `bibleCount`, `bibleModifiers`) compare the bible with the
  value the runtime keeps as the authored source of an FA-0.47-13 adaptation (`adapted.from` / `adapted.minRank`).
- **Behaviour is pinned by the lane specs**, not re-implemented here: mastery XP, trials, equip and variants
  (`Mastery047G`, `MasteryAdapt047G`), collections, achievements and journeys (`Collections047G`), ladders, veteran
  contracts, shards and projects (`Endgame047G`), seams (`Seams047G`), identity, evolution and Path journeys
  (`Identity047G`), dual lineage (`Dual047G`). This audit checks that every catalogue record is bound to those
  systems.
- **Consumer bindings.** A mastery choice is live when `MasteryRules.effective` gives its real spell a different
  definition and ProgressExtrasService registers that resolver with SpellService (the cast pipeline reads it). A
  collection entry is live when its journal record (Grimoire item / furniture right / Atlas secret / Bestiary
  entry) can exist today. A title, achievement or journey is paid by RegionalCollectionService from its fact.
  A ladder needs its expedition modifier, deep route and pool in the runtime and EndgameService's verification on
  the route's settlement. A lineage's evolution target resolves through `LineageEvolution.nextOf`.
- **Fishing (FA-0.47-09).** The 4 Fish collections, their 16 species entries and the 4 Fish achievements are
  ACCEPTED_BLOCKED: their facts prove no template, record, source, title or live entry exists.

## Fixed by this audit

- None needed: no finding was a small code bug. Every finding maps to an existing OB-G row; no new row was raised
  (the next free id stays OB-G-80).

## Obligation rows used

- **OB-G-17** (0.5 art): the rank-6 masterwork look (`art_variation`) of all 128 mastery records is recorded as
  `artName` and drawn by nothing.
- **OB-G-21** (ACCEPTED_BLOCKED, FA-0.47-09): the Fish collections, entries and achievements.
- **OB-G-24** (H): the 5 relic entries whose acquisition source is still pending.
- **OB-G-26** (H): the legendary journeys' finale scenes (`finale_design` shown as text).
- **OB-G-46** (H): veteran candidate 7 (repeated-loss recovery) needs a save field.
- **OB-G-66** (mock; live gated by A24): the dual-lineage early access is a mock entitlement; the Monetization
  flag stays off.
- Referenced in notes, not findings: OB-G-02 / 04 (superseded modifiers, variants), OB-G-15 / 16 (single-event
  re-gates, Watch), OB-G-18 (site trials in Studio), OB-G-25 / 27 (plaques, badges), OB-G-47 (shard
  earnability), OB-G-52 (ladder facts on another server), OB-G-63 (evolution ceremony), OB-G-65 (dual term).

## Reproduce

```
rojo sourcemap default.project.json -o sourcemap.json
python -I -X utf8 tools/audit/g047_catalogue.py --bible <bible root> --lune <shared-toolchain>/lune.exe
```
Also run by `tools/audit/regen047.py` (after the G generators `collections047.py`, `mastery047.py`,
`identity047.py`). Exit 1 = a finding with no OB row, a runtime record no catalogue row names, an OB id missing
from the register, or a blocked row whose OB row is not ACCEPTED_BLOCKED. `tests/Catalogue047G.spec.luau` fails
until the audit is re-run after any change to the audited config. RUNTIME_VERIFIED needs a
`docs/audits/0.47/runtime/G-BENCH-*` record naming the id (whole-id match): re-run the generator after adding one.
"""


CHECKED = {
    'masteryRecord': 'spell, school, minimum rank (bible = `adapted.minRank` when re-gated), trial text, site or '
                     'region, trial count, art name, 2 choices = bible; the spell exists; Watch records are the '
                     'Issued Police spells; a site trial\'s site stands in its region; ProgressExtrasService counts '
                     'the trial there; the masterwork art is drawn (OB-G-17); flags SpellMastery047 + '
                     'ProgressExtras (+ Exploration047 / AuthoredWorld for a site trial).',
    'mastery': 'record, name, letter, modifiers (bible = `adapted.from` when adapted), superseded modifiers, '
               'variant text, trade-off = bible; live or adapted (never blocked); a variant has its handler; the '
               'effective definition differs from the base spell; SpellService resolver registered; Watch gate; '
               'flags.',
    'collection': 'name, region, kind, entries, milestone percents = bible; milestone names (region-prefixed 25 / '
                  '50 %); 3 registered titles; 100 % plaque; live entries > 0; RegionalCollectionService pays and '
                  'HouseService draws plaques; Fish ACCEPTED_BLOCKED.',
    'collectionEntry': 'listed in its collection; runtime kind (item / furniture / secret / bestiary) matches the '
                       'collection kind; journal record key; live (record can exist: Grimoire entry or furniture '
                       'quest right); flag; Fish ACCEPTED_BLOCKED (no template, no record, no source).',
    'achievement': 'title, collection, percent = bible; title cosmetic; paid with the plaque; inspect badges / '
                   'Chronicle; Fish ACCEPTED_BLOCKED.',
    'journey': 'name, region, steps, title, finale text = bible; every step names a runtime fact; stat-less title; '
               'paid once; finale scene (OB-G-26).',
    'ladder': 'name, region, Ascension minimum, modifier, route, distinct stages, title, pool, extra rolls = bible; '
              'modifier and route in the region, pool exists, stat-less title, EndgameService verifies it on the '
              'route settlement; flags Endgame047 + DeepExpeditions + ExpeditionModifiers + Ascension.',
    'lineage': 'name, family, rarity, element bonus, secondary stat and value, gameplay / premium odds = bible; '
               'evolution target = same family, next rarity, founder A1 rank (none for Divine); lore + art cue text; '
               'IdentityService previews it; flags Identities + Identity047.',
    'path': 'primary kind / target, level 1 / 50, secondary stat / level 50 = bible; lore + use text; its Path '
            'journey exists; flag Identities.',
    'endgameProject': 'recipe output and chronicle = the C bible; the recipe consumes the boss material; the upgrade '
                      'route has the same output, recipe, chronicle and boss component (08 broom: recipe only); '
                      'GearProjectService reads it; flag GearProgression.',
    'pathJourney': 'every research / quest step resolves; title "<Path> Grandmaster", stat-less; IdentityService '
                   'pays it; flags.',
    'title': 'a registered stat-less Title cosmetic with the configured name; granted by a live milestone, '
             'achievement or journey; flag.',
    'veteran': 'a veteran template; EndgameRules produces its qualified fact; listed by a veteran candidate; board '
               'and fact source wired; flags Endgame047 + Contracts.',
    'veteranCandidate': 'its templates are live veteran contracts, or its OB row (candidate 7, OB-G-46), or '
                        'never rewarded (candidate 8).',
    'shardSource': 'amount configured and granted by its service; the veteran source keeps a Divine lineage '
                   'earnable within 52 weeks after Ascension X; flags.',
    'dualRule': 'the founder value (rank V, x 0.5, primary 100 %, 2058 different-family pairs, binary disabled, '
                'mock early access) and its behaviour over every lineage / pair; the [DEFAULT] dual term keeps '
                'every secondary between +0 % and +25 %; a runtime consumer reads it; flags (Monetization for the '
                'early access).',
}


if __name__ == '__main__':
    sys.exit(main())
