"""0.47 D02: reconcile the 400 bible quest candidates with the 220 committed
catalog quests, and generate the 180 new quests as runtime data.

Writes:
  src/shared/Config/Quests047.luau        the new quests (QuestService + DistrictQuestService)
  src/shared/Config/Items/Quests047.luau  the evidence permits those quests hand out
  docs/audits/0.47/D/QUESTS.csv           one row per bible candidate (400)
Run stylua on src afterwards. Design note: docs/audits/0.47/D/QUESTS.md.
usage: python -I -X utf8 tools/audit/quests047.py <bible_root> <repo_root>

Mechanic per bible objective (the runtime has these step kinds, every one an
existing system: ProximityPrompts, FixtureService utility magic, AIService
enemies, BreakInService crime path, InventoryService items, RaidService
settlement):
  discover          -> identify  (observe three candidates, commit the true one)
  field_action      -> by verb: route (guide/escort/follow/cross...),
                       fixture (Illuminate / Restore / Ground / Detect / Levitate),
                       identify otherwise
  retrieve_evidence -> recover   (legal permit branch | criminal sealed-room
                       branch; both give the same permit item + proof)
  branch            -> branch    (the two bible branches, each its own mechanic;
                       combat only with a runtime enemy, else an E seam)
  trial             -> by verb (fixture / route / defeat / identify); the
                       finale trial ends with a real extraction (extract)
  assemble_evidence -> present   (civic record delivery: legal-only)
"""
import csv, json, os, re, sys
from collections import Counter

BIBLE, WT = sys.argv[1], sys.argv[2]
DATA = os.path.join(BIBLE, "Chapters/0.47D_Quests_NPCs_and_Exploration/Data")
CAT = os.path.join(WT, "content/0.4.2/catalog")

quests = json.load(open(os.path.join(DATA, "Quests_400.json"), encoding="utf8"))
bindings = json.load(open(os.path.join(DATA, "Quest_Evidence_Bindings.json"), encoding="utf8"))
npcs = json.load(open(os.path.join(DATA, "NPCs_180.json"), encoding="utf8"))
catalog = {q["id"]: q for q in json.load(open(os.path.join(CAT, "quests.json"), encoding="utf8"))}
enemies = {e["id"]: e for e in json.load(open(os.path.join(CAT, "enemies.json"), encoding="utf8"))}
regions = json.load(open(os.path.join(CAT, "regions.json"), encoding="utf8"))
DISTRICTS = {d["id"]: d["name"] for r in regions for d in r["districts"]}
NPC_NAME = {n["id"]: n["name"] for n in npcs}

# AuthoredWorld.enemyTypes (tests/Quests047.spec checks the copy)
ENEMY_TYPES = {"ambush": "Bandit", "patrol": "ManorGuard", "pressure": "BanditBrute", "caster": "SwampWitch",
               "armor": "MineGolem", "control": "GuardHound", "flee": "GoldenGoblin", "elite": "BanditChief"}

items_csv = {}
with open(os.path.join(WT, "docs/audits/0.47/C/ITEMS.csv"), encoding="utf8") as f:
    for row in csv.DictReader(f):
        items_csv[row["id"]] = row


def clean(s):
    return (s or "").replace("�", "-").replace("—", "-").strip()


def words(s):
    return set(re.findall(r"[a-z]+", s.lower()))


COMBAT = {"defeat", "defeating", "destroy", "confront", "face", "disable"}
HOSTILE_VERBS = {"quiet", "seal", "ground", "dispel", "disperse"}
GROUND = {"ground", "circuits", "circuit", "relay", "rods", "charged", "lightning"}
LIGHT = {"light", "lamp", "lantern", "candle", "candles", "kindle", "illuminate", "flare", "ember", "braziers",
         "brazier", "vent", "thaw", "beam"}
RESTORE = {"restore", "repair", "mend", "stabilize", "fix", "reconstruct", "finish", "purify", "heal", "cool",
           "close", "seal", "bind", "release", "free", "calm", "disperse", "dispel"}
