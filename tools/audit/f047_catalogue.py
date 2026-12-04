"""0.47 Chapter F full catalogue audit (founder FA-0.47-03; also FA-0.47-02 / 05 / 06 / 09 / 10 / 11).

    rojo sourcemap default.project.json -o sourcemap.json
    python -I -X utf8 tools/audit/f047_catalogue.py --bible <bible root> --lune <lune(.exe)> [--repo .]

Same design as tools/audit/e047_catalogue.py. For EVERY record of the Chapter F
catalogue (Recipes_201, Research_100, Research_Lore_Entries, Quest_Craft_21,
Gather_Nodes, Material_Service_Sinks, Restoration_Profiles_40,
Gardening_Profiles, Profession_Tracks_8, Property_Rooms_7,
Architectural_Finishes_16, Public_Station_Bindings_12, Fishing_16_New_Species,
the F item templates and curated furniture, the 40 GDE.Site.<R>.HOME.* briefs,
plus the B work sources and A school projects F binds) this compares three
things:

  bible source   the authoritative record (bible JSON, read as data only)
  runtime config the record the game loads (tests/lib/Catalogue047F.luau
                 computes its facts through Lune: tools/audit/f047_catalogue.luau)
  consumer       the runtime binding that makes it live (craftable at the home
                 facility FA-0.47-11, every input / output obtainable,
                 research target resolves, node / desk / bench stands at its built
                 site, profession xp hook called, booth handled by a client window,
                 flag in the Gameplay profile ...), also a fact

and writes
  tests/fixtures/Catalogue047F.json   one row per entity (bible fields, the
                 runtime facts, expectations, findings, OB row, status)
  docs/audits/0.47/F/CATALOGUE_AUDIT.md  summary per family + findings

tests/Catalogue047F.spec.luau recomputes every row's runtime facts on each
check: any config change that is not re-audited fails the suite.

Status (FA-0.47-03; never ACCEPTED here):
  OPEN              no runtime record
  IMPLEMENTED       runtime record, but a binding is missing (a finding with its
                    OBLIGATIONS.md row), or its flag is not in the Gameplay profile
  INTEGRATED        record + every binding + flag on in the Gameplay profile
  RUNTIME_VERIFIED  INTEGRATED and a docs/audits/0.47/runtime/F-BENCH-* record
                    names the id (read when the generator runs)
  ACCEPTED_BLOCKED  founder FA-0.47-09 (fishing stays retired) or FA-0.47-11 (the
                    public neighborhood facilities were removed: the 12 public
                    station bindings and the HOME.3 / 4 / 5 / 9 briefs): never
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

A = 'Chapters/0.47A_Core_Combat_and_Spell_Progression/Data/'
B = 'Chapters/0.47B_Expeditions_Loot_and_Extraction/Data/'
C = 'Chapters/0.47C_Equipment_and_Economy/Data/'
D = 'Chapters/0.47D_Quests_NPCs_and_Exploration/Data/'
F = 'Chapters/0.47F_Housing_Crafting_and_Research/Data/'
FIXTURE = 'tests/fixtures/Catalogue047F.json'
REPORT = 'docs/audits/0.47/F/CATALOGUE_AUDIT.md'
RESONATOR = 'GDE.Item.HorizonLockResonatorChip'  # OB-F-50: its commission source is Chapter G
STRIP = 'GDE.Item.ThermalWitnessStrip'  # research specimen record (OB-F-24)
FA11 = 'FA-0.47-11'  # house ownership unlocks crafting / gardening / research / restoration
FA11_REASON = 'public facility removed by founder FA-0.47-11'
REMOVED_BRIEFS = {3: 'Community workshop', 4: 'Reading room', 5: 'Public garden', 9: 'Maintenance court'}

FAMILIES = OrderedDict([
    ('recipe', 'Recipes (Recipes_201 + 12 canonical extras + 28 boss forges)'),
    ('research', 'Research (Research_100 + the 57 A school projects)'),
    ('lore', 'Research lore entries'),
    ('questCraft', 'Quest crafts (Quest_Craft_21)'),
    ('gatherNode', 'Gather nodes'),
    ('workSource', 'Work / gather sources (B Special_Acquisition_80)'),
    ('sink', 'Material service sinks'),
    ('restoration', 'Restoration profiles'),
    ('garden', 'Gardening profiles'),
    ('profession', 'Profession tracks'),
    ('room', 'Property rooms'),
    ('finish', 'Architectural finishes'),
    ('publicStation', 'Public station bindings'),
    ('fishing', 'Fishing new species'),
    ('item', 'F item templates (Crafted047F) + F-named baits'),
    ('furniture', 'Curated furniture (Furniture047)'),
    ('homeBrief', 'Neighborhood site briefs (HOME.1-10)'),
])

# the bible record count of each family (pinned by the spec: rows whose bind.origin
# is a bible origin; runtime-only rows (extras, forges) are not bible records)
BIBLE_COUNTS = OrderedDict([
    ('recipe', 201), ('research', 157), ('lore', 13), ('questCraft', 21), ('gatherNode', 143), ('workSource', 26),
    ('sink', 203), ('restoration', 40), ('garden', 6), ('profession', 8), ('room', 6), ('finish', 16),
    ('publicStation', 12), ('fishing', 16), ('item', 162), ('furniture', 220), ('homeBrief', 40),
])

# Findings that an existing (or new) OBLIGATIONS.md row covers. key = (family, rule)
# -> OB id. A finding whose (family, rule) is not here fails the run.
KNOWN = {
    ('recipe', 'accepted-blocked'): 'OB-F-26',
    ('item', 'accepted-blocked'): 'OB-F-26',
    ('research', 'accepted-blocked'): 'OB-F-41',
    ('profession', 'accepted-blocked'): 'OB-F-53',
    ('fishing', 'accepted-blocked'): 'OB-F-53',
    ('profession', 'rank-service'): 'OB-F-51',
    ('publicStation', 'accepted-blocked'): 'OB-F-61',
    ('homeBrief', 'accepted-blocked'): 'OB-F-61',
}

# the 12 canonical recipes the bible does not list (docs/audits/0.47/F/RECIPES.md §1)
EXTRAS = OrderedDict([
    ('StarforgedMeteor', 'the 0.46 Meteor tome craft (FD46-04 benchmark, unchanged)'),
    ('BookcaseBlueprint', '0.46 furniture blueprint: the 0.46 furniture unlock route'),
    ('OakTableBlueprint', '0.46 furniture blueprint: the 0.46 furniture unlock route'),
    ('PlanterBlueprint', '0.46 furniture blueprint: the 0.46 furniture unlock route'),
    ('TapestryBlueprint', '0.46 furniture blueprint: the 0.46 furniture unlock route'),
    ('FrostLanternBlueprint', '0.46 furniture blueprint: the 0.46 furniture unlock route'),
    ('DriedHerbScrolls', '0.46 Community Hall facility (DryingRack): the canonical item at a better rate'),
    ('GasketCharges', '0.46 Community Hall facility (GasketBench): the canonical item at a better rate'),
    ('SealedMendPlate', '0.46 Community Hall facility (GasketBench): the canonical item at a better rate'),
    ('ColdBoundDraughts', '0.46 Community Hall facility (ColdBinding): the canonical item at a better rate'),
    ('BrassLockpicks', '0.46 Community Hall facility (BrassBench): the canonical item at a better rate'),
    ('AnchorWardStone', '0.46 Community Hall facility (BrassBench): the canonical item at a better rate'),
])

FURNITURE_SOURCE = {'loot': 'loot', 'craft': 'craft', 'quest_reward': 'quest', 'special_source': 'special'}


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


def legacy_pairs(text, sep, eq):
    """'Metal = 2, Essence = 1' / 'Val_A:2;Val_B:1' -> sorted 'k=v,k=v'."""
    out = {}
    for part in filter(None, (p.strip() for p in (text or '').split(sep))):
        k, v = (s.strip() for s in part.split(eq))
        out[k] = out.get(k, 0) + int(v)
    return pairs(out)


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


def inputs_of(x):
    mats = {}
    vals = {}
    for i in x['inputs']:
        if 'legacy_material_id' in i:
            mats[i['legacy_material_id']] = mats.get(i['legacy_material_id'], 0) + i['quantity']
        else:
            vals[i['item_id']] = vals.get(i['item_id'], 0) + i['quantity']
    return mats, vals


def source_checks(r, what):
    r.checks.append(('input-source', lambda rt: rt.get('pendingInputs', '') == '',
                     f'an input has no live source yet, so the {what} waits'))


def build(bible, index):
    rows = []
    items = {x['id']: x for x in load(bible, C + 'Items_1500.json')}
    baits = {i for i, x in items.items() if (x.get('effect') or {}).get('kind') == 'fish_attempt'}
    recipes = load(bible, F + 'Recipes_201.json')
    recipe_by_id = {x['id']: x for x in recipes}
    research = load(bible, F + 'Research_100.json')

    # ---- recipes
    bait_recipes = set()
    for x in recipes:
        if 'legacy_reference' in x:
            lr = x['legacy_reference']
            r = Row('recipe', x['id'], {'origin': 'legacy'})
            r.match(output=lr['output_id'], count=int(lr['count']), where=lr['station'], gold=int(lr['gold'] or 0),
                    workshopLevel=int(lr['workshop_level'] or 0), materials=legacy_pairs(lr['materials'], ',', '='),
                    valuables=legacy_pairs(lr['valuables'], ',', '='))
            r.want(present=True, stationOk=True, outputTemplate=True, outputLive=True, pendingInputs='',
                   publicFields='', flagOn=True)
            r.notes.append('legacy: inherited 0.46 recipe kept exactly (home / Tavern / Community Hall facility; '
                           'Tavern basic instant crafting M8.22 is its no-property route)')
            rows.append(r)
            continue
        if x['output_item_id'] in baits:
            bait_recipes.add(x['id'])
            r = Row('recipe', x['id'], {'origin': 'bible', 'blocked': True})
            r.bible['output'] = x['output_item_id']
            r.want(blocked=True, recipe=False, outputTemplate=False)
            rows.append(r)
            continue
        req = x['requirements']
        mats, vals = inputs_of(x)
        inscription = 'output_spell_id' in x
        r = Row('recipe', x['id'], {'origin': 'bible', 'inscription': inscription})
        r.match(output=x['output_item_id'], count=x['output_count'], where=x['station'], tier=x['station_tier'],
                facilityTier=x['station_tier'], materials=pairs(mats), valuables=pairs(vals),
                gold=x['gold_fee_candidate'], research=req.get('research_id', ''),
                regionTier=req.get('region_tier', ''), boss=req.get('boss_id', ''), quest=req.get('quest_id', ''))
        if inscription:
            r.match(spell=x['output_spell_id'], starter=req['prior_starter_knowledge'],
                    firstGold=x['first_learning_gold_fee_candidate'],
                    knownGold=x['known_replacement_gold_fee_candidate'])
        r.want(present=True, publicFields='', homeFacility=True, regional=False, stationOk=True,
               outputTemplate=True, researchOk=True, bossOk=True, questOk=True, overflow=True, flagOn=True)
        station = x['public_station_id']
        r.bible['publicStationBible'] = station
        r.notes.append(f'overridden: the bible public_station_id {station} / public_fallback is overridden by founder '
                       f'FA-0.47-11 (the public stations were removed): made only at the home {x["station"]} at '
                       f'facility tier {x["station_tier"]}')
        r.notes.append(f'duration: bible {x["duration_seconds"]} s; the approved 0.46 M8.22 job lengths govern '
                       f'(Crafting.TimedSeconds)')
        if x['station'] == 'Workshop' and x['station_tier'] >= 3:
            r.notes.append('workshopLevel: 2 for a tier 3-4 Workshop recipe [DEFAULT] (the 0.46 Meteor rule)')
        r.checks.append(('output-live', lambda rt: rt.get('outputLive') is True,
                         'the output has no live source (a recipe input waits for its source)'))
        source_checks(r, 'recipe')
        rows.append(r)
    bible_recipes = set(recipe_by_id)
    for rid in index['recipe']:
        if rid in bible_recipes:
            continue
        if rid in EXTRAS:
            r = Row('recipe', rid, {'origin': 'extra'})
            r.want(present=True, stationOk=True, outputTemplate=True, outputLive=True, pendingInputs='',
                   publicFields='', flagOn=True)
            r.notes.append(f'extra: canonical recipe the bible does not list, kept for its distinct use: {EXTRAS[rid]}')
            rows.append(r)
        elif rid.startswith('BossForge_'):
            r = Row('recipe', rid, {'origin': 'forge'})
            r.want(present=True, stationOk=True, outputTemplate=True, outputLive=True, pendingInputs='',
                   publicFields='', homeFacility=True, forgeOk=True, bossOk=True, overflow=True, flagOn=True)
            r.checks.append(('forge-output', lambda rt: rt.get('outputKind') in ('Wand', 'Armor')
                             and rt.get('output', '').startswith('GDE.Boss.'),
                             'boss forge does not make its boss signature piece'))
            r.notes.append('forge: runtime-only FA-0.47-06 exclusive sink of a boss material with no bible recipe '
                           '(H / S / M Cores and Plates, A Plates): [DEFAULT] inputs, fee = Witness attunement gold, '
                           'output = that boss\'s Focus / Wardcoat (F/RECIPES.md §4)')
            rows.append(r)

    # ---- research (+ lore)
    lore_targets = {}
    for x in research:
        if 'legacy_reference' in x:
            lr = x['legacy_reference']
            r = Row('research', x['id'], {'origin': 'legacy'})
            out = lr['output'].split('=')
            # the 0.46 name adds a slot hint ("Third Circle (3rd spell slot)"); inherited ids and names are kept
            r.checks.append(('name', lambda rt, n=lr['display_name']: rt.get('name', '').startswith(n),
                             f'name is not the bible "{lr["display_name"]}"'))
            r.match(minHouseTier=int(lr['facility_tier']), gold=int(lr['gold']),
                    seconds=int(lr['duration_seconds']), valuables=legacy_pairs(lr['valuables'], ';', ':'))
            if out[0] == 'unlocksItem':
                r.match(unlocksItem=out[1])
            else:
                r.match(unlocksSpellSlots=int(out[1]))
            r.want(present=True, unlocksItemOk=True, pendingInputs='', publicFields='', flagOn=True)
            r.notes.append('legacy: inherited 0.46 research kept exactly (home Arcane Library; a tier 1-2 spell is '
                           'also public study at the Tavern School Archive, FA-0.47-10)')
            rows.append(r)
            continue
        target = x['unlock']['target_id']
        if x['unlock']['kind'] == 'recipe_knowledge' and target in bait_recipes:
            r = Row('research', x['id'], {'origin': 'bible', 'blocked': True})
            r.bible['unlockTarget'] = target
            r.want(blocked=True, research=False, recipe=False, outputTemplate=False)
            rows.append(r)
            continue
        tier = x['facility_tier']
        r = Row('research', x['id'], {'origin': 'bible'})
        vals = {}
        for i in x['inputs']:
            vals[i['item_id']] = vals.get(i['item_id'], 0) + i['quantity']
        if 'GDE.Item.CryostaticSalt' in vals:
            vals[STRIP] = 1
            r.notes.append(f'strip: + 1 {STRIP} joins every Cryostatic Salt study, its bible use "record whether a '
                           f'research specimen kept its temperature band" [DEFAULT] (F/RESEARCH.md)')
        r.match(name=x['name'], minHouseTier=tier, gold=x['gold_fee_candidate'], seconds=x['duration_seconds'],
                valuables=pairs(vals), unlockKind=x['unlock']['kind'], unlockTarget=target, region=x['region'],
                district=x['district_id'], site=x['site_id'], observation=x['experiment']['field_observation'],
                story=x['lore'])
        r.want(present=True, publicFields='', targetOk=True, siteBuilt=True, recordStone=True, labGate=tier >= 3,
               flagOn=True)
        if tier <= 2:
            r.notes.append(f'overridden: the bible tier <= 2 public research (SP.Public.{x["region"]}.Research, '
                           f'FA-0.47-10) is overridden by founder FA-0.47-11: home Arcane Library only')
        if target.startswith('GDE.Lore.'):
            r.want(lore=target)
            lore_targets[target] = x['id']
        source_checks(r, 'research')
        rows.append(r)
    for x in load(bible, A + 'New_Spell_Research_57.json'):
        r = Row('research', x['id'], {'origin': 'school'})
        tier = x['facility_tier']
        r.match(minHouseTier=tier, unlocksItem=x['unlocks_item_id'])
        r.want(present=True, unlocksItemOk=True, pendingInputs='', archive='public' if tier <= 2 else 'home',
               flagOn=True)
        r.bible['goldCandidate'] = x['gold_fee_candidate']
        r.bible['secondsCandidate'] = x['duration_seconds']
        r.bible['publicStationBible'] = x['public_station_id']
        r.notes.append(f'school: A school project; gold / time are the Chapter A [DEFAULT] (Config/Research: T2 '
                       f'1.2k / 40 min, T3 4k / 2.5 h, T4 12k / 7 h) for the bible candidates {x["gold_fee_candidate"]} '
                       f'g / {x["duration_seconds"]} s')
        r.notes.append(f'archive: the public route is the Tavern School Archive for tier <= 2 (FA-0.47-10, OB-F-42) '
                       f'instead of the bible {x["public_station_id"]}; tier 3-4 = home Arcane Library')
        rows.append(r)
    for x in load(bible, F + 'Research_Lore_Entries.json'):
        r = Row('lore', x['id'])
        r.match(title=x['title'], text=x['text'], source=x['source'])
        r.want(present=True, sourceBuilt=True, sourceTarget=x['id'], chapter='Chronicles', flagOn=True)
        rows.append(r)

    # ---- quest crafts
    for x in load(bible, F + 'Quest_Craft_21.json'):
        r = Row('questCraft', x['id'], {'quest': x['quest_id']})
        anchors = join(a.strip() for a in x['anchor_ids'].split(';') if a.strip())
        r.match(quest=x['quest_id'], binding=x['recipe_binding'], count=int(x['requirement_count']), anchors=anchors)
        r.want(present=True, catalogQuest=True, catalogAnchors=anchors, consumer=True, flagOn=True)
        r.notes.append('input: the bible candidate_inputs is the quest-supplied custody packet `input` '
                       '(F/RECIPES.md §6); made at the quest anchors (public work bays), never an inventory item')
        rows.append(r)

    # ---- gathering
    for x in load(bible, F + 'Gather_Nodes.json'):
        r = Row('gatherNode', x['id'])
        r.match(item=x['item_id'], district=x['district_id'], site=x['site_id'], respawn=x['respawn_seconds'],
                quantity=x['quantity'])
        r.want(present=True, siteBuilt=True, roomBuilt=True, itemTemplate=True, itemLive=True, xpHook=True,
               flagOn=True)
        rows.append(r)
    for x in load(bible, B + 'Special_Acquisition_80.json'):
        if x['source_kind'] != 'work_or_gather':
            continue
        r = Row('workSource', x['trigger_id'], {'source': x['id']})
        r.match(source=x['id'], item=x['item_id'], district=x['district_id'], site=x['site_id'],
                quantity=x['quantity'])
        r.want(present=True, siteBuilt=True, roomBuilt=True, itemTemplate=True, itemLive=True, xpHook=True,
               flagOn=True)
        rows.append(r)

    # ---- sinks, restoration, gardens, professions
    for x in load(bible, F + 'Material_Service_Sinks.json'):
        r = Row('sink', x['id'], {'otherUses': x['other_uses']})
        out = x['output']
        r.match(item=x['item_id'], site=x['site_id'], npc=x['npc_id'], quantity=x['quantity'],
                xp=out['profession_xp'], reputation=out['region_reputation'], boss=x['boss_signature_service'] or '')
        r.want(present=True, siteBuilt=True, roomBuilt=True, npcOk=True, itemTemplate=True, itemLive=True,
               otherUnbound='', bossOk=True, xpHook=True, flagOn=True)
        rows.append(r)
    for x in load(bible, F + 'Restoration_Profiles_40.json'):
        r = Row('restoration', x['id'])
        r.match(site=x['site_id'], eligible=join(x['eligible_item_ids']), input=x['input_item_id'],
                inputQty=x['input_qty'], fee=x['fee_candidate'], receipt=x['service_receipt'])
        r.want(present=True, siteBuilt=True, roomBuilt=True, eligibleMissing='', inputLive=True, homeWorkshop=True,
               xpHook=True, flagOn=True)
        r.notes.append('workshop: stash restoration at the home Workshop of a house in this region (founder '
                       'FA-0.47-11, approved follow-up; the Maintenance court HOME.9 was removed); site bench at its '
                       'district site unchanged')
        r.notes.append('fee: max(bible fee, vendor gain of the grade + 1) (bible "cost > incremental vendor gain")')
        rows.append(r)
    for x in load(bible, F + 'Gardening_Profiles.json'):
        r = Row('garden', x['id'])
        r.match(name=x['name'], item=x['item_id'], site=x['site_id'], seed=x['seed_input']['item_id'],
                seedQty=x['seed_input']['quantity'], growth=x['growth_seconds'], harvest=x['harvest_count'],
                cap=x['cap_per_slot'])
        r.want(present=True, siteStands=False, greenhouseOnly=True, greenhouseHandler=True, itemLive=True,
               seedLive=True, xpHook=True, flagOn=True)
        r.checks.append(('plantable', lambda rt: isinstance(rt.get('facilityTier'), int) and rt['facilityTier'] <= 4,
                         'no home facility tier reaches the profile'))
        r.notes.append(f'greenhouse: the bible site {x["site_id"]} (public garden) was removed by founder FA-0.47-11; '
                       f'grown in the home Greenhouse at facility tier >= the seed tier')
        rows.append(r)
    for x in load(bible, F + 'Profession_Tracks_8.json'):
        if x['source_kind'] == 'fish':
            r = Row('profession', x['id'], {'blocked': True})
            r.want(blocked=True, built=False, retired=True)
            rows.append(r)
            continue
        r = Row('profession', x['id'])
        r.match(name=x['name'], qualifying=x['qualifying_action'], sourceKind=x['source_kind'],
                namespace=x['source_namespace'], thresholds=join(x['rank_thresholds']),
                rewards='|'.join(w['unlock'] for w in x['rank_rewards']))
        r.want(present=True, titles=True, xpUnhooked='', flagOn=True)
        r.checks.append(('xp-hook', lambda rt: rt.get('xpSources', '') != '', 'no committed outcome credits it'))
        r.checks.append(('rank-service', lambda rt: rt.get('rankReaders', '') != '',
                         'rank 3 / 4 rewards ("advanced public service", "specialist commission") unlock nothing: '
                         'no server path reads the rank'))
        r.notes.append('ranks: 1-2 practice + quality information, 5-6 cosmetic titles; no combat power')
        rows.append(r)

    # ---- housing: rooms, finishes, public stations, HOME briefs
    for x in load(bible, F + 'Property_Rooms_7.json'):
        r = Row('room', x['id'])
        r.match(name=x['name'], cells=join(x['footprint_cells']), capacity=x['capacity'])
        r.want(present=True, buildingOk=True, consumer=True, flagOn=True)
        if x['id'] == 'GDE.Room.TrophyGallery':
            r.want(galleryCapacity=x['capacity'])
        r.notes.append('room: a function of the 0.46 house + facility model (building, min house tier [DEFAULT]); '
                       'no entitlement or save field')
        rows.append(r)
    for x in load(bible, F + 'Architectural_Finishes_16.json'):
        r = Row('finish', x['id'])
        r.match(name=x['name'], region=x['region'], kind=x['kind'])
        r.want(present=True, source='chronicle', questOk=True, greybox=True, flagOn=True)
        r.notes.append('unlock: "regional public chronicle completion" = GDE.Quest.Region.<R>.1 (finishes 1-2) / .2 '
                       '(3-4) in Quests.Done [DEFAULT] split')
        rows.append(r)
    for x in load(bible, F + 'Public_Station_Bindings_12.json'):
        # FA-0.47-11: the public stations were removed (no config, no site, no booth, nothing offered)
        r = Row('publicStation', x['id'], {'blocked': True, 'decision': FA11, 'site': x['site_id']})
        r.bible.update(site=x['site_id'], kind=x['station_kind'], tier=x['tier'], anchor=x['interaction_anchor_id'])
        r.want(blocked=True, config=False, siteStands=False, booth=False, named=0)
        rows.append(r)
    for x in load(bible, D + 'Buildings_280.json'):
        if '.HOME.' not in x['id']:
            continue
        if int(x['id'].rsplit('.', 1)[1]) in REMOVED_BRIEFS:
            r = Row('homeBrief', x['id'], {'blocked': True, 'decision': FA11})
            r.bible.update(name=x['name'], kind=x['kind'])
            r.want(blocked=True, built=False)
            rows.append(r)
            continue
        r = Row('homeBrief', x['id'])
        r.match(name=x['name'], kind=x['kind'])
        r.want(present=True, unhandled='', quietZone=True, flagOn=True)
        r.notes.append('reuse: the bible reuse policy binds each brief to an EXISTING station type (F/HOUSING.md §5)')
        rows.append(r)

    # ---- fishing (FA-0.47-09)
    for x in load(bible, F + 'Fishing_16_New_Species.json'):
        r = Row('fishing', x['item_id'], {'blocked': True})
        r.want(blocked=True, template=False, gathered=False, retired=True)
        rows.append(r)

    # ---- F item templates + the F-named baits
    for iid in index['item']:
        b = items.get(iid)
        r = Row('item', iid, {'origin': 'bible' if b else 'runtime'})
        if b:
            r.match(name=b['name'], tier=b['tier'], rarity=b['rarity'])
        r.want(present=True, sourcePending=False, flagOn=True)
        r.checks.append(('sources', lambda rt: rt.get('sources', '') != '', 'no live source'))
        r.checks.append(('use', lambda rt: rt.get('use', '') != '', 'no use (typed effect, trait, lens, broom, '
                                                                    'or a consumer of the material)'))
        r.checks.append(('grimoire', lambda rt: rt.get('grimoire', '') != '', 'no Grimoire entry'))
        r.checks.append(('authored-source', lambda rt: rt.get('authoredPending', '') == '',
                         'its bible acquisition source (Config/AcquisitionSources) is still pending: the live '
                         'route is not the authored one'))
        rows.append(r)
    for iid in sorted(baits):
        r = Row('item', iid, {'origin': 'bible', 'blocked': True})
        r.bible['name'] = items[iid]['name']
        r.want(blocked=True, template=False, sources='')
        rows.append(r)

    # ---- curated furniture
    for iid in index['furniture']:
        b = items.get(iid)
        r = Row('furniture', iid, {'origin': 'bible' if b else 'runtime'})
        if b:
            acq = b['acquisition']
            r.match(name=b['name'], region=b['region'], tier=b['tier'], rarity=b['rarity'],
                    slots=b['inventory_slots'], source=FURNITURE_SOURCE[acq['kind']], sourceId=acq['source_id'])
        r.want(present=True, binding=True, obtainable=True, itemTemplate=True, placeable=True, greybox=True,
               flagOn=True)
        rows.append(r)
    return rows


def evaluate(row):
    rt = row.runtime
    if row.bind.get('blocked'):
        # FA-0.47-09: the record stays unbuilt with no substitute (the expectations prove it)
        for k, v in row.expect.items():
            if rt.get(k) != v:
                row.findings.append({'rule': f'expect:{k}', 'bible': v, 'runtime': rt.get(k)})
        if not row.findings:
            note = (FA11_REASON if row.bind.get('decision') == FA11
                    else 'founder FA-0.47-09: fishing stays retired; never built, no substitute')
            row.findings.append({'rule': 'accepted-blocked', 'note': note})
        return
    if rt.get('present') is False:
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


def classify(row):
    """Attach an OB row to each finding, or leave it unmapped (the run fails)."""
    rt = row.runtime
    for f in row.findings:
        rule = f['rule']
        ob = KNOWN.get((row.family, rule))
        # OB-F-50: the Horizon-Lock Resonator Chip's commission source (Chapter G) is the
        # last waiting input; its recipe / research / the item itself wait on it
        waiting = set(filter(None, rt.get('pendingInputs', '').split(',')))
        if rule in ('input-source', 'output-live') and waiting and waiting <= {RESONATOR}:
            ob = 'OB-F-50'
            f['note'] = 'waits for ' + RESONATOR
        if rule == 'output-live' and row.family == 'recipe' and not waiting and \
                row.id == 'SP.Recipe.ThunderRelay':
            ob = 'OB-F-50'
        if row.family == 'item' and row.id == STRIP and rule == 'authored-source':
            # FA-0.47-02: sold at the Tavern Vendor047 until its M.D03 lab supply counter exists
            ob = 'OB-F-60'
        if row.family == 'item' and row.id == RESONATOR and rule in ('expect:sourcePending', 'sources',
                                                                     'authored-source'):
            ob = 'OB-F-50'
        if rt.get('item') == RESONATOR and rule == 'expect:itemLive':
            ob = 'OB-F-50'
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


SUPERSEDED = '> **Superseded by FA-0.47-11'


def evidence(text):
    """The F-BENCH text that still counts as runtime evidence: a section whose first line under its heading
    is the "Superseded by FA-0.47-11" marker verified a facility the founder removed, so it is skipped (with
    its heading) up to the next heading."""
    out, skip, heading = [], False, False
    for line in text.split('\n'):
        if line.startswith('#'):
            skip, heading = False, True
            out.append(line)
            continue
        if heading and line.strip():
            heading = False
            if line.startswith(SUPERSEDED):
                skip = True
                out.pop()  # its heading names the removed facility too
        if not skip:
            out.append(line)
    return '\n'.join(out)


def names(text, rid):
    """Does `text` name `rid` as a whole id (GDE.Site.H.HOME.1 is not named by GDE.Site.H.HOME.10)?"""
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
        subprocess.run([args.lune, 'run', 'tools/audit/f047_catalogue', 'index', str(idx)], cwd=repo, check=True,
                       capture_output=True)
        index = json.loads(idx.read_text(encoding='utf-8'))
        rows = build(args.bible, index)
        req = Path(scratch) / 'requests.json'
        req.write_text(json.dumps({'rows': [{'family': r.family, 'id': r.id, 'bind': r.bind} for r in rows]}),
                       encoding='utf-8')
        out = Path(scratch) / 'facts.json'
        subprocess.run([args.lune, 'run', 'tools/audit/f047_catalogue', 'facts', str(req), str(out)], cwd=repo,
                       check=True, capture_output=True)
        facts = json.loads(out.read_text(encoding='utf-8'))['rows']
    assert len(facts) == len(rows)
    bench_files = sorted((repo / 'docs/audits/0.47/runtime').glob('F-BENCH-*'))
    bench_text = evidence(''.join(p.read_text(encoding='utf-8') for p in bench_files))
    obs = obligations(repo)
    for r, f in zip(rows, facts):
        assert f['family'] == r.family and f['id'] == r.id
        r.runtime = f['runtime']
        evaluate(r)
        classify(r)
    # runtime records no row names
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
        '# 0.47 Chapter F: full catalogue audit (FA-0.47-03)',
        '',
        'GENERATED by `tools/audit/f047_catalogue.py` (do not edit; re-run it, see "Reproduce" below).',
        'Every bible record of the Chapter F catalogue (and the B work sources and A school projects Chapter F',
        'binds) is compared bible source -> runtime config -> runtime consumer binding. Fixture:',
        '`tests/fixtures/Catalogue047F.json`; `tests/Catalogue047F.spec.luau` recomputes every row\'s runtime facts',
        'on each check, so the audit re-runs with the suite and fails on any unaudited drift.',
        '',
        'Status levels (FA-0.47-03): `OPEN` (no runtime record), `IMPLEMENTED` (record exists; a binding is',
        'missing and registered in `OBLIGATIONS.md`, or its flag is not in the Gameplay profile), `INTEGRATED`',
        '(record + every binding + flag on in the Gameplay profile; the tool\'s rule, not a runtime claim),',
        '`RUNTIME_VERIFIED` (INTEGRATED and a `runtime/F-BENCH-*` record names the id), `ACCEPTED_BLOCKED`',
        '(founder FA-0.47-09 fishing, or FA-0.47-11 removed public facility: never built, no substitute, with its',
        'ACCEPTED_BLOCKED OB row). `ACCEPTED` is never self-issued.',
        '',
        'F-BENCH records read at generation: ' + (', '.join(f'`{n}`' for n in bench_files) if bench_files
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
  `bible` keys ending in `Bible` / `Candidate` are recorded bible values with no runtime twin (see the notes).
- **Behaviour is pinned by the lane specs**, not re-implemented here: recipe settlement, gates, overflow and quest
  custody (`Recipes047F`), research jobs, knowledge receipts and Laboratory (`Research047F`), furniture, rooms,
  displays and briefs (`Housing047F`), item effects (`Items047F`), gathering, sinks, restoration, gardens and ranks
  (`Professions047F`), the FA-0.47-11 house-unlock invariants (`HouseUnlock047F`). This audit checks that every
  catalogue record is bound to those systems.
- **House ownership unlocks (FA-0.47-11).** Every bible recipe and boss forge is made only at the player's own home
  Workshop / Cauldron (no public field, never a Community Hall regional facility); every research project runs at
  the home Arcane Library; gardening is the home Greenhouse; stash restoration the home Workshop. The bible
  `public_station_id` / `public_fallback` is recorded as overridden. The 12 public station bindings and the
  HOME.3 / 4 / 5 / 9 briefs are ACCEPTED_BLOCKED (OB-F-61): their facts prove no station, site, booth or offer
  stands in for them.
- **Obtainable.** An item is obtainable when its template has no `sourcePending` and a live source names it (a live
  recipe, a gather node or work source, a district pool, a shop / vendor offer, a caravan, a restoration cache).
  A recipe or research input is live under the same rule; a quest / commission furniture piece is obtainable
  through its quest right.
- **XP hooks.** A profession track is live when every outcome source mapped to it (`Professions047.Sources`) is
  credited by a committed server path (`ProfessionService:Credit`, GatherService `finish`, the receipt hook).
- **Fishing (FA-0.47-09).** Fishing baits, bait recipes and research, the Fishing track and the 16 species are
  ACCEPTED_BLOCKED: their facts prove no template, recipe, research, node or substitute exists.

## Fixed by this audit

- None needed: no finding was a small code bug. The one new gap (OB-F-60) is a data stand-in whose fix moves a
  vendor binding to an authored site counter, left to the F closure with its Studio check.

## Obligation rows used

- **OB-F-26 / OB-F-41 / OB-F-53** (ACCEPTED_BLOCKED, FA-0.47-09): baits, bait recipes and research, the Fishing
  track and species.
- **OB-F-50** (G, IMPLEMENTED by G commissions): the Horizon-Lock Resonator Chip commission source is bound
  (quest `GDE.Quest.A.D08.4`), so `SP.Recipe.ThunderRelay` and research `GDE.Research.024` / `072` no longer
  wait; the rule stays mapped in case the source is ever unbound.
- **OB-F-51** (G, IMPLEMENTED by G commissions): profession rank 3 / 4 orders (`Config/ProfessionOrders047`,
  ProfessionOrderService reads `ProfessionService:Rank`); the rule stays mapped as the guard.
- **OB-F-61** (ACCEPTED_BLOCKED, FA-0.47-11): the 12 public station bindings and the 16 removed public
  facility briefs (HOME.3 Community workshop, .4 Reading room, .5 Public garden, .9 Maintenance court).
- **OB-F-60** (F, raised by this audit): the Thermal Witness Strip is live only through a Tavern `Vendor047`
  stand-in offer; its bible vendor binding (the M.D03 laboratory supply counter) is still `pending`.

## Reproduce

```
rojo sourcemap default.project.json -o sourcemap.json
python -I -X utf8 tools/audit/f047_catalogue.py --bible <bible root> --lune <shared-toolchain>/lune.exe
```
Also run by `tools/audit/regen047.py` (after `e047_catalogue.py`). Exit 1 = a finding with no OB row, a runtime
record no catalogue row names, an OB id missing from the register, or a blocked row whose OB row is not
ACCEPTED_BLOCKED. `tests/Catalogue047F.spec.luau` fails until the audit is re-run after any change to the audited
config. RUNTIME_VERIFIED needs a `docs/audits/0.47/runtime/F-BENCH-*` record naming the id (whole-id match; a
section marked "Superseded by FA-0.47-11" verified a removed facility and does not count):
re-run the generator after adding one.
"""


