"""SET-05 crosswalk for the village core (Village Square + Market Street): every stable id the core hosts -> its new
plot in village_core.plan.json. Reads the runtime configs as text (no Roblox runtime needed).

python -I -X utf8 tools/hollowmere/h02/masterplan/crosswalk.py <plan.json> <out.md>
Status of every row is "planned": nothing is re-bound until the end-of-H02 migration (GPL-03).
"""
import json
import re
import sys

plan = json.load(open(sys.argv[1], encoding="utf-8"))
LAYOUT = open("src/shared/Config/Layouts/Hollowmere.luau", encoding="utf-8").read()
EXPL = open("src/shared/Config/Exploration047.luau", encoding="utf-8").read()

# legacy building origin -> (legacy name, plot id)
LEGACY = {
    "30,0,-224": ("Bakery", "P04"), "62,0,-224": ("Tailor", "P08"), "94,0,-224": ("Jeweler", "P05"),
    "126,0,-224": ("Apothecary", "P06"), "60,0,-176": ("Blacksmith", "P07"), "44,0,-26": ("Mayor's House", "P02"),
    "155,-16,-200": ("Sewers", "U02"),
}
SITES = {"GDE.Site.H.D01.1": "P01", "GDE.Site.H.D01.2": "P04", "GDE.Site.H.D01.3": "P08", "GDE.Site.H.D01.4": "P06",
         "GDE.Site.H.D01.5": "P05", "GDE.Site.H.D01.6": "U01"}
label = {p["id"]: p["label"] for p in plan["plots"]}
label.update({u["id"]: u["label"].split(" (")[0] for u in plan["underground"]})

rows = []
# 1. legacy container sockets (stable ids keyed by building origin / offset)
for key, sid in re.findall(r'\["([^"]+)"\] = "(H\.LegacySocket\.\d+)"', LAYOUT):
    origin, off = key.split("/")
    if origin in LEGACY:
        name, plot = LEGACY[origin]
        rows.append(("legacy container", sid, f"{name} @ ({origin}) + ({off})", plot))
# containers with no socket-id row are listed by building and type (they bind by locator at build time)
for origin, (name, plot) in LEGACY.items():
    x, y, z = origin.split(",")
    m = re.search(r'\(\s*"?%s"?[^\n]*?%s, %s' % (re.escape(name), x, z), LAYOUT)
    blk = LAYOUT[m.start(): m.start() + 900] if m else ""
    if not m:  # table-form buildings
        i = LAYOUT.find(f'name = "{name}"')
        k = LAYOUT.find('name = "', i + 10)
        blk = LAYOUT[i: k] if i >= 0 else ""
    types = re.findall(r'type = "([A-Za-z]+)", at = V\(([^)]*)\)', blk.split("}),")[0] if "})," in blk else blk)
    rows.append(("legacy building", name, f"({origin}); containers: " + ", ".join(t for t, _ in types), plot))
# 2. 0.47 exploration sites and their sockets
for site, plot in SITES.items():
    i = EXPL.find(f'id = "{site}"')
    j = EXPL.find('id = "GDE.Site.', i + 10)
    blk = EXPL[i: j if j > 0 else i + 6000]
    name = re.search(r'name = "([^"]+)"', blk).group(1)
    rows.append(("0.47 site", site, name, plot))
    for sock, arch in re.findall(r'id = "(GDE\.Socket\.[^"]+)",\s*archetype = "([^"]+)"', blk):
        rows.append(("0.47 socket", sock, arch, plot))
# 3. people, quests, fixtures
PEOPLE = [
    ("H.N05", "Agnes Crust (baker): work + home over the shop (A6 D2); granary P13", "P04"), ("GDE.NPC.H.D01.2", "Perrin Rye (apprentice): work + garret over the oven house (private_rest)", "P04"),
    ("H.N06", "Edmund Gilt (jeweler): work + home on floor 2 (A6 D2)", "P05"), ("H.N07", "Nora Threadwell (tailor): work + home (A6 D2)", "P08"),
    ("H.N02", "Old Marta (herbalist): work + home behind the shop (A6 D2)", "P06"), ("GDE.NPC.H.D01.1", "Edda Scalehand: work", "P01"),
    ("GDE.NPC.H.D01.1.private_rest", "Edda Scalehand: home", "P09"), ("H.N20", "Constable Maeve Thorn (market patrol)", "P03"),
    ("Brann", "Captain Brann (Watch quest giver: BookEm, HotPursuit, WatchRemediation)", "P03"),
    ("H.N01", "Mayor Aldous: residence (A6 D2; work stays H.D02 Town Hall, now P10)", "P02"),
    ("Mayor (giver)", "FishingForDinner quest giver", "P02"),
    ("H.N03", "Pip the Fence: legacy merchant + giver 'on the square' -> market-day pitch at the river steps, otherwise the H.D06 inn (A6 D4)", "square"),
    ("H.N20.home", "Constable Maeve Thorn: residence (A6 D2)", "P11"), ("H.N17.home", "Sergeant Holt: residence (A6 D2)", "P12"),
    ("Hobb Ember", "smith, new inhabitant (A6 D3): Lark Ember's (GDE.NPC.H.D09.2) brother; work + loft", "P07"),
]
for sid, what, plot in PEOPLE:
    rows.append(("npc", sid, what, plot))
QUESTS = [("SIDE.001", "P06"), ("SIDE.012", "P01"), ("SIDE.013", "P04"), ("SIDE.014", "P08"), ("TUTORIAL.006", "P06"),
          ("WATCH.002", "square"), ("MERCHANT.001", "P04"), ("MERCHANT.002", "P06"), ("MERCHANT.003", "P08"),
          ("GDE.Quest.H.D01.1", "P01/U01"), ("GDE.Quest.H.D01.2", "MarketStreet"), ("GDE.Quest.H.D01.3", "P08"),
          ("GDE.Quest.H.D01.4", "U01")]
for q, plot in QUESTS:
    rows.append(("quest target", q, "", plot))
FIXTURES = [("well", "Village Watch landmark", "square"), ("noticeBoard", "Village Watch landmark; D01 tagged-goods exchange", "P01 west arcade"),
            ("constablePost", "ConstableService spawn", "P03"), ("H.G2 Town Hall Arch", "extraction channel", "P10 (D02)"),
            ("H.LegacyGate.SewerOutfall", "hidden extraction channel", "U02 west-bank outfall"),
            ("GiantRat x8", "enemy spawns in the sewers", "U02"), ("Market Street roof ladders", "CONTENT_T1 traversal", "Back Lane yards (north frontage) [P]")]
for f, what, plot in FIXTURES:
    rows.append(("fixture", f, what, plot))

with open(sys.argv[2], "w", encoding="utf-8", newline="\n") as fo:
    fo.write("| Kind | Stable id | Source | New location | Status |\n|---|---|---|---|---|\n")
    for kind, sid, src, plot in rows:
        loc = f"{plot} {label.get(plot, '')}".strip()
        fo.write(f"| {kind} | `{sid}` | {src} | {loc} | planned |\n")
kinds = {}
for r in rows:
    kinds[r[0]] = kinds.get(r[0], 0) + 1
print("crosswalk rows", len(rows), kinds)