LIFT = {"align", "lift", "redirect", "return", "reunite", "catch", "assemble", "collect", "place", "planters",
        "niches", "circle", "circles", "vessels", "sluices"}
DETECT = {"detect", "resonance", "listen", "trace", "sense", "expose", "read", "rune", "reading", "sigils"}
ROUTE = {"guide", "escort", "follow", "cross", "navigate", "carry", "lead", "walk", "retrieve"}


def count_of(action):
    w = words(action)
    return 3 if "three" in w else 2 if "two" in w else 1


def verb_of(action):
    first = re.findall(r"[A-Za-z]+", action)
    return first[0].capitalize() if first else "Act"


# 0.47 E seams (OB-E-04): the E runtime types. A GDE.Enemy.NN candidate is
# its own Config/Guards type (Config/Enemies047); a GDE.Boss.NN candidate is
# the permanent boss itself (Config/Bosses047): its branch is satisfied by
# taking part in a successful defeat of that boss (EncounterService), never
# by a stand-in spawn.
E_ENEMIES = set(re.findall(r'id = "(GDE\.Enemy\.\d+)"', open(os.path.join(WT, "src/shared/Config/Enemies047.luau"),
                                                            encoding="utf8").read()))
E_BOSSES = set(re.findall(r'\tid = "(GDE\.Boss\.\d\d)"', open(os.path.join(WT, "src/shared/Config/Bosses047.luau"),
                                                            encoding="utf8").read()))


def encounter_type(encounter):
    enemy = enemies.get(encounter or "")
    if enemy:
        return ENEMY_TYPES.get(enemy["mechanic"])
    if encounter in E_ENEMIES or encounter in E_BOSSES:
        return encounter
    return None


def mechanic(action, encounter, allow_combat=True):
    """-> dict (kind + parameters) for one action sentence."""
    a = clean(action)
    w = words(a)
    out = {"label": a, "verb": verb_of(a)}
    if "extract" in w:
        out["kind"] = "extract"
        return out
    combat = bool(w & COMBAT) or ("hostile" in w and bool(w & HOSTILE_VERBS))
    if combat and allow_combat:
        out["kind"] = "defeat"
        out["encounter"] = encounter
        etype = encounter_type(encounter)
        if etype:
            out["enemyType"] = etype
            if etype in E_BOSSES:
                out["boss"] = True
        else:
            out["seam"] = f"E: encounter {encounter} has no runtime enemy yet"
        return out
    fixture = None
    if w & GROUND:
        fixture = "Ground"
    elif w & LIGHT:
        fixture = "Illuminate"
    elif w & LIFT:
        fixture = "Levitate"
    elif w & DETECT:
        fixture = "Detect"
    elif w & RESTORE:
        fixture = "Restore"
    if w & ROUTE and not (w & GROUND):
        out["kind"] = "route"
        out["count"] = 3
        return out
    if fixture:
        out["kind"] = "fixture"
        out["fixture"] = fixture
        out["count"] = 1 if fixture == "Levitate" else count_of(a)
        if w & {"without", "avoiding", "avoid", "protected", "false"}:
            out["decoy"] = True
        if w & {"sequence", "order", "alternating"}:
            out["ordered"] = True
        return out
    out["kind"] = "identify"
    out["count"] = 3
    return out


def lua(value, indent=1):
    pad = "\t" * indent
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return str(value)
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, list):
        if not value:
            return "{}"
        return "{\n" + "".join(f"{pad}\t{lua(v, indent + 1)},\n" for v in value) + pad + "}"
    if isinstance(value, dict):
        cast = value.get("__type")
        body = "".join(f"{pad}\t{k} = {lua(v, indent + 1)},\n" for k, v in value.items()
                       if v is not None and k != "__type")
        return "{\n" + body + pad + "}" + (f" :: {cast}" if cast else "")
    raise TypeError(value)


def region_of(qid):
    return qid.split(".")[2] if qid.startswith("GDE.Quest.") and qid.split(".")[2] in "HSMA" else None


new = [q for q in quests if "objectives" in q]
old = [q for q in quests if "objectives" not in q]
evidence_items = {b["item_id"] for b in bindings}

