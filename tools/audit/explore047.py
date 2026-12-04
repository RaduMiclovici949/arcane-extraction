"""0.47 Chapter D03: functional exploration, generated from the bible candidates.

    rojo sourcemap default.project.json -o sourcemap.json
    lune run tools/audit/explore047 <scratch>/obstacles.json
    python -I tools/audit/explore047.py --bible <bible root> --obstacles <scratch>/obstacles.json [--repo .]
    python -I tools/audit/items047.py gen --bible <bible root>    (clears sourcePending of live pool items)
    stylua src

Writes src/shared/Config/Exploration047.luau (the representative batch: site
buildings, their planned loot sockets, secret steps, rites and lineage
inscriptions, all with world positions) and the generated block of
src/shared/Config/Strings.luau. Placement: Hollowmere districts get a
two-row site cluster on free ground near the district (checked against the
retained layout and the AuthoredWorld overlay); the other regions get a
greybox annex floor on the outer edge of the district cell. 0.47 E SITES: the
other 23 S / M / A districts get their six Buildings_280 sites too (bible
footprint, floor and rooms; buildings only), on a deeper annex. tests/Explore047
and tests/Sites047 re-check every placement against the real builders. The bible archive is
untrusted data: read as JSON/CSV only.
"""
import argparse
import csv
import json
import math
import re
from pathlib import Path

D_DATA = 'Chapters/0.47D_Quests_NPCs_and_Exploration/Data'
DEFAULT = '[DEFAULT] (0.47 autonomous design)'

# The representative batch: every Hollowmere district, plus districts in the
# other regions chosen so that all 49 lineage inscriptions are physical.
DISTRICTS = [f'H.D{i:02d}' for i in range(1, 11)] + ['S.D01', 'S.D10', 'M.D01', 'M.D03', 'M.D07', 'A.D01', 'A.D06']
# 0.47 E (SITES, FA-0.47-02): every other district of S / M / A gets its six
# Buildings_280 sites too (buildings only: their sockets, secrets and rites
# stay Chapter D obligations, OB-D-01). These sites use the bible footprint
# (suggested_footprint_studs), floor (1 = an upper storey, -1 = a basement)
# and rooms (docs/audits/0.47/E/SITES.md).
E_DISTRICTS = [f'{r}.D{i:02d}' for r in 'SMA' for i in range(1, 11) if f'{r}.D{i:02d}' not in DISTRICTS]
SITE_DISTRICTS = DISTRICTS + E_DISTRICTS
STOREY, BASEMENT, WELL, STRIP = 10, 10, 4, 6  # stud heights / stair well / entry+exit strip
E_ANNEX_DEPTH, E_FRONT, E_LANE = 140, 40, 56  # annex depth; inner row front from the cell edge; lane width
E_ROWS = ([1, 2, 3], [6, 4, 5])  # west to east; the boss / enemy habitat (6) leaves its lane clear to the east
ROOF_ROOMS = {'balcony', 'reading_loft', 'lookout'}
# Retained host buildings of three site-6 sealed vaults (B02 SOCKETS.md):
# their sockets stand inside the host, behind its own break-in.
HOSTS = {'GDE.Site.H.D04.6': 'Mill Basement', 'GDE.Site.H.D07.6': 'The Crypt', 'GDE.Site.H.D10.6': 'Manor Vault'}
HOST_SLOTS = {  # world positions of the container base (floor level) inside each host
    'Mill Basement': [(171.5, -14, 65.5), (171.5, -14, 69.5), (171.5, -14, 74), (175.5, -14, 65.5)],
    'The Crypt': [(108, -18, -136), (108, -18, -131), (128, -18, -136), (128, -18, -131)],
    'Manor Vault': [(-284, 0, -347)],
}
W, D, HGT, SPACING, ROW_GAP = 22, 18, 10, 30, 44
GROUND = [(-13.5, -5), (-13.5, 0), (-13.5, 5), (13.5, -6), (13.5, 6)]
ROOF = [(-6, -4), (6, -4), (-6, 4), (6, 4)]
RITE = [(-9, -3), (-9, 1), (-9, 5)]
# ExplorationService messages and prompts (Config/Strings, MON.11)
SERVICE_STRINGS = [
    ('Explore.Prompt.examine', 'Examine'),
    ('Explore.Prompt.rooftop', 'Search'),
    ('Explore.Prompt.compartment', 'Open'),
    ('Explore.Object.examine', 'Odd marking'),
    ('Explore.Object.rooftop', 'Loose roof slate'),
    ('Explore.Object.compartment', 'Hidden compartment'),
    ('Explore.NotInRun', 'Secrets can only be followed on an expedition.'),
    ('Explore.AlreadySolved', '{name} is already recorded in your Atlas.'),
    ('Explore.StepKnown', 'You have already followed this lead.'),
    ('Explore.WrongOrder', 'Nothing comes of it yet. The trail starts again at {site}.'),
    ('Explore.Clue', 'Clue: {clue}'),
    ('Explore.StepFound', 'Lead {done}/3: {action}. Next, at {site}: {nextAction}'),
    ('Explore.SecretSolved', 'Secret found: {name}. {reveal}'),
    ('Explore.RewardDelivered', '{item} was delivered to your stash.'),
    ('Explore.CouldNotSave', 'The discovery could not be saved. Open the compartment again.'),
    ('Explore.RiteStep', '{name}: {done}/3 of the rite done.'),
    ('Explore.RiteReset', '{name} falls apart. Begin again with Read Rune.'),
    ('Explore.RiteDone', '{name} is complete: {release}. The first lead of its secret is yours.'),
]
ACCESS = {
    'public': 'public',
    'public commission': 'commission',
    'public route': 'route',
    'restricted: authorized permit or existing crime flow': 'restricted',
}


