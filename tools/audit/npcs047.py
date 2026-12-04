"""0.47 D01: reconcile the bible NPC roster (NPCs_180) with the 101 runtime NPCs
(content/0.4.2/catalog/npcs.json) and generate the 79 new runtime NPCs.

Matching: exact id, then alias (legacy fixture / quest giver ids such as
"Pip"), then normalized name. Unmatched candidates are new runtime NPCs and keep
their bible id (GDE.NPC.*) as the runtime id, so other lanes can reference them.

Outputs (run stylua on src afterwards):
  src/server/Config/NpcRoster047.luau        79 NPCs, derived anchors, rumors
  src/shared/Config/Strings.luau             dialogue block (between markers)
  docs/audits/0.47/D/NPCS.csv                candidate id -> runtime id / method

Anchors: the bible's GDE.Site.* / private_rest anchors have no runtime part
yet. Each one is DERIVED from a real catalog anchor of the same district
(placed by the existing builders, Util/AuthoredWorld) plus a small offset
inside that district's anchor grid. A part that already carries the GDE anchor
id (bound later by the exploration lane) wins over the derived spot.

usage: python -I -X utf8 tools/audit/npcs047.py <bible_root> <repo_root>"""
import csv, json, os, re, sys
from collections import Counter

BIBLE, WT = sys.argv[1], sys.argv[2]
DATA = os.path.join(BIBLE, "Chapters/0.47D_Quests_NPCs_and_Exploration/Data")
CAT = os.path.join(WT, "content/0.4.2/catalog")


def load(path):
    return json.load(open(path, encoding="utf8"))


candidates = load(os.path.join(DATA, "NPCs_180.json"))
bindings = {b["npc_id"]: b for b in load(os.path.join(DATA, "NPC_Anchor_Bindings_79.json"))}
rumors = load(os.path.join(DATA, "Rumors_40.json"))
wildlife = load(os.path.join(DATA, "Wildlife_32.json"))
quests400 = load(os.path.join(DATA, "Quests_400.json"))
runtime = load(os.path.join(CAT, "npcs.json"))
anchors = load(os.path.join(CAT, "anchors.json"))

# ---------------------------------------------------------------- reconcile
by_id = {n["id"]: n for n in runtime}
by_name = {}
for n in runtime:
    by_name.setdefault(n["name"].casefold().strip(), n["id"])

# Legacy short ids (Config/NpcSchedules fixture keys, Config/Quests givers).
aliases = {}
for path in ("src/shared/Config/NpcSchedules.luau", "src/shared/Config/Quests.luau"):
    text = open(os.path.join(WT, path), encoding="utf8").read()
    for alias in set(re.findall(r'giver = "(\w+)"', text)) | set(re.findall(r"^\t(\w+) = \{$", text, re.M)):
        for n in runtime:
            words = re.findall(r"\w+", n["name"])
            if alias in words:
                aliases.setdefault(alias, n["id"])

rows = []
new = []
for c in candidates:
    if c["id"] in by_id:
        rows.append((c["id"], c["name"], "existing", c["id"], "exact id"))
        continue
    words = re.findall(r"\w+", c["name"])
    alias = next((aliases[w] for w in words if w in aliases), None)
    if alias:
        rows.append((c["id"], c["name"], "existing", alias, "alias"))
        continue
    named = by_name.get(c["name"].casefold().strip())
    if named:
        rows.append((c["id"], c["name"], "existing", named, "name"))
        continue
    rows.append((c["id"], c["name"], "new", c["id"], "new (bible id kept)"))
    new.append(c)

matched = {r[3] for r in rows if r[2] == "existing"}
assert matched == set(by_id), f"existing NPCs not matched: {sorted(set(by_id) - matched)}"
assert len(new) == 79, f"expected 79 new NPCs, got {len(new)}"

# ------------------------------------------------------------ anchors
by_site = {}
for a in anchors:
    by_site.setdefault(a["site"], []).append(a)
for rows_ in by_site.values():
    rows_.sort(key=lambda r: r["id"].encode())
anchor_ids = {a["id"] for a in anchors}


def site_anchor(district, kind):
    for r in by_site[district]:
        if r["kind"] == kind:
            return r["id"]
    raise SystemExit(f"no {kind} anchor in {district}")


def first_work(district):
    works = [r["id"] for r in by_site[district] if r["kind"] == "work"]
    assert works, f"no work anchor in {district}"
    return works[0]


