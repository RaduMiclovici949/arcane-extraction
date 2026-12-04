"""0.47 E SITES: reconcile every Buildings_280 record with its runtime binding.

    python -I tools/audit/sites047_reconcile.py --bible <bible root> [--repo .]

Reads the bible Buildings_280.json (untrusted data: JSON only) and the
generated src/shared/Config/Exploration047.luau, and rewrites the generated
reconciliation block of docs/audits/0.47/E/SITES.md: one row per record,
bible id -> runtime binding (the Exploration047 site, the region map that
builds it) -> status. A record is only SPEC-BUILT when Exploration047 holds it
with its bible footprint, floor and rooms (since 0.47 E OB-D-01 all 240 are);
the *.HOME.* neighborhood briefs are bound by Config/HomeSites047 (0.47 F
housing, OB-F-02): BUILT with their station booths, OPEN with the
obligation that owns their missing function, or ACCEPTED_BLOCKED when founder
FA-0.47-11 removed the public facility (Community workshop, Reading room,
Public garden, Maintenance court: OB-F-61).
"""
import argparse
import json
import re
from pathlib import Path

DATA = 'Chapters/0.47D_Quests_NPCs_and_Exploration/Data/Buildings_280.json'
MAPS = {'H': 'Map1 (Hollowmere)', 'S': 'Silverport', 'M': 'Moonspire', 'A': 'AstralDominion'}
BEGIN = '<!-- sites047_reconcile: begin (generated; do not edit) -->'
END = '<!-- sites047_reconcile: end -->'


def parse_sites(src):
    """id -> {at, size, floor, rooms, host} from the generated config."""
    out = {}
    body = src.split('local sites: { Site } = {', 1)[1].split('\nlocal secrets', 1)[0]
    for block in re.split(r'\n\t\{\n', body)[1:]:
        sid = re.search(r'id = "(GDE\.Site\.[^"]+)"', block)
        if not sid:
            continue
        at = re.search(r'\tat = V\(([-\d.]+), [-\d.]+, ([-\d.]+)\)', block)
        size = re.search(r'size = V\(([-\d.]+), ([-\d.]+), ([-\d.]+)\),\n\t\tfloor', block)
        floor = re.search(r'floor = (-?\d+)', block)
        host = re.search(r'host = "([^"]+)"', block)
        rooms = len(re.findall(r'\{ id = "\w+", level = ', block))
        sockets = len(re.findall(r'id = "GDE\.Socket\.', block))
        out[sid.group(1)] = {'at': (at.group(1), at.group(2)), 'size': (size.group(1), size.group(3)),
                             'floor': int(floor.group(1)), 'rooms': rooms, 'host': host and host.group(1),
                             'sockets': sockets}
    return out


# The ten bible brief kinds by HOME.<n> (Config/HomeSites047 holds the kept ones and
# the station types their booths use); `removed` = founder FA-0.47-11 (OB-F-61)
KINDS = [
    {'kind': 'Arrival lodge', 'booths': ['TravelTavern'], 'open': None},
    {'kind': 'Property registry', 'booths': ['PropertyRow'], 'open': None},
    {'kind': 'Community workshop', 'removed': 'FA-0.47-11'},
    {'kind': 'Reading room', 'removed': 'FA-0.47-11'},
    {'kind': 'Public garden', 'removed': 'FA-0.47-11'},
    {'kind': 'Furnishing showroom', 'booths': ['Showroom'], 'open': None},
    {'kind': 'Guest gallery', 'booths': ['PropertyRow'], 'open': None},
    {'kind': 'Courier kiosk', 'booths': ['Stash'], 'open': None},
    {'kind': 'Maintenance court', 'removed': 'FA-0.47-11'},
    {'kind': 'Quiet pavilion', 'booths': [], 'open': None},
]


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--bible', required=True)
    ap.add_argument('--repo', default='.')
    args = ap.parse_args()
    repo = Path(args.repo)
    records = json.loads((Path(args.bible) / DATA).read_text(encoding='utf-8'))
    sites = parse_sites((repo / 'src/shared/Config/Exploration047.luau').read_text(encoding='utf-8'))
    home_text = (repo / 'src/shared/Config/HomeSites047.luau').read_text(encoding='utf-8')
    home_sites = {f'GDE.Site.{r}.HOME.{i}' for r in 'HSMA' for i in range(1, 11)} if 'local KINDS' in home_text else set()
    rows, counts = [], {}
    for r in records:
        rid = r['id']
        site = sites.get(rid)
        if site:
            where = f'`Exploration047` ({site["at"][0]}, {site["at"][1]}) {site["size"][0]}x{site["size"][1]}'
            assert site['rooms'], f'{rid} has no bible rooms'
            status = f'SPEC-BUILT: bible footprint, floor {site["floor"]}, {site["rooms"]} rooms, {site["sockets"]} sockets'
            if site['host']:
                status += f'; sockets in retained host {site["host"]}'
            binding = f'{where}; {MAPS[r["region"]]}'
        elif '.HOME.' in rid and rid in home_sites:
            hub, idx = rid.split('.')[2] + '.HOME', int(rid.rsplit('.', 1)[1])
            kind = KINDS[idx - 1]
            assert r['name'].endswith(kind['kind']), f'{rid}: bible name {r["name"]} vs {kind["kind"]}'
            if kind.get('removed'):
                binding = f'none: public facility removed by founder {kind["removed"]} (its activity runs at home)'
                status = 'ACCEPTED_BLOCKED: OB-F-61'
            elif kind['open']:
                binding, status = f'`HomeSites047` (hub `{hub}`), not placed', f'OPEN: {kind["open"]} (function in a later lane)'
            else:
                booths = ', '.join(kind['booths']) or 'seats + quiet zone'
                binding = f'`HomeSites047` / `Util/HomeSites` (hub `{hub}` site row, slot {idx}); {booths}'
                status = 'BUILT (0.47 F)'
        elif '.HOME.' in rid:
            binding, status = f'none (hub `{r["district_id"]}` has no brief buildings)', 'NO BINDING: OB-F-02'
        else:
            binding, status = 'none', 'MISSING'
        key = 'SPEC-BUILT' if site else status.split(':')[0]
        counts[key] = counts.get(key, 0) + 1
        rows.append(f'| {rid} | {r["name"]} | {binding} | {status} |')
    summary = ', '.join(f'{k} {v}' for k, v in sorted(counts.items()))
    block = [BEGIN, '', f'{len(records)} records: {summary}.', '',
             '| Bible id | Name | Runtime binding (center x, z; WxD; region map) | Status |', '|---|---|---|---|']
    block += rows + ['', END]
    path = repo / 'docs/audits/0.47/E/SITES.md'
    text = path.read_text(encoding='utf-8')
    if BEGIN in text:
        head, _, rest = text.partition(BEGIN)
        _, _, tail = rest.partition(END)
        text = head + '\n'.join(block) + tail
    else:
        text = text.rstrip('\n') + '\n\n' + '\n'.join(block) + '\n'
    path.write_text(text, encoding='utf-8', newline='\n')
    print(f'{len(records)} records: {summary}')
    assert counts.get('MISSING', 0) == 0, 'a district site has no binding'


if __name__ == '__main__':
    main()
