"""0.47 Chapter F (lane F-professions): professions, gathering, gardening,
restoration and material service sinks as runtime data (bible F04, GDE-J01-10).

    python -I -X utf8 tools/audit/professions047.py --bible <bible root> [--repo .]

Reads the bible as JSON only (untrusted data):
  Chapters/0.47F_Housing_Crafting_and_Research/Data/
    Profession_Tracks_8.json, Gather_Nodes.json, Gardening_Profiles.json,
    Restoration_Profiles_40.json, Material_Service_Sinks.json,
    Fishing_16_New_Species.json (recorded only: FA-0.47-09)
  Chapters/0.47B_Expeditions_Loot_and_Extraction/Data/Special_Acquisition_80.json
    (the 26 `work_or_gather` sources: their trigger, conditions and text)
Writes (then run StyLua on src):
  src/shared/Config/Professions047.luau   7 built tracks (+ Fishing blocked)
  src/shared/Config/Gathering047.luau     143 gather nodes + 26 work sources
  src/shared/Config/Gardening047.luau     6 cultivation profiles
  src/shared/Config/Restoration047.luau   40 restoration profiles
  src/shared/Config/MaterialSinks047.luau 203 material service sinks
  tests/fixtures/Professions047F.json     bible facts the Lune spec pins
Rules (founder decisions):
  * FA-0.47-09: fishing stays retired. GDE.Profession.Fishing, the 16 species
    and their baits are NOT built (listed as blocked, never substituted).
  * FA-0.47-10: a gardening profile is served at a public garden only at
    tier <= 2 (one public plot slot); tier 3-4 need the home Greenhouse.
  * [DEFAULT] (0.47 autonomous design) values are named in the Luau headers.
"""
import argparse
import json
from pathlib import Path

F_DATA = 'Chapters/0.47F_Housing_Crafting_and_Research/Data'
B_DATA = 'Chapters/0.47B_Expeditions_Loot_and_Extraction/Data'
FISHING = 'GDE.Profession.Fishing'
MAX_PUBLIC_TIER = 2
REGION_TIER = {'H': 1, 'S': 2, 'M': 3, 'A': 4}
# Work sources: extra conditions as runtime checks (see Config/Gathering047 header)
WEATHER = {  # matching_local_weather_or_event_state: the weathers that match [DEFAULT]
    'GDE.Item.StormwickThread': ['Thunderstorm'],
    'GDE.Item.GlacierStairMica': ['Clear'],
    'GDE.Item.ScreeStarshard': ['Aurora'],
    'GDE.Item.SuspendedGardenNectar': ['Clear', 'Aurora'],
    'GDE.Item.LastAnchorageVoidglass': ['Aurora', 'Fog'],
}
RACK = {'GDE.Item.SaltglassFlake'}  # the work node IS the authorized drying rack
# work sources whose source text is a maintenance / repair task: Restoration
# ("artifact or fixture repair"); every other one is Herbalism [DEFAULT]
TASK = 'committed_service_or_safe_state_as_described'
# OB-F-28: the two `authorized_cache` furniture pieces whose committed service
# ("Earn from shipyard model restoration" / "garden restoration") is the
# district's restoration service [DEFAULT]
CACHE_ITEMS = ['GDE.Item.ShipwrightsHalfHullModel', 'GDE.Item.GravityGardenTerrarium']


def lua_str(s):
    return json.dumps(s, ensure_ascii=False)


def key(k):
    return k if k.isidentifier() else f'[{lua_str(k)}]'


def lua(v):
    if v is None:
        return 'nil'
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, str):
        return lua_str(v)
    if isinstance(v, list):
        return '{ ' + ', '.join(lua(x) for x in v) + ' }'
    if isinstance(v, dict):
        return '{ ' + ', '.join(f'{key(k)} = {lua(x)}' for k, x in v.items() if x is not None) + ' }'
    return str(v)