# --- 220 preserved: exact ids, titles, givers, objective kinds and requirement ids
rows = []
preserved = 0
for q in old:
    c = catalog.get(q["id"])
    same = c is not None and c["title"] == q["title"] and c["giver"] == q["giver"] \
        and c["objective"]["kind"] == q["source_objective"]["kind"] \
        and [r["id"] for r in c["objective"]["requirements"]] == [r["id"] for r in q["source_objective"]["requirements"]]
    preserved += same
    rows.append({"bible_id": q["id"], "disposition": "PRESERVED_EXACT" if same else "PRESERVED_DIFF",
                 "runtime_id": q["id"], "title": q["title"], "region": q["region"], "district": q.get("location"),
                 "giver": q["giver"], "mechanic": "catalog " + c["objective"]["kind"] if c else "",
                 "branch": c.get("objective", {}).get("branchRule", "") if c else "",
                 "cooperative": "yes" if c and "squad" in (c.get("credit") or "") else "no",
                 "live": "baseline", "seams": ""})

# --- 180 new
out = []
used_items = set()
blocked = {}
for q in new:
    qid = q["id"]
    kind = "Path" if ".Path." in qid else "Region" if ".Region." in qid else \
        "Finale" if q["objectives"][0]["kind"] == "branch" else "District"
    steps = []
    seams = []
    legal_only = kind in ("Path", "Region")
    for i, o in enumerate(q["objectives"], 1):
        sid = f"{qid}.S{i}"
        enc = o.get("candidate_encounter_id")
        okind = o["kind"]
        if okind == "discover":
            s = {"kind": "identify", "label": clean(o["action"]), "verb": verb_of(o["action"]), "count": 3}
        elif okind == "field_action":
            s = mechanic(o["action"], enc, allow_combat=False)
        elif okind == "retrieve_evidence":
            s = {"kind": "recover", "label": clean(o["action"]), "verb": verb_of(o["action"]),
                 "branches": [{"id": "permit", "path": "legal", "label": "a records permit and the attested copy"},
                              {"id": "covert", "path": "criminal", "label": "the concealed original, taken from the sealed archive"}],
                 "converge": f"{qid}.proof"}
        elif okind == "branch":
            branches = []
            for b in o["branches"]:
                m = mechanic(b["action"], enc)
                m["id"] = b["id"]
                m["path"] = "legal"
                if m["kind"] == "extract":
                    m["kind"] = "identify"
                branches.append(m)
            live = [b for b in branches if "seam" not in b]
            for b in branches:
                if "seam" in b:
                    seams.append(f"branch {b['id']}: {b['seam']}")
            s = {"kind": "branch", "label": clean(o["action"]), "verb": verb_of(o["action"]),
                 "branches": branches, "converge": f"{qid}.proof"}
            if not live:
                blocked[qid] = "no live branch"
        elif okind == "trial":
            s = mechanic(o["action"], enc)
            if "seam" in s:  # a trial never depends on a missing enemy: noncombat alternative
                s = {"kind": "identify", "label": s["label"], "verb": s["verb"], "count": 3}
        elif okind == "assemble_evidence":
            n = int(o["target_id"].rsplit(".", 1)[1])
            s = {"kind": "present", "label": clean(o["action"]), "verb": "Record",
                 "record": q["prerequisites"][n - 1]}
        else:
            raise ValueError(okind)
        for b in s.get("branches", []):
            b["__type"] = "Branch"
        s = {"__type": "Step", "id": sid, "site": o["site_id"], **s}
        ev = o.get("evidence_item_id") or (o.get("grants_evidence_item_ids") or [None])[0]
        if ev:
            s["evidence"] = ev
            used_items.add(ev)
        steps.append(s)
    r = q["reward"]
    for item in r.get("items", []):
        # 0.47 F housing: reward furniture is the right to place it once the
        # quest is done (Config/Furniture047 source "quest", Util/FurnitureRules)
        if not item['item_id'].startswith("GDE.Furniture."):
            seams.append(f"F: reward item {item['item_id']} (furniture template pending)")
    if r.get("title"):
        seams.append(f"G: title reward '{r['title']}' (cosmetic title pending)")
    if r.get("reputation"):
        seams.append(f"D04: +{r['reputation']} district reputation (faction binding pending)")
    secrets = q.get("required_secret_ids") or []
    if secrets:  # visibility gate, checked live (QuestRules047.available)
        seams.append("D03: offered once " + ", ".join(secrets) + " is revealed (Progress.Puzzles record)")
    entry = {
        "id": qid, "title": clean(q["title"]), "region": q["region"], "district": q["district_id"],
        "kind": kind, "giver": q["giver_id"], "giverName": NPC_NAME.get(q["giver_id"], q["giver_id"]),
        "offer": clean(q["offer_dialogue"]), "turnIn": clean(q["turn_in_dialogue"]), "lore": clean(q.get("lore")),
        "prerequisites": q["prerequisites"],
        "path": (q.get("eligibility") or {}).get("path"),
        "pathLevel": 25 if q.get("eligibility") else None,
        "secrets": secrets or None,
        "cooperative": True if kind == "Finale" else None,
        "legalOnly": True if legal_only else None,
        "reward": {"gold": r["gold_candidate"], "xp": r["xp_candidate"]},
        "steps": steps,
        "seams": seams or None,
    }
    out.append(entry)