# Bible anchor suffix -> catalog anchor of the same district [DEFAULT] (0.47 autonomous design).
BASES = {
    "1.work": lambda d: site_anchor(d, "public_intake"),  # staffed public desk
    "2.work": first_work,  # beside the district's existing workstation
    "1.entry": lambda d: site_anchor(d, "public_intake"),  # public fallback = the staffed desk
    "3.entry": lambda d: site_anchor(d, "boundary"),
    "4.entry": lambda d: site_anchor(d, "route"),  # break at the public route junction
    "5.entry": lambda d: site_anchor(d, "boundary"),
}
# H.D05's route junction (the district center) lies inside the retained Harbor
# Office (tests/Npcs047.spec "outside buildings"): its break spot is the shelter.
OVERRIDES = {("H.D05", "4.entry"): lambda d: site_anchor(d, "shelter")}


def base_for(district, suffix):
    return OVERRIDES.get((district, suffix), BASES[suffix])(district)


# Offsets (x, z studs) inside the 3-stud anchor grid, handed out per base.
OFFSETS = [(1.5, 0), (-1.5, 0), (0, 1.5), (0, -1.5), (1.5, 1.5), (-1.5, 1.5)]
derived = {}
used = Counter()


def derive(anchor_id, base):
    if anchor_id in derived:
        return
    assert base in anchor_ids, base
    dx, dz = OFFSETS[used[base]]
    used[base] += 1
    derived[anchor_id] = (base, dx, dz)


# ------------------------------------------------------------ services
# Bible role -> an existing service role of Util/AuthoredNpcServices [DEFAULT].
SERVICES = {
    "weights inspector": "weighmaster",
    "bakery apprentice": "baker",
    "millwright": "wright",
    "chapel caretaker": "chapel keeper",
    "estate repairer": "wright",
    "cargo appraiser": "assayer",
    "barrel cooper": "cooper",
    "estate conservator": "conservator",
    "shipwright": "wright",
    "Watch quartermaster": "patrol supervisor",
    "book conservator": "conservator",
    "index keeper": "cataloguer",
    "laboratory mechanic": "technician",
    "restricted archive custodian": "record keeper",
    "archive ward technician": "technician",
    "signal engineer": "technician",
    "ring mechanic": "technician",
    "garden rig technician": "technician",
    "anchor smith": "anchor smith",
    "palace conservator": "conservator",
    "ceremonial tailor": "tailor",
    "crown archivist": "record keeper",
    "reliquary curator": "curator",
}
quest_count = Counter(q.get("giver_id") for q in quests400 if q.get("giver_id"))
rumor_by_npc = {r["npc_id"]: r for r in rumors}


def lua(s):
    return json.dumps(s, ensure_ascii=False)


def strip_prefix(text, prefix):
    text = text.strip()
    if prefix and text.startswith(prefix):
        text = text[len(prefix):].strip()
    return text


crime_lines = Counter(c["dialogue"]["crime"] for c in new)
assert len(crime_lines) == 1, "crime line differs between NPCs"
CRIME = next(iter(crime_lines))

npcs = []
strings = []
for c in sorted(new, key=lambda n: n["id"].encode()):
    nid = c["id"]
    district = c["district_id"]
    slot = int(nid.rsplit(".", 1)[1])
    b = bindings[nid]
    assert b["home_anchor"] == c["home_anchor"] and b["work_anchor"] == c["work"] + ".work"
    shelter = site_anchor(district, "shelter")
    derive(b["home_anchor"], shelter)  # private rest nook: the district's public shelter
    schedule = []
    for row in c["schedule"]:
        anchor = row["anchor"]
        if anchor != b["home_anchor"]:
            suffix = anchor.split(".", 4)[4]  # GDE.Site.H.D01.<k>.<kind>
            assert anchor.startswith(f"GDE.Site.{district}."), anchor
            derive(anchor, base_for(district, suffix))
        schedule.append((row["time"], row["action"], anchor))
    fallback = b["public_fallback"]
    derive(fallback, base_for(district, fallback.split(".", 4)[4]))
    work = b["work_anchor"]
    derive(work, base_for(district, work.split(".", 4)[4]))
    service = SERVICES.get(c["role"])
    kind = "service" if service else ("questGiver" if quest_count[nid] > 0 else "flavor")
    rumor = rumor_by_npc.get(nid)
    npcs.append(
        dict(
            id=nid,
            name=c["name"],
            role=c["role"],
            region=c["region"],
            district=district,
            slot=slot,
            kind=kind,
            service=service,
            home=b["home_anchor"],
            work=work,
            fallback=fallback,
            shelter=shelter,
            schedule=schedule,
            rumor=rumor["id"] if rumor else None,
            relationship=c["relationship_anchor"],
            quests=quest_count[nid],
        )
    )
    d = c["dialogue"]
    strings.append((f"NpcRoster.{nid}.Greeting", d["greeting"].strip()))
    strings.append((f"NpcRoster.{nid}.Personal", strip_prefix(d["personal"], d["greeting"])))
    strings.append((f"NpcRoster.{nid}.Trust", d["trust"].strip()))
    strings.append((f"NpcRoster.{nid}.Success", d["success"].strip()))