CHECKED = {
    'recipe': 'legacy: output / count / station / gold / workshop level / materials / valuables = the bible audit '
              'row, station exists, output live, inputs live, no public field; new: output, count, station, tier, '
              'facility tier, inputs, fee, research / region tier / boss / quest gates and the inscription fees = '
              'bible, home Workshop / Cauldron only (FA-0.47-11: no public field, not a Community Hall facility), '
              'station exists, research unlocks this recipe, boss / quest gate resolves, overflow, output and inputs '
              'live; baits: ACCEPTED_BLOCKED; extras: purpose + live; forges: FA-0.47-06 boss-material sink, home-only.',
    'research': 'legacy: name / house tier / gold / time / inputs / unlock = the bible audit row; new: name, tier, '
                'fee, time, inputs, unlock kind + target, region / district / site, field observation, story = '
                'bible, home Arcane Library only (FA-0.47-11: no public field), target resolves (recipe gated on it, '
                'or a Grimoire entry), site and record stone built, Laboratory gate for tier 3-4, inputs live; bait '
                'research: ACCEPTED_BLOCKED; A school projects: tier + tome = bible, the Tavern School Archive route '
                'for tier <= 2.',
    'lore': 'title, text, source = bible; source research built and unlocks it; Chronicles entry.',
    'questCraft': 'quest, binding, count, anchors = bible; the quest exists with those craft anchors; '
                  '`AuthoredFieldQuests` -> `CraftingService:FinishFieldRecipe` binds it; flag.',
    'gatherNode': 'item, district, site, respawn, quantity = bible; site + work room built; item template live; '
                  'Herbalism xp hook; flag Gathering047.',
    'workSource': 'source, item, district, site, quantity = bible; site + work room built; item live; xp hook '
                  '(Gather / Task); flag Gathering047.',
    'sink': 'item, site, NPC, quantity, xp, reputation, boss = bible; site + service gallery built; NPC in the '
            'roster; item live; every bible other_use consumes the item (or is a blocked bait row); boss rows sink '
            'that boss\'s material; Sink xp hook; flag Professions047.',
    'restoration': 'site, eligible items, input, quantity, fee, receipt = bible; site + service gallery built; '
                   'eligible templates exist; input live; the home Workshop restores it for a house in its region '
                   '(FA-0.47-11); Restore xp hook; flag.',
    'garden': 'name, item, site, seed, growth, harvest, cap = bible; home Greenhouse only (FA-0.47-11: the bible '
              'public garden site does not stand), offered there, plantable at a facility tier <= 4, Greenhouse '
              'window; item and seed live; Garden xp hook; flag.',
    'profession': 'name, qualifying action, source kind, namespace, thresholds, rewards = bible; every mapped '
                  'outcome credited; rank 5 / 6 titles; rank 3 / 4 service (OB-F-51); Fishing ACCEPTED_BLOCKED.',
    'room': 'name, cells, capacity = bible; building exists; the consumer reads the room (research, Laboratory '
            'gate, greenhouse slots, gallery capacity, workshop, observatory window).',
    'finish': 'name, region, kind = bible; chronicle quest right resolves; distinct greybox.',
    'publicStation': 'ACCEPTED_BLOCKED (FA-0.47-11): no station config, its site does not stand, no booth '
                     'carries a public station, no recipe or research names it.',
    'fishing': 'ACCEPTED_BLOCKED: no template, no gather source, RetireFishing on.',
    'item': 'name, tier, rarity = bible; not sourcePending; a live source; a use (typed effect / lens / crafted '
            'trait / broom / consumer of the material); Grimoire entry; flag of its effect; baits ACCEPTED_BLOCKED.',
    'furniture': 'name, region, tier, rarity, slots, source + source id = bible; the source binds it (pool lists it, '
                 'recipe makes it, quest / commission right, cache); obtainable; template; placeable; greybox.',
    'homeBrief': 'name, kind = bible; built (Config/HomeSites047) and every booth handled by a client window; '
                 'quiet pavilion zone enforced; HOME.3 / 4 / 5 / 9 ACCEPTED_BLOCKED (FA-0.47-11): not built.',
}


if __name__ == '__main__':
    sys.exit(main())