# prerequisites that are not live block their dependents (transitively)
by_id = {e["id"]: e for e in out}
changed = True
while changed:
    changed = False
    for e in out:
        if e["id"] in blocked:
            continue
        for p in e["prerequisites"]:
            if p in blocked or p not in by_id and p not in catalog:
                blocked[e["id"]] = f"prerequisite {p} not live"
                changed = True
                break
for e in out:
    e["blocked"] = blocked.get(e["id"])

# --- Config/Quests047.luau
lines = [
    "--!strict",
    "-- 0.47 D02: the 180 new authored quests (bible GDE.Quest.*), generated by",
    "-- tools/audit/quests047.py from the bible candidates; design note",
    "-- docs/audits/0.47/D/QUESTS.md. Ids are the bible ids (they reach saves:",
    "-- Quests.Done / Quests.Authored); edit rows, never rename them.",
    "-- QuestService runs them (Util/Quests047Runtime, Shared/Util/QuestRules047),",
    "-- DistrictQuestService builds their sites in the region's map. Flag Quests047.",
    "--",
    "-- Step kinds: identify | fixture | route | defeat | recover | branch | present | extract",
    "-- (QuestRules047 header). `blocked` = not in the live set (a recorded seam);",
    "-- `seams` = parts of the bible reward / branch that wait for another chapter.",
    "-- reward gold / xp: the bible candidate numbers [DEFAULT] (0.47 autonomous",
    "-- design; calibration 0.65). pathLevel 25 = bible mastery rank 5 at 5 Path",
    "-- levels per rank [DEFAULT]. cooperative: district finales [DEFAULT].",
    "",
    "export type Branch = {",
    "	id: string, path: string, kind: string?, label: string?, verb: string?, count: number?,",
    "	fixture: string?, decoy: boolean?, ordered: boolean?, encounter: string?, enemyType: string?, boss: boolean?, seam: string?,",
    "}",
    "export type Step = {",
    "	id: string, site: string, kind: string, label: string, verb: string, count: number?, fixture: string?,",
    "	decoy: boolean?, ordered: boolean?, encounter: string?, enemyType: string?, boss: boolean?, seam: string?,",
    "	evidence: string?, record: string?, branches: { Branch }?, converge: string?,",
    "}",
    "export type QuestDef = {",
    "	id: string, title: string, region: string, district: string, kind: string, giver: string,",
    "	giverName: string, offer: string, turnIn: string, lore: string, prerequisites: { string },",
    "	path: string?, pathLevel: number?, secrets: { string }?, cooperative: boolean?, legalOnly: boolean?,",
    "	reward: { gold: number, xp: number }, steps: { Step }, seams: { string }?, blocked: string?,",
    "}",
    "",
    "local list: { QuestDef } = {",
]
for e in out:
    lines.append("\t" + lua(e, 1) + ",")