def lua_str(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"').replace('\n', ' ') + '"'


def num(v):
    v = round(v, 2)
    return str(int(v)) if float(v).is_integer() else str(v)


def vec(p):
    return f'V({num(p[0])}, {num(p[1])}, {num(p[2])})'


def compact(district):
    return district.replace('.', '')


def to_world(site, lx, lz, y=0.0):
    if site['facing'] == 'S':
        return (site['x'] + lx, y, site['z'] + lz)
    return (site['x'] - lx, y, site['z'] - lz)


# ---------------------------------------------------------------------------
# Hollowmere obstacles (retained layout + AuthoredWorld overlay) and search
# ---------------------------------------------------------------------------

def rect(cx, cz, hx, hz, m=0.0):
    return (cx - hx - m, cx + hx + m, cz - hz - m, cz + hz + m)


def hit(a, b):
    return a[0] < b[1] and b[0] < a[1] and a[2] < b[3] and b[2] < a[3]


def hollowmere_obstacles(obst):
    h = obst['hollowmere']
    rects, circles = [], []
    for b in h['buildings']:
        if b.get('shape') == 'underground':
            for p in [b.get('hatch')] + list((b.get('shafts') or {}).values()):
                if p:
                    rects.append(rect(p[0], p[2], 4, 4, 8))
            continue
        w, d = b['size'][0] / 2, b['size'][2] / 2
        if b['facing'] in ('E', 'W'):
            w, d = d, w
        rects.append(rect(b['at'][0], b['at'][2], w, d, 8))
    for p in h.get('props', {}).values():
        rects.append(rect(p['at'][0], p['at'][2], p['size'][0] / 2, p['size'][2] / 2, 4))
    for f in h.get('fixtures', {}).values():
        pts = [f['at']] if 'at' in f else []
        pts += [s['at'] for s in (f.get('sockets') or {}).values()]
        for box in [f.get('span')] + list((f.get('walls') or {}).values()):
            if box:
                rects.append(rect(box['at'][0], box['at'][2], box['size'][0] / 2, box['size'][2] / 2, 6))
        for p in pts:
            rects.append(rect(p[0], p[2], 3, 3, 8))
    for key in ('channels', 'additionalChannels'):
        for c in h.get(key, {}).values():
            rects.append(rect(c['at'][0], c['at'][2], 7, 7, 10))
    for key in ('merchants', 'questGivers', 'enemySpawns'):
        for m in h.get(key, {}).values():
            rects.append(rect(m['at'][0], m['at'][2], 2, 2, 12))
    for p in h.get('spawns', {}).values():
        rects.append(rect(p[0], p[2], 2, 2, 12))
    for z in h.get('hostileZones', {}).values():
        rects.append(rect(z['at'][0], z['at'][2], z['size'][0] / 2, z['size'][2] / 2, 12))
    for key in ('well', 'noticeBoard', 'constablePost', 'tower', 'oak', 'waterwheel'):
        p = h[key]
        rects.append(rect(p[0], p[2], 6, 6, 10))
    inn = h['inn']
    rects.append(rect(inn['at'][0], inn['at'][2], inn['size'][2] / 2, inn['size'][0] / 2, 14))
    sq = h['square']
    rects.append(rect(sq['at'][0], sq['at'][2], sq['size'] / 2, sq['size'] / 2, 8))
    river = h['river']
    rects.append((river['x1'] - 10, river['x2'] + 10, -10000, 10000))
    sw = h['swamp']
    rects.append(rect(sw['at'][0], sw['at'][2], sw['size'] / 2, sw['size'] / 2, 14))
    hill = h['hill']
    circles.append((hill['at'][0], hill['at'][2], hill['radius'] + 14))
    for wd in h.get('woods', {}).values():
        circles.append((wd['at'][0], wd['at'][2], wd['radius'] + 8))
    for road in h['roads'].values():
        a, b, wdt = road['from'], road['to'], road['width']
        n = int(math.hypot(b[0] - a[0], b[2] - a[2]) / 3) + 1
        for i in range(n + 1):
            t = i / n
            rects.append(rect(a[0] + (b[0] - a[0]) * t, a[2] + (b[2] - a[2]) * t, wdt / 2, wdt / 2, 5))
    for p in obst['regions']['H']['parts']:
        rects.append((p['minX'] - 4, p['maxX'] + 4, p['minZ'] - 4, p['maxZ'] + 4))
    return rects, circles, h['playableHalf']


def catalog_secret_controls(repo, obst):
    """Rects of the 0.4.2 secret puzzle controls (Util/AuthoredSecretRuntime places
    them around each secret's route anchor = its district center)."""
    secrets = json.loads((repo / 'content/0.4.2/catalog/secrets.json').read_text(encoding='utf-8'))
    puzzles = (repo / 'src/server/Util/SecretPuzzles.luau').read_text(encoding='utf-8')
    sites = {s['at'] for s in secrets} | set(re.findall(r'"([HSMA]\.D\d\d)"\s*\)', puzzles))
    out = []
    for site in sites:
        c = obst['regions'][site[0]]['centers'].get(site)
        if c:
            out.append((c[0] - 52, c[0] + 4, c[1] - 56, c[1] - 14))
    return out


def triplet_rect(x0, z0):
    """Three sites in a row (doors on one side, lineage plaques on the other)."""
    return (x0 - SPACING - 16, x0 + SPACING + 16, z0 - 16, z0 + 16)


def place_hollowmere(obst, repo):
    rects, circles, half = hollowmere_obstacles(obst)
    rects += catalog_secret_controls(repo, obst)
    centers = obst['regions']['H']['centers']
    placed = {}
    # occupancy raster (2-stud cells) + prefix sums: a rect query is O(1)
    cell, size = 2, (half * 2) // 2
    grid = [[0] * size for _ in range(size)]

    def paint(r):
        x0, x1 = max(0, int((r[0] + half) // cell)), min(size - 1, int((r[1] + half) // cell))
        z0, z1 = max(0, int((r[2] + half) // cell)), min(size - 1, int((r[3] + half) // cell))
        for gz in range(z0, z1 + 1):
            row = grid[gz]
            for gx in range(x0, x1 + 1):
                row[gx] = 1

    for r in rects:
        paint(r)
    for gz in range(size):
        cz = -half + gz * cell + 1
        for gx in range(size):
            cx = -half + gx * cell + 1
            if (cx > 192 and cx < 260) or any(math.hypot(cx - c[0], cz - c[1]) < c[2] for c in circles):
                grid[gz][gx] = 1

    def prefix():
        ps = [[0] * (size + 1) for _ in range(size + 1)]
        for gz in range(size):
            acc, row, above, out = 0, grid[gz], ps[gz], ps[gz + 1]
            for gx in range(size):
                acc += row[gx]
                out[gx + 1] = above[gx + 1] + acc
        return ps

    def blocked(ps, r):
        x0, x1 = int((r[0] + half) // cell), int((r[1] + half) // cell)
        z0, z1 = int((r[2] + half) // cell), int((r[3] + half) // cell)
        if x0 < 0 or z0 < 0 or x1 >= size or z1 >= size:
            return True
        return ps[z1 + 1][x1 + 1] - ps[z0][x1 + 1] - ps[z1 + 1][x0] + ps[z0][x0] > 0

    candidates = {}
    for district in [d for d in DISTRICTS if d.startswith('H.')]:
        cx, cz = centers[district]
        pts = [(math.hypot(gx - cx, gz - cz), gx, gz) for gx in range(-half + 70, half - 69, 2)
               for gz in range(-half + 40, half - 39, 2) if (gx + 46 > 196) == (cx > 256)]
        pts.sort()
        candidates[district] = pts

    def search(ps, district):
        for score, gx, gz in candidates[district]:
            if not blocked(ps, triplet_rect(gx, gz)):
                return (score, gx, gz)
        raise AssertionError(f'no free ground for {district}')

    # global greedy: the unit (district row) whose nearest free spot is closest
    # goes first; each district gets two rows of three sites
    todo = [d for d in DISTRICTS if d.startswith('H.')] * 2
    while todo:
        ps = prefix()
        found = sorted((search(ps, d), d) for d in set(todo))
        (_, x0, z0), district = found[0]
        cz = centers[district][1]
        placed.setdefault(district, []).append((z0, 'S' if cz >= z0 else 'N', x0))
        todo.remove(district)
        r = triplet_rect(x0, z0)
        paint((r[0] - 6, r[1] + 6, r[2] - 6, r[3] + 6))
    return placed


# ---------------------------------------------------------------------------
# 0.47 E: the other S / M / A districts (bible footprint, floor and rooms)
# ---------------------------------------------------------------------------

def site_rooms(b, w, d, locked):
    """Room zones of a site in site-local coordinates (x across, +z toward the
    door): entry strip at the front; exit strip at the back (a second doorway)
    or, for a locked site, beside the entry (the door is the way out); the
    other rooms side by side on their level: the ground band, the upper
    storey (floor 1), the basement (floor -1) or the roof terrace."""
    floor = b['placement']['floor']
    levels = {'ground': [], 'upper': [], 'basement': [], 'roof': []}
    for room in b['rooms']:
        rid = room['id']
        if rid in ('entry', 'exit'):
            continue
        if rid in ROOF_ROOMS:
            levels['roof'].append(rid)
        elif floor == 1 and rid != 'stairs':
            levels['upper'].append(rid)
        elif floor == -1 and rid != 'descent':
            levels['basement'].append(rid)
        else:
            levels['ground'].append(rid)
    out = []
    front = (d / 2 - STRIP / 2, STRIP)
    if locked:
        out.append(('entry', 'ground', -w / 4, front[0], w / 2, STRIP))
        out.append(('exit', 'ground', w / 4, front[0], w / 2, STRIP))
        band = (-d / 2, d / 2 - STRIP)
    else:
        out.append(('entry', 'ground', 0, front[0], w, STRIP))
        out.append(('exit', 'ground', 0, -d / 2 + STRIP / 2, w, STRIP))
        band = (-d / 2 + STRIP, d / 2 - STRIP)
    spans = {'ground': (band, (-w / 2, w / 2)), 'upper': ((-d / 2, d / 2), (-w / 2 + WELL, w / 2)),
             'basement': ((-d / 2, d / 2), (-w / 2 + WELL, w / 2)), 'roof': ((-d / 2, d / 2), (-w / 2, w / 2))}
    for level, ids in levels.items():
        (z0, z1), (x0, x1) = spans[level]
        if level == 'ground' and floor != 0:
            x1 = -w / 2 + WELL  # the stair / descent well along the left wall
        step = (x1 - x0) / max(1, len(ids))
        for i, rid in enumerate(ids):
            out.append((rid, level, x0 + step * (i + 0.5), (z0 + z1) / 2, step, z1 - z0))
    assert sorted(r[0] for r in out) == sorted(r['id'] for r in b['rooms']), b['id']
    return out


def level_y(level, height):
    return {'ground': 0.4, 'upper': STOREY + 0.5, 'basement': -BASEMENT + 0.4, 'roof': height + 1}[level]


def place_e_district(district, center, buildings):
    """Six sites on a 160 x E_ANNEX_DEPTH annex on the outer edge of the
    district cell: sites 1-3 face the lane from the cell side, 4-6 from the
    far side; the lane between their fronts is E_LANE wide (room for a boss
    arena in front of site 6, BossArena047)."""
    region = district[0]
    cx, cz = center
    sign = -1 if cz == 0 else 1  # row 0 of the grid grows south, row 1 north
    edge = cz + sign * 80
    annex = {'district': district, 'at': (cx, -0.65, edge + sign * E_ANNEX_DEPTH / 2), 'size': (160, 1, E_ANNEX_DEPTH)}
    out = []
    for row, order in enumerate(E_ROWS):
        specs = [buildings[f'GDE.Site.{district}.{i}'] for i in order]
        widths = [b['placement']['suggested_footprint_studs'][0] + 4 for b in specs]
        gap = (160 - sum(widths)) / (len(widths) + 1)
        assert gap >= 8, district
        x = cx - 80 + gap
        for index, b, width in zip(order, specs, widths):
            w, d = b['placement']['suggested_footprint_studs']
            floor = b['placement']['floor']
            height = STOREY * 2 if floor == 1 else STOREY
            if row == 0:  # front at E_FRONT from the cell edge, facing out
                u, out_dir = E_FRONT - d / 2, sign
            else:  # front across the lane, facing back toward the cell
                u, out_dir = E_FRONT + E_LANE + d / 2, -sign
            access = ACCESS[b['access']]
            site = {'id': b['id'], 'district': district, 'region': region, 'name': b['name'], 'kind': b['kind'],
                    'access': access, 'x': x + width / 2, 'z': edge + sign * u,
                    'facing': 'S' if out_dir > 0 else 'N', 'host': None, 'ground': 0, 'roof': 0, 'sockets': [],
                    'size': (w, height, d), 'floor': floor, 'rooms': []}
            assert b['id'].endswith(f'.{index}') and (access == 'restricted') == (index == 6), b['id']
            for rid, level, lx, lz, sx, sz in site_rooms(b, w, d, access == 'restricted'):
                wx, _, wz = to_world(site, lx, lz)
                site['rooms'].append({'id': rid, 'level': level, 'at': (wx, level_y(level, height), wz),
                                      'size': (sx, 0, sz)})
            out.append(site)
            x += width + gap
    return out, annex


# ---------------------------------------------------------------------------
# Generation
# ---------------------------------------------------------------------------

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--bible', required=True)
    ap.add_argument('--obstacles', required=True)
    ap.add_argument('--repo', default='.')
    args = ap.parse_args()
    repo = Path(args.repo)
    data = Path(args.bible) / D_DATA
    load = lambda name: json.loads((data / name).read_text(encoding='utf-8'))  # noqa: E731
    buildings = {b['id']: b for b in load('Buildings_280.json')}
    secrets = [s for s in load('Secrets_120.json') if s['id'].startswith('GDE.')]
    rituals = load('Rituals_40.json')
    lineages = load('Lineage_Discoveries_49.json')
    obst = json.loads(Path(args.obstacles).read_text(encoding='utf-8'))
    with open(repo / 'docs/audits/0.47/B/SOCKETS.csv', encoding='utf-8', newline='') as f:
        planned = [r for r in csv.DictReader(f) if r['status'] == 'PLANNED' and r['district'] in DISTRICTS]
    catalog = (repo / 'src/shared/Config/Items/Catalog047.luau').read_text(encoding='utf-8')
    kinds = dict(re.findall(r'id = "(GDE\.[^"]+)",\s*kind = "(\w+)"', catalog))
    pool_src = (repo / 'src/shared/Config/DistrictPoolItems.luau').read_text(encoding='utf-8')
    pools = {}
    for pid, body in re.findall(r'\["(GDE\.Pool\.[^"]+)"\] = \{(.*?)\n\t\}', pool_src, re.S):
        pools[pid] = [(i, int(w)) for i, w, c in
                      re.findall(r'id = "([^"]+)", weight = (\d+)(, condition = "\w+")?', body) if not c]

    # site positions -------------------------------------------------------
    hollow = place_hollowmere(obst, repo)
    sites, annexes = [], []
    for district in DISTRICTS:
        region = district[0]
        cx, cz = obst['regions'][region]['centers'][district]
        if region == 'H':
            rows = hollow[district]
        else:
            sign = -1 if cz == 0 else 1  # row 0 grows south, row 1 north (outer edge)
            lane = cz + sign * 132
            annexes.append({'district': district, 'at': (cx, -0.65, lane), 'size': (160, 1, 104)})
            rows = [(lane - sign * 22, 'N' if sign < 0 else 'S', cx), (lane + sign * 22, 'S' if sign < 0 else 'N', cx)]
        for index in range(1, 7):
            sid = f'GDE.Site.{district}.{index}'
            b = buildings[sid]
            z, facing, x0 = rows[(index - 1) // 3]
            x = x0 + ((index - 1) % 3 - 1) * SPACING
            sites.append({'id': sid, 'district': district, 'region': region, 'name': b['name'], 'kind': b['kind'],
                          'access': ACCESS[b['access']], 'x': x, 'z': z, 'facing': facing,
                          'host': HOSTS.get(sid), 'ground': 0, 'roof': 0, 'sockets': [],
                          'size': (W, HGT, D), 'floor': 0, 'rooms': []})
    for district in E_DISTRICTS:
        e_sites, annex = place_e_district(district, obst['regions'][district[0]]['centers'][district], buildings)
        sites += e_sites
        annexes.append(annex)
    by_site = {s['id']: s for s in sites}
    batch = set(DISTRICTS)

    # sockets ----------------------------------------------------------------
    host_used = {}
    for row in sorted(planned, key=lambda r: r['planning_id']):
        site = by_site[row['site_id']]
        entry = {'id': row['planning_id'], 'archetype': row['candidate_container_type'], 'pool': row['planned_pool']}
        if site['host']:
            k = host_used.get(site['host'], 0)
            host_used[site['host']] = k + 1
            entry['at'] = HOST_SLOTS[site['host']][k]
        else:
            k = len(site['sockets'])
            entry['at'] = to_world(site, -8 + 4 * k, -6.5)
        site['sockets'].append(entry)

    def slot(site, kind):
        if kind == 'roof':
            lx, lz = ROOF[site['roof']]
            site['roof'] += 1
            return to_world(site, lx, lz, HGT + 1)
        lx, lz = GROUND[site['ground']]
        site['ground'] += 1
        return to_world(site, lx, lz)

    # secrets -----------------------------------------------------------------
    out_secrets = []
    used_rewards = set()
    for s in secrets:
        if s['district_id'] not in DISTRICTS:
            continue
        steps = []
        for i, st in enumerate(s['steps']):
            kind = ('examine', 'rooftop', 'compartment')[i]
            steps.append({'site': st['site_id'], 'kind': kind, 'action': st['action'],
                          'at': slot(by_site[st['site_id']], 'roof' if kind == 'rooftop' else 'ground')})
        reward = s['reward_item'] if s['reward_item'] in kinds else None
        if not reward:
            for kind_pref in ('Rare', 'Trade', 'Work'):
                cands = sorted(i for i, _ in pools.get(f'GDE.Pool.{s["district_id"]}.{kind_pref}', [])
                               if kinds.get(i) in ('Valuable', 'Trinket', 'Wand', 'Armor') and i not in used_rewards)
                if cands:
                    reward = cands[0]
                    break
        assert reward, s['id']
        used_rewards.add(reward)
        out_secrets.append({'id': s['id'], 'district': s['district_id'], 'region': s['district_id'][0],
                            'name': s['name'], 'clue': s['clue'], 'reveal': s.get('reward_reveal') or s['story_reveal'],
                            'story': s['story_reveal'], 'bibleReward': s['reward_item'], 'reward': reward,
                            'steps': steps})

    # rites -------------------------------------------------------------------
    out_rites, strings, runes = [], list(SERVICE_STRINGS), []
    for r in rituals:
        site = by_site.get(r['site_id'])
        if not site or site['district'] not in batch:
            continue
        c = compact(site['district'])
        rune = f'Rite{c}'
        runes.append({'id': rune, 'title': f'Rune.{rune}.Title', 'text': f'Rune.{rune}.Text'})
        strings += [(f'Rune.{rune}.Title', r['name']), (f'Rune.{rune}.Text', r['steps'][0]['action']),
                    (f'Explore.RiteClue.{c}', r['steps'][1]['action'])]
        fixtures = []
        for (lx, lz), kind in zip(RITE, ('RuneRead', 'Detect', 'Ground')):
            fixtures.append({'kind': kind, 'at': to_world(site, lx, lz)})
        out_rites.append({'id': r['id'], 'site': site['id'], 'secret': r['result']['target_id'], 'name': r['name'],
                          'rune': rune, 'clue': f'Explore.RiteClue.{c}', 'release': r['steps'][2]['action'],
                          'fixtures': fixtures})

    # lineage inscriptions ----------------------------------------------------
    out_lineage = []
    per_site = {}
    for entry in lineages:
        site = by_site.get(entry['site_id'])
        if not site or site['district'] not in batch:
            continue
        k = per_site.get(site['id'], 0)
        per_site[site['id']] = k + 1
        lid = entry['lineage'].replace(' ', '')  # Config/Lineages id (display name without spaces)
        rune = f'Lineage{lid}'
        runes.append({'id': rune, 'title': f'Rune.{rune}.Title', 'text': f'Rune.{rune}.Text',
                      'lineage': lid})
        what = entry['interaction'].replace('inspect ', '').replace(' using Read Rune', '')
        strings += [(f'Rune.{rune}.Title', f'{entry["lineage"]} Record'),
                    (f'Rune.{rune}.Text', f'A {entry["family"]}-family {what} at {site["name"]}: {entry["lore"]}'),
                    (f'Explore.Lineage.{lid}',
                     f'As {entry["lineage"]}, you read the {what} as your own family\'s record. '
                     'It is written into your lineage journal.')]
        out_lineage.append({'id': entry['id'], 'lineage': lid, 'site': site['id'], 'rune': rune,
                            'at': to_world(site, -9 + 3 * k, -11.5)})

    # self-check: nothing of ours overlaps itself ------------------------------
    boxes = [(s['id'], s['region'], rect(s['x'], s['z'], s['size'][0] / 2 + 3, s['size'][2] / 2 + 3)) for s in sites]
    for i, (a, ga, ra) in enumerate(boxes):
        for b, gb, rb in boxes[i + 1:]:
            assert ga != gb or not hit(ra, rb), f'{a} overlaps {b}'
    # ...nor anything AuthoredWorld builds in S / M / A (cells, roads, gates, spawns, sockets)
    for sid, region, r in boxes:
        if region != 'H':
            for p in obst['regions'][region]['parts']:
                assert not hit(r, (p['minX'], p['maxX'], p['minZ'], p['maxZ'])), f'{sid} overlaps {p["name"]}'

    write_config(repo, sites, annexes, out_secrets, out_rites, out_lineage, runes)
    write_strings(repo, strings)
    print(f'{len(sites)} sites in {len(SITE_DISTRICTS)} districts ({len(DISTRICTS)} explored), '
          f'{sum(len(s["sockets"]) for s in sites)} sockets, {len(out_secrets)} secrets, '
          f'{len(out_rites)} rites, {len(out_lineage)} lineage inscriptions, {len(strings)} strings')
    for d, v in hollow.items():
        print(d, v)


def write_config(repo, sites, annexes, secrets, rites, lineage, runes):
    L = [
        '--!strict',
        '-- 0.47 D03 functional exploration: the representative batch (docs/audits/0.47/D/EXPLORE.md).',
        '-- GENERATED by tools/audit/explore047.py from the bible candidates (Buildings_280,',
        '-- Secrets_120, Rituals_40, Lineage_Discoveries_49) and B02 SOCKETS.csv: edit the',
        '-- generator, not this file. Ids are the bible ids and are stable (receipts and',
        '-- saves name them). Every position is a world position in its region; the',
        f'-- placements, site size, step kinds and reward fallbacks are {DEFAULT}.',
        '-- Built by Util/ExploreWorld (MapBuilderService) when AuthoredWorld, the',
        '-- region flag and Exploration047 are on; run by ExplorationService.',
        '--',
        '-- Site: a greybox building (Size, door toward Facing: "S" = +Z, "N" = -Z) with',
        '--   its planned loot sockets (GDE.Socket.*: LootTables.SocketArchetypes +',
        '--   DistrictLootPool). access: public | commission (district permit) | route |',
        '--   restricted (locked: break-in / lockpick / window through EntryService).',
        '--   host = a retained building that holds the sockets instead (B02).',
        '--   size = walls (x across, y above ground, z deep). floor = the level of its',
        '--   work room (1 = an upper storey reached by inner stairs, -1 = a basement',
        '--   reached down a descent well). rooms = the bible rooms as zones (0.47 E',
        '--   SITES: the S / M / A districts outside the explored batch get all six',
        '--   Buildings_280 sites with the bible footprint, floor and rooms, buildings',
        '--   only; the explored batch keeps the D03 greybox, Size, floor 0, no rooms).',
        '-- Secret: three ordered steps (examine a marking, search a rooftop, open a',
        '--   compartment) at the bible step sites; once per account (receipt',
        '--   discovery:<id> + claim CLAIM.<id>, FD46-03); Atlas entry via Config/Secrets.',
        '-- Rite: Read Rune -> Detect Resonance -> Ground Conduit at its site, in order;',
        '--   completing it solves step 1 of its secret (the spell route).',
        '-- Lineage: a Read Rune inscription (Config/Runes); a reader of that lineage',
        '--   also gets the lineage journal entry (unlock LineageLore_<lineage>).',
        '',
        'local V = Vector3.new',
        '',
        'export type Socket = { id: string, archetype: string, pool: string, at: Vector3 }',
        '-- level: ground | upper | basement | roof; at = zone center on that level',
        '-- (its floor top); size = zone extent (x, 0, z)',
        'export type Room = { id: string, level: string, at: Vector3, size: Vector3 }',
        'export type Site = {',
        '\tid: string,',
        '\tdistrict: string,',
        '\tregion: string,',
        '\tname: string,',
        '\tkind: string,',
        '\taccess: string,',
        '\tat: Vector3,',
        '\tfacing: string,',
        '\thost: string?,',
        '\tsockets: { Socket },',
        '\tsize: Vector3,',
        '\tfloor: number,',
        '\trooms: { Room },',
        '}',
        'export type Step = { site: string, kind: string, action: string, at: Vector3 }',
        'export type Secret = {',
        '\tid: string,',
        '\tdistrict: string,',
        '\tregion: string,',
        '\tname: string,',
        '\tclue: string,',
        '\treveal: string,',
        '\tstory: string,',
        '\tbibleReward: string, -- the bible artifact (Chapter C template pending)',
        '\treward: string, -- runtime item granted once (bibleReward when templated)',
        '\tsteps: { Step },',
        '}',
        'export type Fixture = { kind: string, at: Vector3 }',
        'export type Rite = {',
        '\tid: string,',
        '\tsite: string,',
        '\tsecret: string,',
        '\tname: string,',
        '\trune: string,',
        '\tclue: string,',
        '\trelease: string,',
        '\tfixtures: { Fixture },',
        '}',
        'export type Lineage = { id: string, lineage: string, site: string, rune: string, at: Vector3 }',
        'export type Annex = { district: string, at: Vector3, size: Vector3 }',
        'export type Rune = { id: string, title: string, text: string, lineage: string? }',
        '',
        f'local SIZE = V({W}, {HGT}, {D}) -- {DEFAULT}',
        '',
        '-- the explored batch (sockets, secrets, rites, lineage, district records)',
        'local districts: { string } = { ' + ', '.join(lua_str(d) for d in DISTRICTS) + ' }',
        '-- every district whose six Buildings_280 sites are built (0.47 E SITES)',
        'local siteDistricts: { string } = { ' + ', '.join(lua_str(d) for d in SITE_DISTRICTS) + ' }',
        '',
        '-- Greybox ground on the outer edge of a district cell (regions without a layout).',
        'local annexes: { Annex } = {',
    ]
    for a in annexes:
        L.append(f'\t{{ district = {lua_str(a["district"])}, at = {vec(a["at"])}, size = {vec(a["size"])} }},')
    L += ['}', '', 'local sites: { Site } = {']
    for s in sites:
        L.append('\t{')
        for k in ('id', 'district', 'region', 'name', 'kind', 'access'):
            L.append(f'\t\t{k} = {lua_str(s[k])},')
        L.append(f'\t\tat = {vec((s["x"], 0, s["z"]))},')
        L.append(f'\t\tfacing = {lua_str(s["facing"])},')
        L.append(f'\t\tsize = {vec(s["size"])},')
        L.append(f'\t\tfloor = {s["floor"]},')
        if s['rooms']:
            L.append('\t\trooms = {')
            for r in s['rooms']:
                L.append(f'\t\t\t{{ id = {lua_str(r["id"])}, level = {lua_str(r["level"])}, '
                         f'at = {vec(r["at"])}, size = {vec(r["size"])} }},')
            L.append('\t\t},')
        else:
            L.append('\t\trooms = {},')
        if s['host']:
            L.append(f'\t\thost = {lua_str(s["host"])},')
        L.append('\t\tsockets = {')
        for k in s['sockets']:
            L.append(f'\t\t\t{{ id = {lua_str(k["id"])}, archetype = {lua_str(k["archetype"])}, '
                     f'pool = {lua_str(k["pool"])}, at = {vec(k["at"])} }},')
        L += ['\t\t},', '\t},']
    L += ['}', '', 'local secrets: { Secret } = {']
    for s in secrets:
        L.append('\t{')
        for k in ('id', 'district', 'region', 'name', 'clue', 'reveal', 'story', 'bibleReward', 'reward'):
            L.append(f'\t\t{k} = {lua_str(s[k])},')
        L.append('\t\tsteps = {')
        for st in s['steps']:
            L.append(f'\t\t\t{{ site = {lua_str(st["site"])}, kind = {lua_str(st["kind"])}, '
                     f'action = {lua_str(st["action"])}, at = {vec(st["at"])} }},')
        L += ['\t\t},', '\t},']
    L += ['}', '', 'local rites: { Rite } = {']
    for r in rites:
        L.append('\t{')
        for k in ('id', 'site', 'secret', 'name', 'rune', 'clue', 'release'):
            L.append(f'\t\t{k} = {lua_str(r[k])},')
        L.append('\t\tfixtures = {')
        for f in r['fixtures']:
            L.append(f'\t\t\t{{ kind = {lua_str(f["kind"])}, at = {vec(f["at"])} }},')
        L += ['\t\t},', '\t},']
    L += ['}', '', 'local lineage: { Lineage } = {']
    for e in lineage:
        L.append(f'\t{{ id = {lua_str(e["id"])}, lineage = {lua_str(e["lineage"])}, site = {lua_str(e["site"])}, '
                 f'rune = {lua_str(e["rune"])}, at = {vec(e["at"])} }},')
    L += ['}', '', 'local runes: { Rune } = {']
    for r in runes:
        extra = f', lineage = {lua_str(r["lineage"])}' if r.get('lineage') else ''
        L.append(f'\t{{ id = {lua_str(r["id"])}, title = {lua_str(r["title"])}, text = {lua_str(r["text"])}{extra} }},')
    L += [
        '}',
        '',
        'local siteById: { [string]: Site } = {}',
        'for _, site in sites do',
        '\tassert(not siteById[site.id], `Duplicate site {site.id}`)',
        '\tsiteById[site.id] = site',
        'end',
        'local secretById: { [string]: Secret } = {}',
        'for _, secret in secrets do',
        '\tassert(not secretById[secret.id], `Duplicate secret {secret.id}`)',
        '\tsecretById[secret.id] = secret',
        'end',
        'local riteById: { [string]: Rite } = {}',
        'for _, rite in rites do',
        '\triteById[rite.id] = rite',
        'end',
        'local function deepFreeze(t: any): any',
        '\tfor _, v in t do',
        '\t\tif type(v) == "table" and not table.isfrozen(v) then',
        '\t\t\tdeepFreeze(v)',
        '\t\tend',
        '\tend',
        '\treturn table.freeze(t)',
        'end',
        '',
        'return deepFreeze({',
        '\tSize = SIZE,',
        '\tDistricts = districts,',
        '\tSiteDistricts = siteDistricts,',
        f'\tStorey = {STOREY}, -- {DEFAULT}: one storey; a floor 1 site has two',
        f'\tBasementDepth = {BASEMENT}, -- {DEFAULT}: below ground, a floor -1 site',
        f'\tWell = {WELL}, -- {DEFAULT}: the stair / descent well along the left wall',
        '\tAnnexes = annexes,',
        '\tSites = sites,',
        '\tSecrets = secrets,',
        '\tRites = rites,',
        '\tLineage = lineage,',
        '\tRunes = runes,',
        '\tSiteById = siteById,',
        '\tSecretById = secretById,',
        '\tRiteById = riteById,',
        '\t-- receipt + durable claim of a secret (once per account, FD46-03)',
        '\tReceiptPrefix = "discovery:",',
        '\tClaimPrefix = "CLAIM.",',
        '\tLineageUnlockPrefix = "LineageLore_",',
        '})',
        '',
    ]
    (repo / 'src/shared/Config/Exploration047.luau').write_text('\n'.join(L), encoding='utf-8', newline='\n')


BEGIN = '\t\t-- 0.47 D03 exploration (generated by tools/audit/explore047.py; begin)'
END = '\t\t-- 0.47 D03 exploration (generated; end)'


def write_strings(repo, strings):
    path = repo / 'src/shared/Config/Strings.luau'
    src = path.read_text(encoding='utf-8')
    block = [BEGIN] + [f'\t\t[{lua_str(k)}] = {lua_str(v)},' for k, v in strings] + [END]
    if BEGIN in src:
        head, _, rest = src.partition(BEGIN)
        _, _, tail = rest.partition(END + '\n')
        src = head + '\n'.join(block) + '\n' + tail
    else:
        anchor = '\t\t["Provenance.Held"]'
        i = src.index(anchor)
        j = src.index('\n', i) + 1
        src = src[:j] + '\n'.join(block) + '\n' + src[j:]
    path.write_text(src, encoding='utf-8', newline='\n')


if __name__ == '__main__':
    main()