for r in rumors:
    assert r["npc_id"] in {n["id"] for n in npcs}, r["id"]
    strings.append((f"NpcRoster.{r['id']}", r["text"].strip()))
strings.append(("NpcRoster.Crime", CRIME))
for key, value in strings:
    assert re.match(r"^[A-Za-z][A-Za-z0-9]*\.[A-Za-z0-9.]+$", key), key
    assert "{" not in value and "}" not in value, key

ESSENTIAL = ["T.N1", "T.N2", "T.N3", "T.N4", "T.N5", "T.N6", "T.N7", "T.N8", "T.N9", "T.N10", "T.N11", "T.N13"]

# ------------------------------------------------------------ write config
out = []
w = out.append
w("--!strict")
w("-- GENERATED by tools/audit/npcs047.py (edit the generator): the 0.47 D01 NPC")
w("-- roster. 79 bible candidates (NPCs_180) that match none of the 101 runtime")
w("-- NPCs (content/0.4.2/catalog/npcs.json) by id, alias or name, kept under their")
w("-- bible ids. SERVER ONLY (anchor bindings and rumor targets). Dialogue lives in")
w("-- Config/Strings (NpcRoster.<id>.Greeting / Personal / Trust / Success,")
w("-- NpcRoster.<rumor id>). Rules: Util/NpcRoster047 (records, anchors, essential")
w("-- Tavern staff) and Util/NpcRapport (relationship from saved facts, rumors).")
w("-- Behind the NpcRoster047 flag (NpcService). Design note: docs/audits/0.47/D/NPCS.md.")
w("")
w("export type Row = { at: string, activity: string, anchor: string }")
w("export type Npc = {")
w("\tid: string,")
w("\tname: string,")
w("\trole: string, -- bible role (shown as NpcRole)")
w('\tregion: string,')
w("\tdistrict: string,")
w("\tslot: number,")
w('\tkind: string, -- "service" | "questGiver" | "flavor"')
w("\tservice: string?, -- existing service role it staffs (Util/AuthoredNpcServices)")
w("\thome: string, -- private rest anchor")
w("\twork: string,")
w("\tfallback: string, -- public fallback (staffed desk)")
w("\tshelter: string, -- catalog shelter anchor (danger response)")
w("\tschedule: { Row },")
w("\trumor: string?,")
w("\trelationship: string, -- bible relationship anchor (editorial; another NPC id)")
w("\tquests: number, -- bible quests that name this NPC as giver (D02 lane)")
w("}")
w("-- base: the real catalog anchor; dx / dz: studs inside its anchor grid.")
w("export type Derived = { base: string, dx: number, dz: number }")
w("export type Rumor = { id: string, npc: string, target: string }")
w("")
w("local npcs: { Npc } = {")
for n in npcs:
    w("\t{")
    for k in ("id", "name", "role", "region", "district"):
        w(f"\t\t{k} = {lua(n[k])},")
    w(f"\t\tslot = {n['slot']},")
    w(f"\t\tkind = {lua(n['kind'])},")
    if n["service"]:
        w(f"\t\tservice = {lua(n['service'])},")
    for k in ("home", "work", "fallback", "shelter"):
        w(f"\t\t{k} = {lua(n[k])},")
    w("\t\tschedule = {")
    for at, act, anchor in n["schedule"]:
        w(f"\t\t\t{{ at = {lua(at)}, activity = {lua(act)}, anchor = {lua(anchor)} }},")
    w("\t\t},")
    if n["rumor"]:
        w(f"\t\trumor = {lua(n['rumor'])},")
    w(f"\t\trelationship = {lua(n['relationship'])},")
    w(f"\t\tquests = {n['quests']},")
    w("\t},")