lines += [
    "}",
    "",
    "local byId: { [string]: QuestDef } = {}",
    "for _, def in list do",
    "\tassert(not byId[def.id], `Duplicate 0.47 quest {def.id}`)",
    "\tbyId[def.id] = def",
    "end",
    "",
    "return table.freeze({ List = list, ById = byId })",
    "",
]
open(os.path.join(WT, "src/shared/Config/Quests047.luau"), "w", encoding="utf8", newline="\n").write("\n".join(lines))

# --- Config/Items/Quests047.luau
TIER = {"H": 1, "S": 2, "M": 3, "A": 4}
item_lines = [
    "--!strict",
    "-- 0.47 D02: the quest permits / evidence tokens the new quests hand out",
    "-- (bible GDE.Key.*, C01 left them candidate-only). Generated by",
    "-- tools/audit/quests047.py; ids are the bible ids. theme \"Quest\": no loot",
    "-- table, no merchant value, no Grimoire entry. A permit is created into the",
    "-- bag when its quest step commits, travels with the run like any carried",
    "-- item (lost on death), and is consumed when the quest settles.",
    "",
    'local Types = require(script.Parent.Types)',
    "",
    "local items: { Types.ItemTemplate } = {",
]
for iid in sorted(used_items):
    row = items_csv.get(iid)
    name = row["candidate_name"] if row else iid
    tier = int(row["candidate_tier"]) if row and row["candidate_tier"] else 1
    item_lines.append("\t" + lua({"id": iid, "kind": "Valuable", "displayName": name, "tier": max(1, min(4, tier)),
                                  "goldValue": 0, "theme": "Quest"}, 1) + ",")
item_lines += ["}", "", "return items", ""]
open(os.path.join(WT, "src/shared/Config/Items/Quests047.luau"), "w", encoding="utf8", newline="\n").write("\n".join(item_lines))

# --- CSV
for e in out:
    mech = []
    for s in e["steps"]:
        if s["kind"] == "branch":
            mech.append("branch(" + "|".join(f"{b['id']}:{b['kind']}{'/' + b['fixture'] if b.get('fixture') else ''}" for b in s["branches"]) + ")")
        else:
            mech.append(s["kind"] + ("/" + s["fixture"] if s.get("fixture") else ""))
    branch = "legal|criminal same proof" if any(s["kind"] == "recover" for s in e["steps"]) else \
        "two branches same proof" if e["kind"] == "Finale" else "legal-only" if e.get("legalOnly") else "none"
    rows.append({"bible_id": e["id"], "disposition": "NEW", "runtime_id": e["id"], "title": e["title"],
                 "region": e["region"], "district": e["district"], "giver": e["giver"], "mechanic": " > ".join(mech),
                 "branch": branch, "cooperative": "yes" if e.get("cooperative") else "no",
                 "live": "no: " + e["blocked"] if e["blocked"] else "yes", "seams": "; ".join(e["seams"] or [])})
os.makedirs(os.path.join(WT, "docs/audits/0.47/D"), exist_ok=True)
with open(os.path.join(WT, "docs/audits/0.47/D/QUESTS.csv"), "w", encoding="utf8", newline="") as f:
    w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
    w.writeheader()
    w.writerows(rows)

kinds = Counter()
for e in out:
    for s in e["steps"]:
        if s["kind"] == "branch":
            for b in s["branches"]:
                kinds["branch:" + b["kind"] + ("/" + b.get("fixture", "") if b.get("fixture") else "")] += 1
        else:
            kinds[s["kind"] + ("/" + s.get("fixture", "") if s.get("fixture") else "")] += 1
print(f"preserved exact {preserved}/{len(old)}; new {len(out)}; live {sum(1 for e in out if not e['blocked'])};"
      f" permits {len(used_items)}; cooperative catalog {sum(1 for c in catalog.values() if 'squad' in (c.get('credit') or ''))}")
for k, v in sorted(kinds.items()):
    print(f"  {k}: {v}")
for k, v in sorted(blocked.items()):
    print("  blocked", k, v)