def rows_block(name, typ, rows):
    out = [f'local {name}: {{ {typ} }} = {{']
    for r in rows:
        out.append('\t' + lua(r) + ',')
    out.append('}')
    return out


def write(path, lines):
    path.write_text('\n'.join(lines) + '\n', encoding='utf8')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--bible', required=True)
    ap.add_argument('--repo', default='.')
    a = ap.parse_args()
    bible, repo = Path(a.bible), Path(a.repo)
    data = bible / F_DATA

    def load(name):
        return json.loads((data / name).read_text(encoding='utf8'))

    tracks = load('Profession_Tracks_8.json')
    nodes = load('Gather_Nodes.json')
    gardens = load('Gardening_Profiles.json')
    restores = load('Restoration_Profiles_40.json')
    sinks = load('Material_Service_Sinks.json')
    species = load('Fishing_16_New_Species.json')
    special = json.loads((bible / B_DATA / 'Special_Acquisition_80.json').read_text(encoding='utf8'))
    work = [s for s in special if s['source_kind'] == 'work_or_gather']
    assert len(tracks) == 8 and len(nodes) == 143 and len(gardens) == 6, (len(tracks), len(nodes), len(gardens))
    assert len(restores) == 40 and len(sinks) == 203 and len(work) == 26, (len(restores), len(sinks), len(work))

    # ---- tracks
    built, blocked = [], []
    for t in tracks:
        name = t['id'].split('.')[-1]
        if t['id'] == FISHING:
            blocked.append({'id': t['id'], 'reason': 'FA-0.47-09 fishing stays retired'})
            continue
        assert t['no_combat_power'] is True, t['id']
        rewards = [r['unlock'] for r in sorted(t['rank_rewards'], key=lambda r: r['rank'])]
        assert len(rewards) == len(t['rank_thresholds']) == 6, t['id']
        built.append({
            'id': t['id'], 'key': name, 'name': t['name'], 'qualifying': t['qualifying_action'],
            'sourceKind': t['source_kind'], 'namespace': t['source_namespace'],
            'thresholds': t['rank_thresholds'], 'rewards': rewards,
        })
    assert len(built) == 7
    lines = [
        '--!strict',
        '-- 0.47 F (lane F-professions): the profession tracks (bible F04 / GDE-J01-10,',
        '-- Profession_Tracks_8). GENERATED by tools/audit/professions047.py: edit the generator.',
        '-- Ids are the bible ids (they reach saves: Professions.Xp[key]). Rules:',
        '-- Shared/Util/ProfessionRules (pure); owner ProfessionService (save `Professions`, v30).',
        '--   xp      bible xp_rule: Xp per distinct verified outcome, at most DailyCap per',
        '--           repeated target per day (UTC day); a material service sink pays its own',
        '--           bible profession_xp. No idle, duplicate, cancelled or self-trade outcome',
        '--           ever credits (trades and purchases are never a source).',
        '--   ranks   bible rank_thresholds (rank 1 at 0 xp); rewards are information,',
        '--           service, commission or cosmetic titles only (no_combat_power).',
        '--   reset   Ascension keeps profession xp (no power: canonical mastery policy).',
        '-- Fishing (GDE.Profession.Fishing) is NOT built: founder FA-0.47-09.',
        '-- [DEFAULT] (0.47 autonomous design): the outcome -> track mapping (Sources).',
        '',
        'export type Track = {',
        '\tid: string,', '\tkey: string,', '\tname: string,', '\tqualifying: string,', '\tsourceKind: string,',
        '\tnamespace: string,', '\tthresholds: { number },', '\trewards: { string },',
        '}',
        '',
    ]
    lines += rows_block('tracks', 'Track', built)
    lines += [
        '',
        '-- FA-0.47-09: never built',
        'local blocked = ' + lua(blocked),
        '',
        'local byId: { [string]: Track } = {}',
        'local byKey: { [string]: Track } = {}',
        'for _, track in tracks do',
        '\tassert(byId[track.id] == nil and byKey[track.key] == nil, `Duplicate profession {track.id}`)',
        '\tassert(#track.thresholds == #track.rewards and track.thresholds[1] == 0, `Bad ranks {track.id}`)',
        '\ttable.freeze(track.thresholds)',
        '\ttable.freeze(track.rewards)',
        '\tbyId[track.id] = table.freeze(track)',
        '\tbyKey[track.key] = track',
        'end',
        '',
        'return table.freeze({',
        '\tFlag = "Professions047",',
        '\tList = table.freeze(tracks),',
        '\tById = table.freeze(byId),',
        '\tByKey = table.freeze(byKey),',
        '\tBlocked = table.freeze(blocked),',
        '\tXp = 20, -- bible xp_rule: per distinct successful eligible action',
        '\tDailyCap = 100, -- bible xp_rule: per repeated target per day',
        '\t-- which track a verified outcome credits [DEFAULT] (0.47 autonomous design)',
        '\tSources = table.freeze({',
        '\t\tGather = "Herbalism", -- a gather node or a harvest work source',
        '\t\tTask = "Restoration", -- a work source that is a maintenance / repair task',
        '\t\tPotion = "Alchemy", -- a Cauldron recipe whose output is a consumable',
        '\t\tRune = "Runecrafting", -- a runestone set into gear, or a runestone recipe',
        '\t\tRestore = "Restoration", -- a restoration service',
        '\t\tSink = "Restoration", -- a material service sink (bible namespace GDE.Service.Material)',
        '\t\tSecret = "Archaeology", -- a solved secret (receipt discovery:<id>)',
        '\t\tGarden = "Gardening", -- a mature cultivated harvest',
        '\t\tResearch = "ArcaneScholarship", -- a completed research receipt',
        '\t}),',
        '\t-- rank 5 / 6 cosmetic titles (Config/Cosmetics, granted by ProfessionService)',
        '\tTitleRanks = table.freeze({ Collector = 5, Grandmaster = 6 }),',
        '})',
    ]
    write(repo / 'src/shared/Config/Professions047.luau', lines)

    # ---- gathering
    node_rows = []
    for n in nodes:
        d = n['district_id']
        assert n['site_id'] == f'GDE.Site.{d}.3' and n['quantity'] == 1, n['id']
        node_rows.append({'id': n['id'], 'item': n['item_id'], 'district': d, 'region': d[0],
                          'site': n['site_id'], 'slot': int(n['id'].split('.')[-1]),
                          'respawn': n['respawn_seconds'], 'quantity': n['quantity']})
    work_rows = []
    for w in sorted(work, key=lambda w: w['trigger_id']):
        extra = [c for c in w['required_conditions']
                 if c not in ('authorized_harvest_or_work', 'mature_or_safe_sample', 'server_node_receipt')]
        item = w['item_id']
        row = {'id': w['trigger_id'], 'source': w['id'], 'item': item, 'district': w['district_id'],
               'region': w['district_id'][0], 'site': w['site_id'], 'text': w['original_acquisition'],
               'conditions': extra, 'quantity': w['quantity']}
        if 'dry_weather_or_authorized_drying_rack' in extra:
            row['dry'] = True
            if item in RACK:
                row['rack'] = True
        if 'district_water_state_ebb' in extra:
            row['ebb'] = True
        if 'matching_local_weather_or_event_state' in extra:
            row['weather'] = WEATHER[item]
        if TASK in extra:
            row['task'] = True
        if 'eligible_hostile_remains_or_loose_ossuary_salvage_not_protected_grave' in extra:
            row['remains'] = True
        known = {'dry_weather_or_authorized_drying_rack', 'district_water_state_ebb',
                 'matching_local_weather_or_event_state', TASK,
                 'eligible_hostile_remains_or_loose_ossuary_salvage_not_protected_grave'}
        assert set(extra) <= known, (item, extra)
        work_rows.append(row)
    lines = [
        '--!strict',
        '-- 0.47 F (lane F-professions): gathering (bible Gather_Nodes 143 + the 26',
        '-- `work_or_gather` special sources of Special_Acquisition_80). GENERATED by',
        '-- tools/audit/professions047.py. Run by Services/Map/GatherService (flag Gathering047);',
        '-- pure rules Server/Util/GatherRules. Ids are the bible ids.',
        '--   Nodes  GDE.Gather.<district>.<slot>: a physical node in the work room of its',
        '--          bible site GDE.Site.<district>.3 (built by Util/ExploreWorld), one per slot.',
        '--          One gather = `quantity` of `item` into the bag (run loot), then the node',
        '--          rests `respawn` s. Quality: seeded by the server when the node spawns',
        '--          (the item\'s condition code), never rerolled by reconnecting.',
        '--   Work   the bible trigger GDE.<district>.Work.3 in the work room of the site',
        '--          GDE.Site.<district>.2: one item per committed instance (receipt',
        '--          acqwork:<source>:<instance>, AcquisitionKeys.forWork) when its extra',
        '--          conditions hold:',
        '--            dry      dry weather (not Rain / Thunderstorm) or `rack` (the node is',
        '--                     the authorized drying rack)',
        '--            ebb      the district water state is at ebb (GatherRules.ebb, the',
        '--                     tide cycle the secret puzzles already use)',
        '--            weather  the local weather is one of these, or a world event runs',
        '--                     in this district',
        '--            task     a committed maintenance task: the longer TaskSeconds hold,',
        '--                     out of combat (safe state) [DEFAULT]',
        '--            remains  the node is loose ossuary salvage, never a protected grave',
        '-- Lawful: nodes stand at commission (district permit) sites: with a permit or an',
        '-- active district commission it is authorized; otherwise a Ghost confirms theft',
        '-- (CrimeConsentService) and turns Red first. Work sources stand at public sites.',
        '-- The Watch never gathers. LiveItems: every item a node or work source gives',
        '-- (Config/Items clears its sourcePending: a live source).',
        '-- [DEFAULT] (0.47 autonomous design): GatherSeconds, TaskSeconds, WorkRespawn,',
        '-- Reach, Qualities (weights), the weather sets and the work -> track mapping.',
        '',
        'export type Node = {',
        '\tid: string,', '\titem: string,', '\tdistrict: string,', '\tregion: string,', '\tsite: string,',
        '\tslot: number,', '\trespawn: number,', '\tquantity: number,',
        '}',
        'export type Work = {',
        '\tid: string, -- bible trigger id',
        '\tsource: string, -- Config/AcquisitionSources id',
        '\titem: string,', '\tdistrict: string,', '\tregion: string,', '\tsite: string,', '\ttext: string,',
        '\tconditions: { string },', '\tquantity: number,',
        '\tdry: boolean?,', '\track: boolean?,', '\tebb: boolean?,', '\tweather: { string }?,',
        '\ttask: boolean?,', '\tremains: boolean?,',
        '}',
        '',
    ]
    lines += rows_block('nodes', 'Node', node_rows)
    lines += ['']
    lines += rows_block('work', 'Work', work_rows)
    lines += [
        '',
        'local nodeById: { [string]: Node } = {}',
        'local nodesBySite: { [string]: { Node } } = {}',
        'local workById: { [string]: Work } = {}',
        'local workBySite: { [string]: Work } = {}',
        'local workByItem: { [string]: Work } = {}',
        'local liveItems: { [string]: boolean } = {}',
        'for _, node in nodes do',
        '\tassert(nodeById[node.id] == nil, `Duplicate gather node {node.id}`)',
        '\tnodeById[node.id] = table.freeze(node)',
        '\tnodesBySite[node.site] = nodesBySite[node.site] or {}',
        '\ttable.insert(nodesBySite[node.site], node)',
        '\tliveItems[node.item] = true',
        'end',
        'for _, row in work do',
        '\tassert(workById[row.id] == nil and workBySite[row.site] == nil, `Duplicate work source {row.id}`)',
        '\ttable.freeze(row.conditions)',
        '\tif row.weather then',
        '\t\ttable.freeze(row.weather)',
        '\tend',
        '\tworkById[row.id] = table.freeze(row)',
        '\tworkBySite[row.site] = row',
        '\tworkByItem[row.item] = row',
        '\tliveItems[row.item] = true',
        'end',
        'for _, list in nodesBySite do',
        '\ttable.sort(list, function(a, b)',
        '\t\treturn a.slot < b.slot',
        '\tend)',
        '\ttable.freeze(list)',
        'end',
        '',
        'return table.freeze({',
        '\tFlag = "Gathering047",',
        '\tNodes = table.freeze(nodes),',
        '\tWork = table.freeze(work),',
        '\tNodeById = table.freeze(nodeById),',
        '\tNodesBySite = table.freeze(nodesBySite),',
        '\tWorkById = table.freeze(workById),',
        '\tWorkBySite = table.freeze(workBySite),',
        '\tWorkByItem = table.freeze(workByItem),',
        '\tLiveItems = table.freeze(liveItems),',
        '\tRoom = "work", -- the site room the nodes stand in (Config/Exploration047 rooms)',
        '\tGatherSeconds = 2.5, -- hold time of a node, x the gear stat gatherTime (OB-F-23) [DEFAULT]',
        '\tTaskSeconds = 6, -- hold time of a maintenance task work source [DEFAULT]',
        '\tWorkRespawn = 300, -- a work source rests this long after a committed instance [DEFAULT]',
        '\tReach = 10, -- studs [DEFAULT]',
        '\tCombatWindow = 5, -- s since your last damage that still counts as unsafe [DEFAULT]',
        '\tWetWeather = table.freeze({ Rain = true, Thunderstorm = true }),',
        '\t-- seeded sample quality (the item condition code) [DEFAULT]',
        '\tQualities = table.freeze({',
        '\t\ttable.freeze({ code = "W", weight = 30 }),',
        '\t\ttable.freeze({ code = "F", weight = 55 }),',
        '\t\ttable.freeze({ code = "P", weight = 15 }),',
        '\t}),',
        '})',
    ]
    write(repo / 'src/shared/Config/Gathering047.luau', lines)

    # ---- gardening
    garden_rows = []
    for g in gardens:
        assert g['seed_input']['item_id'] == g['item_id'], g['id']
        garden_rows.append({'id': g['id'], 'name': g['name'], 'item': g['item_id'], 'site': g['site_id'],
                            'region': g['site_id'].split('.')[2], 'seed': g['seed_input']['item_id'],
                            'seedQty': g['seed_input']['quantity'], 'growth': g['growth_seconds'],
                            'harvest': g['harvest_count'], 'cap': g['cap_per_slot']})
    lines = [
        '--!strict',
        '-- 0.47 F (lane F-professions): magical gardening (bible Gardening_Profiles, GDE-J08).',
        '-- GENERATED by tools/audit/professions047.py. Run by Services/Neighborhood/GardenService;',
        '-- pure rules Shared/Util/GardenRules; the plantings are ProfessionService\'s',
        '-- (save Professions.Garden). A seed is an owned legal reagent (`seedQty` of `seed`',
        '-- from the stash); it grows `growth` s on the server clock (offline too); the',
        '-- harvest gives `harvest` items, never more than `cap` per slot, and empties the',
        '-- slot (no second harvest, no offline duplication). Slots (founder FA-0.47-10):',
        '-- ONE public plot slot at any hub\'s public garden (GDE.Site.<R>.HOME.5) for',
        '-- tier <= 2 profiles; the home Greenhouse (Util/PropertyRooms.greenhouseSlots)',
        '-- for every profile up to its facility tier.',
        '-- [DEFAULT] (0.47 autonomous design): every public garden serves every public',
        '-- profile (as the public workshops serve every hub\'s basic recipes).',
        '',
        'export type Profile = {',
        '\tid: string,', '\tname: string,', '\titem: string,', '\tsite: string,', '\tregion: string,',
        '\tseed: string,', '\tseedQty: number,', '\tgrowth: number,', '\tharvest: number,', '\tcap: number,',
        '}',
        '',
    ]
    lines += rows_block('profiles', 'Profile', garden_rows)
    lines += [
        '',
        'local byId: { [string]: Profile } = {}',
        'for _, profile in profiles do',
        '\tassert(byId[profile.id] == nil, `Duplicate garden profile {profile.id}`)',
        '\tassert(profile.harvest <= profile.cap, `{profile.id}: harvest above the slot cap`)',
        '\tbyId[profile.id] = table.freeze(profile)',
        'end',
        '',
        'return table.freeze({',
        '\tList = table.freeze(profiles),',
        '\tById = table.freeze(byId),',
        '\tPublicSlot = "public", -- the one public plot slot key',
        '\tGreenhousePrefix = "home", -- greenhouse slot keys: home1 .. homeN',
        '\tMaxPublicTier = ' + str(MAX_PUBLIC_TIER) + ', -- FA-0.47-10',
        '\tReach = 12, -- studs from the public garden bed [DEFAULT]',
        '})',
    ]
    write(repo / 'src/shared/Config/Gardening047.luau', lines)

    # ---- restoration
    restore_rows = []
    for r in restores:
        d = r['id'].split('.', 2)[2]
        assert r['site_id'] == f'GDE.Site.{d}.2' and r['service_receipt'] == r['id'] + '.receipt', r['id']
        restore_rows.append({'id': r['id'], 'district': d, 'region': d[0], 'site': r['site_id'],
                             'eligible': r['eligible_item_ids'], 'input': r['input_item_id'],
                             'inputQty': r['input_qty'], 'fee': r['fee_candidate'],
                             'receipt': r['service_receipt']})
    lines = [
        '--!strict',
        '-- 0.47 F (lane F-professions): artifact restoration (bible Restoration_Profiles_40,',
        '-- GDE-J06). GENERATED by tools/audit/professions047.py. Rules: Shared/Util/',
        '-- RestorationRules (pure); run at the site bench / its NPC (Services/Map/ServiceDeskService,',
        '-- carried items) and at the hub Maintenance court (GDE.Site.<R>.HOME.9, Services/',
        '-- Neighborhood/GardenService, stash items of that region\'s profiles).',
        '-- One service advances ONE condition grade of an eligible item (same UID, never a',
        '-- replica, no reroll), for `inputQty` x `input` + the fee. The fee is never below',
        '-- the vendor gain of that grade + 1 (bible: cost > incremental vendor gain).',
        '-- Receipt per service: "<receipt>:<uid>:<grade>" (ReceiptService, Kind Restoration).',
        '-- [DEFAULT] (0.47 autonomous design): restorable grades D -> W -> F (Pristine is a',
        '-- find, never a repair).',
        '',
        'export type Profile = {',
        '\tid: string,', '\tdistrict: string,', '\tregion: string,', '\tsite: string,',
        '\teligible: { string },', '\tinput: string,', '\tinputQty: number,', '\tfee: number,',
        '\treceipt: string,',
        '}',
        '',
    ]
    lines += rows_block('profiles', 'Profile', restore_rows)
    cache_rows = []
    for item in CACHE_ITEMS:
        src = next(s for s in special if s['item_id'] == item)
        assert src['source_kind'] == 'authorized_cache' and TASK in src['required_conditions'], item
        service = 'GDE.Restore.' + src['district_id']
        assert any(r['id'] == service for r in restore_rows), service
        cache_rows.append({'item': item, 'source': src['id'], 'socket': src['socket_id'], 'site': src['site_id'],
                           'district': src['district_id'], 'service': service, 'text': src['original_acquisition']})
    lines += [
        '',
        '-- OB-F-28: authorized cache overlays (bible Special_Acquisition_80 `authorized_cache`,',
        '-- probability 1) on their counted socket. The bible condition "committed service" is',
        "-- the district's restoration service: a searcher who committed it gets the piece once",
        '-- per committed service instance while they neither hold it nor own its unlock',
        '-- (receipt acqwork:<source>:<service count>, ServiceDeskService:SearchCache) [DEFAULT].',
        'export type Cache = {',
        '\titem: string,', '\tsource: string,', '\tsocket: string,', '\tsite: string,', '\tdistrict: string,',
        '\tservice: string,', '\ttext: string,',
        '}',
    ]
    lines += rows_block('caches', 'Cache', cache_rows)
    lines += [
        '',
        'local cacheBySocket: { [string]: Cache } = {}',
        'local cacheItems: { [string]: boolean } = {}',
        'for _, cache in caches do',
        '\tcacheBySocket[cache.socket] = table.freeze(cache)',
        '\tcacheItems[cache.item] = true',
        'end',
        '',
        'local byId: { [string]: Profile } = {}',
        'local bySite: { [string]: Profile } = {}',
        'local byItem: { [string]: Profile } = {}',
        'for _, profile in profiles do',
        '\tassert(byId[profile.id] == nil and bySite[profile.site] == nil, `Duplicate restoration {profile.id}`)',
        '\tfor _, item in profile.eligible do',
        '\t\tassert(byItem[item] == nil, `{item} is eligible at two restoration services`)',
        '\t\tbyItem[item] = profile',
        '\tend',
        '\ttable.freeze(profile.eligible)',
        '\tbyId[profile.id] = table.freeze(profile)',
        '\tbySite[profile.site] = profile',
        'end',
        '',
        'return table.freeze({',
        '\tList = table.freeze(profiles),',
        '\tById = table.freeze(byId),',
        '\tBySite = table.freeze(bySite),',
        '\tByItem = table.freeze(byItem), -- eligible item -> its service',
        '\tCaches = table.freeze(caches),',
        '\tCacheBySocket = table.freeze(cacheBySocket),',
        '\tCacheItems = table.freeze(cacheItems), -- live source: Config/Items clears sourcePending',
        '\tRestorable = table.freeze({ D = "W", W = "F" }), -- condition code -> the next grade [DEFAULT]',
        '\tReceiptKind = "Restoration",',
        '\tRoom = "service_gallery",',
        '\tReach = 10, -- studs [DEFAULT]',
        '})',
    ]
    write(repo / 'src/shared/Config/Restoration047.luau', lines)

    # ---- material service sinks
    sink_rows = []
    for s in sinks:
        d = s['site_id'].split('.')[2] + '.' + s['site_id'].split('.')[3]
        out = s['output']
        assert out['gold'] == 0 and out['region_reputation'] >= 1, s['id']
        sink_rows.append({'id': s['id'], 'item': s['item_id'], 'district': d, 'region': d[0],
                          'site': s['site_id'], 'npc': s['npc_id'], 'action': s['action'],
                          'quantity': s['quantity'], 'xp': out['profession_xp'],
                          'reputation': out['region_reputation'], 'boss': s['boss_signature_service']})
    lines = [
        '--!strict',
        '-- 0.47 F (lane F-professions): material service sinks (bible Material_Service_Sinks,',
        '-- 203). GENERATED by tools/audit/professions047.py. Run by Services/Map/',
        '-- ServiceDeskService at the intake desk in the service gallery of the bible site',
        '-- GDE.Site.<district>.2 and in person with its NPC while on duty. Lawful public',
        '-- intake (Ghosts may deliver). One delivery consumes `quantity` owned items of `item`',
        '-- from the bag atomically (each UID once: it is gone), and pays the bible output:',
        '-- `xp` profession xp (Restoration, Config/Professions047.Sources.Sink) + `reputation`',
        '-- regional standing (ProgressExtrasService:AddReputation) + its receipt: one',
        '-- verified commission per server cycle (the UTC day) [DEFAULT]. `boss` rows sink a',
        '-- boss material at its boss\'s district (FA-0.47-06). No gold, no item out.',
        '',
        'export type Sink = {',
        '\tid: string,', '\titem: string,', '\tdistrict: string,', '\tregion: string,', '\tsite: string,',
        '\tnpc: string,', '\taction: string,', '\tquantity: number,', '\txp: number,', '\treputation: number,',
        '\tboss: string?,',
        '}',
        '',
    ]
    lines += rows_block('sinks', 'Sink', sink_rows)
    lines += [
        '',
        'local byId: { [string]: Sink } = {}',
        'local bySite: { [string]: { Sink } } = {}',
        'local byItem: { [string]: Sink } = {}',
        'for _, sink in sinks do',
        '\tassert(byId[sink.id] == nil and byItem[sink.item] == nil, `Duplicate material sink {sink.id}`)',
        '\tbyId[sink.id] = table.freeze(sink)',
        '\tbyItem[sink.item] = sink',
        '\tbySite[sink.site] = bySite[sink.site] or {}',
        '\ttable.insert(bySite[sink.site], sink)',
        'end',
        'for _, list in bySite do',
        '\ttable.freeze(list)',
        'end',
        '',
        'return table.freeze({',
        '\tList = table.freeze(sinks),',
        '\tById = table.freeze(byId),',
        '\tBySite = table.freeze(bySite),',
        '\tByItem = table.freeze(byItem),',
        '\tRoom = "service_gallery",',
        '\tReach = 10, -- studs [DEFAULT]',
        '\tMaxPerSite = 16, -- remote range check',
        '})',
    ]
    write(repo / 'src/shared/Config/MaterialSinks047.luau', lines)

    fixture = {
        'tracks': {t['id']: {'thresholds': t['rank_thresholds'], 'noCombatPower': t['no_combat_power'],
                             'rewards': [r['unlock'] for r in t['rank_rewards']]} for t in tracks},
        'fishing': {'track': FISHING, 'species': [s['item_id'] for s in species] if isinstance(species, list) else
                    sorted(species)},
        'nodes': {n['id']: {'item': n['item_id'], 'site': n['site_id'], 'respawn': n['respawn_seconds']}
                  for n in nodes},
        'work': {w['trigger_id']: {'item': w['item_id'], 'source': w['id'], 'site': w['site_id'],
                                   'conditions': w['required_conditions']} for w in work},
        'gardens': {g['id']: {'item': g['item_id'], 'site': g['site_id'], 'growth': g['growth_seconds'],
                              'harvest': g['harvest_count'], 'cap': g['cap_per_slot']} for g in gardens},
        'restores': {r['id']: {'eligible': r['eligible_item_ids'], 'input': r['input_item_id'],
                               'fee': r['fee_candidate'], 'site': r['site_id']} for r in restores},
        'sinks': {s['id']: {'item': s['item_id'], 'npc': s['npc_id'], 'site': s['site_id'],
                            'quantity': s['quantity'], 'xp': s['output']['profession_xp'],
                            'boss': s['boss_signature_service']} for s in sinks},
    }
    (repo / 'tests/fixtures/Professions047F.json').write_text(json.dumps(fixture, indent=1, sort_keys=True) + '\n',
                                                              encoding='utf8')
    print(f'tracks {len(built)} (+{len(blocked)} blocked), nodes {len(node_rows)}, work {len(work_rows)}, '
          f'gardens {len(garden_rows)}, restores {len(restore_rows)}, sinks {len(sink_rows)}, '
          f'fishing species recorded {len(fixture["fishing"]["species"])}')


if __name__ == '__main__':
    main()