w("}")
w("")
w("-- Bible anchor -> real catalog anchor + offset [DEFAULT] (0.47 autonomous design):")
w("-- 1.work / 1.entry = the district's staffed public intake, 2.work = beside its first")
w("-- existing workstation, 3.entry / 5.entry = its boundary, 4.entry = its route")
w("-- junction, private_rest = its public shelter (never another NPC's home).")
w("local anchors: { [string]: Derived } = {")
for aid in sorted(derived, key=lambda s: s.encode()):
    base, dx, dz = derived[aid]
    w(f"\t[{lua(aid)}] = {{ base = {lua(base)}, dx = {dx}, dz = {dz} }},")
w("}")
w("")
w("-- Bible Rumors_40: told by the .1 NPC of each district. target = bible secret id;")
w("-- Util/NpcRapport resolves it to a live runtime secret or treasure trail.")
w("local rumors: { Rumor } = {")
for r in rumors:
    w(f"\t{{ id = {lua(r['id'])}, npc = {lua(r['npc_id'])}, target = {lua(r['target_secret'])} }},")
w("}")
w("")
w("-- Essential Tavern staff: permanent service stations, anchored at work all day")
w("-- (no wander). T.N12 Felix (traveling merchant) keeps his routine.")
w(f"local essential = {{ {', '.join(lua(e) for e in ESSENTIAL)} }}")
w("")
w("local byId: { [string]: Npc } = {}")
w("for _, npc in npcs do")
w("\tassert(byId[npc.id] == nil, `Duplicate roster NPC {npc.id}`)")
w("\tbyId[npc.id] = npc")
w("\ttable.freeze(npc.schedule)")
w("\ttable.freeze(npc)")
w("end")
w("")
w("return table.freeze({")
w("\tVersion = 1,")
w("\tNpcs = table.freeze(npcs),")
w("\tById = table.freeze(byId),")
w("\tAnchors = table.freeze(anchors),")
w("\tRumors = table.freeze(rumors),")
w("\tEssential = table.freeze(essential),")
w("})")
open(os.path.join(WT, "src/server/Config/NpcRoster047.luau"), "w", encoding="utf8", newline="\n").write("\n".join(out) + "\n")

# ------------------------------------------------------------ strings block
BEGIN = "\t\t-- BEGIN 0.47 D01 NpcRoster (generated by tools/audit/npcs047.py)"
END = "\t\t-- END 0.47 D01 NpcRoster"
block = [BEGIN]
block += [
    '\t\t["NpcRapport.Personal"] = "(About {name}: {text})",',
    '\t\t["NpcRapport.TrailHint"] = "{text} (A treasure map found around here could lead you to it.)",',
]
block += [f"\t\t[{lua(k)}] = {lua(v)}," for k, v in strings]
block.append(END)
path = os.path.join(WT, "src/shared/Config/Strings.luau")
text = open(path, encoding="utf8").read()
lines = text.split("\n")
if BEGIN in lines:
    start, stop = lines.index(BEGIN), lines.index(END)
    lines[start : stop + 1] = block
else:
    at = next(i for i, l in enumerate(lines) if l.lstrip().startswith('["NpcDuty.AClueForSomeone"]'))
    lines[at + 1 : at + 1] = block
open(path, "w", encoding="utf8", newline="\n").write("\n".join(lines))

# ------------------------------------------------------------ reconciliation csv
os.makedirs(os.path.join(WT, "docs/audits/0.47/D"), exist_ok=True)
info = {n["id"]: n for n in npcs}
with open(os.path.join(WT, "docs/audits/0.47/D/NPCS.csv"), "w", encoding="utf8", newline="") as f:
    cw = csv.writer(f)
    cw.writerow(["bible_id", "name", "status", "runtime_id", "method", "kind", "service", "work_anchor_base", "rumor"])
    for bid, name, status, rid, method in rows:
        n = info.get(rid)
        cw.writerow(
            [
                bid,
                name,
                status,
                rid,
                method,
                n["kind"] if n else "",
                (n["service"] or "") if n else "",
                derived[n["work"]][0] if n else "",
                (n["rumor"] or "") if n else "",
            ]
        )
    for wl in wildlife:
        cw.writerow([wl["id"], wl["name"], "seam", "", "wildlife: no ambient creature framework (E)", "", "", "", ""])

kinds = Counter(n["kind"] for n in npcs)
print(f"existing {len(rows) - len(new)} (methods {dict(Counter(r[4] for r in rows if r[2] == 'existing'))}), new {len(new)}")
print(f"kinds {dict(kinds)}, derived anchors {len(derived)}, strings {len(strings) + 2}, rumors {len(rumors)}")
