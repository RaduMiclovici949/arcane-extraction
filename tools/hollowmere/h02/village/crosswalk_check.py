"""Check that every row of the village-core crosswalk resolves to something placed in the export layout.

python -I -X utf8 tools/hollowmere/h02/village/crosswalk_check.py <layout.json> [--md <out.md>]
A row resolves when its stable id is placed in the row's host:
- a socket with exactly that id, or a sub-socket `<id>.<role>` (an NPC's work / home / bed, a site's entry);
- ids with spaces match without them, case-insensitively (`Hobb Ember` -> `HobbEmber.work`);
- `<Enemy> xN` rows: N enemy_spawn sockets of that enemy;
- legacy building rows: the new building (Pxx target) or underground (Uxx sockets) exists.
The host check: the socket must sit in the target named by the row (Pxx), in UNDER for Uxx, in SITE for streets/square.
Exit 1 when any row is unresolved.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "../../../.."))
lay = json.load(open(sys.argv[1], encoding="utf-8"))
md = sys.argv[sys.argv.index("--md") + 1] if "--md" in sys.argv else None
rows = [l for l in open(os.path.join(REPO, "docs/production/hollowmere/H02/masterplan/CROSSWALK.md"), encoding="utf-8")
        if l.startswith("| ") and "`" in l]
where = {}
for t, v in lay["targets"].items():
    for s in v["sockets"]:
        where.setdefault(s["id"], []).append((t, s))


def host_of(loc):
    m = re.match(r"(P\d\d)", loc)
    if m:   # a plot built only as a mass in this batch (P10 Town Hall) lives in the site works
        return {m.group(1)} if m.group(1) in lay["targets"] else {"SITE"}
    if re.match(r"U0\d", loc):
        return {"UNDER"}
    return {"SITE"}


out, bad = [], 0
for r in rows:
    c = [x.strip() for x in r.strip().strip("|").split("|")]
    kind, sid, loc = c[0], re.findall(r"`([^`]+)`", c[1])[0], c[3]
    hosts = host_of(loc)
    hit = []
    m = re.match(r"(\w+) x(\d+)$", sid)
    if m:
        n = [k for k, v in where.items() for t, s in v if s.get("enemy") == m.group(1) and t in hosts]
        hit = n if len(n) >= int(m.group(2)) else []
    elif kind == "legacy building":
        p = re.match(r"(P\d\d)", loc)
        hit = [p.group(1)] if p and p.group(1) in lay["targets"] else [k for k in where if k.startswith(loc[:3] + ".")]
    else:
        keys = {sid.lower(), sid.replace(" ", "").lower()}
        hit = [k for k, v in where.items() if any(k.lower() == q or k.lower().startswith(q + ".") for q in keys)
               and any(t in hosts for t, _ in v)]
    ok = bool(hit)
    bad += not ok
    out.append((kind, sid, loc, ok, ", ".join(sorted(set(hit)))[:90]))
print(f"crosswalk rows {len(out)}, resolved {len(out) - bad}, unresolved {bad}")
for o in out:
    if not o[3]:
        print("UNRESOLVED", o[:3])
if md:
    with open(md, "w", encoding="utf-8", newline="\n") as f:
        f.write(f"Village-core crosswalk check ({lay.get('revision')}): {len(out) - bad} / {len(out)} rows resolved.\n\n")
        f.write("| Kind | Stable id | Host | Resolved by |\n|---|---|---|---|\n")
        for kind, sid, loc, ok, h in out:
            f.write(f"| {kind} | `{sid}` | {loc} | {h if ok else '**UNRESOLVED**'} |\n")
sys.exit(1 if bad else 0)
