"""0.47 E01: the 32 new bible enemies (GDE.Enemy.01-32) and the 80 Bestiary
journal entries as runtime data.

Writes:
  src/shared/Config/Enemies047.luau   the 32 enemies (AIService + server/Enemies/Families)
  src/shared/Config/Bestiary047.luau  the 80 Bestiary entries (Config/Grimoire + Util/GrimoireDetails)
Run stylua on src afterwards. Design note: docs/audits/0.47/E/ENEMIES.md.
usage: python -I -X utf8 tools/audit/enemies047.py <bible_root> <repo_root>

Ids are the bible ids. Names, lore, attack, counterplay, stats_candidate,
rare_variants, habitat and reward_pool are copied from the bible. The attack
SHAPES (PATTERNS below) are the runtime reading of each bible attack sentence
with Shared/Util/SpellPatterns geometry: [DEFAULT] (0.47 autonomous design).

0.47 E closure OB-E-29: the 32 inherited catalog enemies (H.E1..A.E8, bible
Encounters_80 rows with a source_definition) get a behavior binding of their
own (CATALOG below -> Enemies047.Catalog): a family handler, the bible
telegraph as a shaped tell and the bible counter as a counter window. Their
id, Config/Guards type (stats), drop pool, quests and Bestiary key stay.
"""
import json, os, sys

BIBLE, WT = sys.argv[1], sys.argv[2]
DATA = os.path.join(BIBLE, "Chapters/0.47E_Bosses_Enemies_and_World_Events/Data")
DDATA = os.path.join(BIBLE, "Chapters/0.47D_Quests_NPCs_and_Exploration/Data")
CAT = os.path.join(WT, "content/0.4.2/catalog")

encounters = json.load(open(os.path.join(DATA, "Encounters_80.json"), encoding="utf8"))
bestiary = json.load(open(os.path.join(DATA, "Bestiary_80.json"), encoding="utf8"))
elites = json.load(open(os.path.join(DATA, "Elite_Profiles_4.json"), encoding="utf8"))
buildings = {b["id"]: b for b in json.load(open(os.path.join(DDATA, "Buildings_280.json"), encoding="utf8"))}
regions = json.load(open(os.path.join(CAT, "regions.json"), encoding="utf8"))
DISTRICTS = {d["id"]: d["name"] for r in regions for d in r["districts"]}
by_id = {e["id"]: e for e in encounters}


def L(s):
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"') + '"'


def num(v):
    return repr(v) if isinstance(v, float) else str(v)


# Shape helpers (SpellPatterns): offset = {right, forward} in the anchor frame.
def line(w, l, at=0, angle=None, off=None):
    s = {"shape": "Line", "width": w, "length": l, "at": at}
    if angle is not None:
        s["angle"] = angle
    if off:
        s["offset"] = off
    return s


def circle(r, at=0, off=None):
    s = {"shape": "Circle", "radius": r, "at": at}
    if off:
        s["offset"] = off
    return s


def ring(inner, r, at=0):
    return {"shape": "Ring", "inner": inner, "radius": r, "at": at}


def sector(r, w, at=0, angle=None, off=None):
    s = {"shape": "Sector", "radius": r, "width": w, "at": at}
    if angle is not None:
        s["angle"] = angle
    if off:
        s["offset"] = off
    return s


def shape(s):
    s = dict(s)
    s.pop("at", None)
    return s


# anchor Self = centered on the enemy facing its target; Target = centered on
# where the target stood, facing away from the enemy.
PATTERNS = {
    # H
    "GDE.Enemy.01": {"anchor": "Self", "lanes": {"count": 3, "width": 5, "length": 16, "safe": 1, "waves": 1, "gap": 0}},
    "GDE.Enemy.02": {"anchor": "Self", "strikes": [line(4, 22)]},
    "GDE.Enemy.03": {"anchor": "Self", "strikes": [sector(9, 140)]},
    "GDE.Enemy.04": {"anchor": "Target", "strikes": [circle(6)], "leap": True, "interruptible": True},
    "GDE.Enemy.05": {"anchor": "Self", "strikes": [sector(26, 40, 0.5)], "sight": True},
    "GDE.Enemy.06": {"anchor": "Self", "strikes": [line(3, 18)]},
    "GDE.Enemy.07": {"anchor": "Target", "strikes": [circle(7)], "interruptible": True},
    "GDE.Enemy.08": {"anchor": "Self", "strikes": [line(4, 14)], "dash": True},
    # S
    "GDE.Enemy.09": {"anchor": "Self", "strikes": [line(4, 24), line(2, 16, 0.6, off=[0, 24])], "dash": True, "track": 1.0},
    "GDE.Enemy.10": {"anchor": "Self", "strikes": [line(4, 28, 0.3)]},
    "GDE.Enemy.11": {"anchor": "Self", "strikes": [line(5, 18), circle(6, 0.5, off=[0, 18])], "dash": True},
    "GDE.Enemy.12": {"anchor": "Target", "strikes": [line(10, 10, off=[0, -5])], "recover": 2.4},
    "GDE.Enemy.13": {"anchor": "Self", "strikes": [line(4, 14), line(4, 14, 0.6, off=[0, 14])], "dash": True, "track": 0.8},
    "GDE.Enemy.14": {"anchor": "Self", "strikes": [line(5, 30)], "sight": True},
    "GDE.Enemy.15": {"anchor": "Self", "strikes": [line(7, 16)], "dash": True},
    "GDE.Enemy.16": {"anchor": "Target", "strikes": [line(5, 28, 0, 90, [-14, 0]), line(5, 28, 0.8, 90, [-14, -6])]},
    # M
    "GDE.Enemy.17": {
        "anchor": "Target",
        "variants": [
            {"label": "Circle", "anchor": "Target", "strikes": [circle(8)]},
            {"label": "Ring", "anchor": "Target", "strikes": [ring(4, 12)]},
            {"label": "Wedge", "anchor": "Self", "strikes": [sector(20, 90)]},
        ],
    },
    "GDE.Enemy.18": {"anchor": "Self", "strikes": [line(4, 16), sector(14, 60, 0.6, -35), sector(14, 60, 0.6, 35)], "sight": True},
    "GDE.Enemy.19": {"anchor": "Self", "strikes": [line(3, 12), circle(5, 0.5, off=[0, 14])]},
    "GDE.Enemy.20": {"anchor": "Self", "strikes": [line(5, 26)], "dash": True, "track": 1.0, "recover": 2.2},
    "GDE.Enemy.21": {
        "anchor": "Self",
        "strikes": [sector(14, 300, 0, 180), sector(14, 300, 1.2, 270)],
        "safe": [shape(sector(14, 60, 0, 0)), shape(sector(14, 60, 0, 90))],
    },
    "GDE.Enemy.22": {"anchor": "Self", "strikes": [line(3, 18, 0.6, -20), line(3, 18, 0.6, 20)]},
    "GDE.Enemy.23": {"anchor": "Self", "strikes": [line(3, 30), line(3, 30, 0.5), line(3, 30, 1.0)], "sight": True},
    "GDE.Enemy.24": {"anchor": "Target", "strikes": [ring(3, 8), ring(8, 13, 0.7)]},
    # A
    "GDE.Enemy.25": {"anchor": "Self", "lanes": {"count": 3, "width": 6, "length": 18, "safe": 1, "waves": 2, "gap": 0.7}},
    "GDE.Enemy.26": {
        "anchor": "Target",
        "strikes": [circle(5), circle(5, 0.6, [5, 4]), circle(5, 1.2, [-5, 4])],
        "interruptible": True,
    },
    "GDE.Enemy.27": {"anchor": "Self", "strikes": [line(3, 22)], "track": 1.0},
    "GDE.Enemy.28": {
        "anchor": "Self",
        "strikes": [line(4, 20)],
        "dash": True,
        "decoys": [shape(line(4, 20, 0, -35)), shape(line(4, 20, 0, 35))],
    },
    "GDE.Enemy.29": {"anchor": "Target", "strikes": [circle(5, 0, [-7, 0]), circle(5, 0.3, [7, 0]), circle(5, 0.6, [0, 7])]},
    "GDE.Enemy.30": {"anchor": "Target", "strikes": [ring(10, 13), ring(6, 9, 0.8)]},
    "GDE.Enemy.31": {"anchor": "Self", "strikes": [line(6, 30, 0.3)], "recover": 3.0},
    "GDE.Enemy.32": {"anchor": "Self", "strikes": [sector(16, 60)], "interruptible": True},
}

# 0.47 E closure OB-E-29: the 32 inherited catalog enemies. family = the E01
# handler that runs it (fleer = new: a fleeing creature that marks where it
# goes next); pattern = its bible telegraph as shapes, its bible counter as the
# counter (safe shapes, sight, interrupt, severable tether ends, shield side,
# the recovery window). Extra pattern keys:
#   tether  points {right, forward} in the anchor frame, links between them,
#           width, ticks (seconds after the windup each link strikes), sever
#           "Ends" (each point is a hittable post) | "Valve" (one hittable post
#           mid-link) | absent (plain posts): breaking a post ends its links
#   status  a status (Config/Statuses) the strikes put on who they hit
#   shield  degrees from its facing the guarded arc turns to during the tell
#           and recovery (the plate shift); it keeps guarding there while exposed
#   perch / turn / catch  fleer: bolts `perch` studs away, `turn` degrees off
#           the straight line (alternating sides); a player standing in a safe
#           (green) shape when it lands catches it (the recovery window)
#   lanes.alternate  one unlit lane for the whole attack; the lit ones are
#           swept one per wave in turn
# Shapes and numbers: [DEFAULT] (0.47 autonomous design).
CATALOG = {
    # H
    "H.E1": ("ambusher", {"anchor": "Self", "strikes": [line(4, 20)], "dash": True}),
    "H.E2": ("guardian", {"anchor": "Self", "strikes": [sector(12, 90)]}),
    "H.E3": ("skirmisher", {"anchor": "Self", "strikes": [sector(8, 100), sector(10, 70, 0.6)], "interruptible": True}),
    "H.E4": ("caster", {"anchor": "Target", "strikes": [circle(7, 0.4)]}),
    "H.E5": ("guardian", {"anchor": "Self", "strikes": [sector(11, 150)], "recover": 2.6}),
    "H.E6": ("caster", {
        "anchor": "Target",
        "tether": {"points": [[-9, 0], [9, 0]], "links": [[1, 2]], "width": 4, "ticks": [0, 0.8]},
        "sight": True,
        "status": {"id": "Root", "duration": 1},
    }),
    "H.E7": ("fleer", {"anchor": "Self", "strikes": [circle(3)], "safe": [shape(line(4, 20))], "perch": 20, "turn": 35, "catch": True}),
    "H.E8": ("guardian", {"anchor": "Self", "strikes": [circle(5, 0, [-5, 3]), circle(5, 0.35, [5, 3]), line(6, 24, 0.9)], "dash": True}),
    # S
    "S.E1": ("ambusher", {"anchor": "Self", "strikes": [line(3, 14), sector(14, 40, 0.4)]}),
    "S.E2": ("guardian", {"anchor": "Self", "lanes": {"count": 4, "width": 4, "length": 18, "safe": 1, "waves": 1, "gap": 0}}),
    "S.E3": ("skirmisher", {"anchor": "Self", "strikes": [sector(10, 90, 0, -45), sector(10, 90, 0.5, 45), sector(10, 90, 1.0, -45)]}),
    "S.E4": ("caster", {"anchor": "Target", "strikes": [line(24, 14, 0.6, 180, [0, 2])], "safe": [shape(line(24, 6, 0, 0, [0, 3]))]}),
    "S.E5": ("guardian", {"anchor": "Self", "strikes": [sector(9, 120)], "shield": 180}),
    "S.E6": ("caster", {
        "anchor": "Target",
        "tether": {"points": [[-8, 0], [8, 0]], "links": [[1, 2]], "width": 3, "ticks": [0, 0.8, 1.6], "sever": "Ends"},
    }),
    "S.E7": ("fleer", {"anchor": "Self", "strikes": [line(3, 18)], "safe": [shape(circle(5, 0, [0, 22]))], "perch": 22, "turn": 50, "catch": True}),
    "S.E8": ("caster", {
        "anchor": "Target",
        "strikes": [line(2, 18, 0, 0, [0, -9]), circle(9, 0.8), ring(12.5, 16, 0.8)],
        "safe": [shape(circle(1.5, 0, [11, 0])), shape(circle(1.5, 0, [-11, 0]))],
    }),
    # M
    "M.E1": ("ambusher", {"anchor": "Self", "strikes": [line(6, 20), circle(5, 0.6, [0, 20])], "leap": True}),
    "M.E2": ("guardian", {"anchor": "Target", "strikes": [circle(9, 0.7)]}),
    "M.E3": ("skirmisher", {
        "anchor": "Self",
        "variants": [
            {"label": "PageLeft", "anchor": "Self", "strikes": [sector(10, 120, 0, -50), sector(10, 120, 0.7, -50)]},
            {"label": "PageRight", "anchor": "Self", "strikes": [sector(10, 120, 0, 50), sector(10, 120, 0.7, 50)]},
        ],
    }),
    "M.E4": ("caster", {"anchor": "Target", "strikes": [line(3, 22, 0.3, 53, [-8, -6])], "decoys": [shape(circle(1.5, 0, [-8, -6]))]}),
    "M.E5": ("guardian", {"anchor": "Self", "strikes": [ring(3, 10)], "shield": 90}),
    "M.E6": ("caster", {
        "anchor": "Target",
        "tether": {"points": [[-9, 0], [9, 0]], "links": [[1, 2]], "width": 4, "ticks": [0, 0.7, 1.4, 2.1], "sever": "Ends"},
        "status": {"id": "Slow", "duration": 2, "magnitude": 0.5},
    }),
    "M.E7": ("fleer", {"anchor": "Self", "strikes": [sector(7, 180, 0.4, 180, [0, 18])], "safe": [shape(circle(3, 0, [0, 22]))], "perch": 18, "turn": 25, "catch": True}),
    "M.E8": ("guardian", {
        "anchor": "Self",
        "variants": [
            {"label": "LeftCircuit", "anchor": "Self", "strikes": [line(7, 20, 0, 0, [-3.5, 0])]},
            {"label": "RightCircuit", "anchor": "Self", "strikes": [line(7, 20, 0, 0, [3.5, 0])]},
        ],
    }),
    # A
    "A.E1": ("ambusher", {"anchor": "Self", "strikes": [sector(11, 60, 0.3)], "decoys": [shape(sector(11, 60, 0, 180))]}),
    "A.E2": ("guardian", {
        "anchor": "Self",
        "strikes": [sector(8, 120), sector(16, 120, 0.6)],
        "safe": [shape(circle(2, 0, [-6, 19])), shape(circle(2, 0, [6, 19]))],
    }),
    "A.E3": ("skirmisher", {"anchor": "Self", "strikes": [ring(4, 13, 0.2)], "safe": [shape(circle(3.5))]}),
    "A.E4": ("caster", {
        "anchor": "Target",
        "strikes": [circle(4), ring(8, 12, 0.5)],
        "safe": [shape(circle(1, 0, [6, 0])), shape(circle(1, 0, [-6, 0])), shape(circle(1, 0, [0, 6])), shape(circle(1, 0, [0, -6]))],
    }),
    "A.E5": ("guardian", {"anchor": "Self", "strikes": [sector(6, 100), sector(12, 80, 0.4, 180)], "shield": 0}),
    "A.E6": ("caster", {
        "anchor": "Target",
        "tether": {"points": [[-10, 4], [0, 0], [10, 4]], "links": [[1, 2], [2, 3]], "width": 3, "ticks": [0, 0.8, 1.6], "sever": "Valve"},
    }),
    "A.E7": ("fleer", {"anchor": "Self", "strikes": [line(1, 20)], "safe": [shape(circle(5, 0, [0, 24]))], "perch": 24, "turn": 70, "catch": True}),
    "A.E8": ("guardian", {"anchor": "Self", "lanes": {"count": 3, "width": 6, "length": 20, "safe": 1, "waves": 3, "gap": 0.7, "alternate": True}}),
}


def lua_shape(s, indent):
    pad = "\t" * indent
    parts = [f'shape = "{s["shape"]}"']
    for key in ("radius", "inner", "width", "length", "angle", "at"):
        if key in s:
            parts.append(f"{key} = {num(s[key])}")
    if "offset" in s:
        parts.append("offset = { " + ", ".join(num(v) for v in s["offset"]) + " }")
    return pad + "{ " + ", ".join(parts) + " } :: " + ("Strike" if "at" in s else "Shape") + ","


def lua_shapes(name, shapes, indent):
    pad = "\t" * indent
    out = [f"{pad}{name} = {{"]
    for s in shapes:
        out.append(lua_shape(s, indent + 1))
    out.append(pad + "},")
    return out


def lua_pattern(p, indent):
    pad = "\t" * indent
    out = [f"{pad}pattern = {{", f'{pad}\tanchor = "{p["anchor"]}",']
    if "strikes" in p:
        out += lua_shapes("strikes", p["strikes"], indent + 1)
    if "lanes" in p:
        lanes = p["lanes"]
        keys = ["count", "width", "length", "safe", "waves", "gap"]
        alt = ", alternate = true" if lanes.get("alternate") else ""
        out.append(pad + "\tlanes = { " + ", ".join(f"{k} = {num(lanes[k])}" for k in keys) + alt + " },")
    if "tether" in p:
        t = p["tether"]
        pts = ", ".join("{ " + ", ".join(num(v) for v in pt) + " }" for pt in t["points"])
        links = ", ".join("{ " + ", ".join(num(v) for v in ln) + " }" for ln in t["links"])
        ticks = ", ".join(num(v) for v in t["ticks"])
        sever = f', sever = "{t["sever"]}"' if t.get("sever") else ""
        out.append(f"{pad}\ttether = {{ points = {{ {pts} }}, links = {{ {links} }}, width = {num(t['width'])}, ticks = {{ {ticks} }}{sever} }},")
    if "status" in p:
        st = p["status"]
        mag = f", magnitude = {num(st['magnitude'])}" if "magnitude" in st else ""
        out.append(f'{pad}\tstatus = {{ id = "{st["id"]}", duration = {num(st["duration"])}{mag} }},')
    if "variants" in p:
        out.append(pad + "\tvariants = {")
        for v in p["variants"]:
            out.append(pad + f'\t\t{{\n{pad}\t\t\tlabel = "{v["label"]}",\n{pad}\t\t\tanchor = "{v["anchor"]}",')
            out += lua_shapes("strikes", v["strikes"], indent + 3)
            out.append(pad + "\t\t},")
        out.append(pad + "\t},")
    for key in ("safe", "decoys"):
        if key in p:
            out += lua_shapes(key, p[key], indent + 1)
    for key in ("dash", "leap", "sight", "interruptible", "catch"):
        if p.get(key):
            out.append(f"{pad}\t{key} = true,")
    for key in ("track", "recover", "shield", "perch", "turn"):
        if key in p:
            out.append(f"{pad}\t{key} = {num(p[key])},")
    out.append(pad + "},")
    return out


new = [e for e in encounters if e.get("kind") == "enemy" and "source_definition" not in e]
assert len(new) == 32 and set(PATTERNS) == {e["id"] for e in new}

lines = [
    "--!strict",
    "-- 0.47 E01: the 32 new bible enemies (GDE.Enemy.01-32), docs/audits/0.47/E/ENEMIES.md.",
    "-- GENERATED by tools/audit/enemies047.py from the bible candidates",
    "-- (Encounters_80 kind \"enemy\" without a source_definition, Elite_Profiles_4):",
    "-- edit the generator, not the enemy rows. Ids are the bible ids (Config/Guards",
    "-- type, AuthoredEnemyId, Bestiary key \"Enemy:<id>\"). AIService spawns them at",
    "-- their habitat with flag Enemies047; server/Enemies/Families runs one",
    "-- distinct action handler per behavior family; pure rules: Util/EnemyFamilies.",
    "--",
    "-- stats = the bible stats_candidate. pattern = the bible attack as shaped",
    "-- telegraphs (Shared/Util/SpellPatterns; `at` = seconds after the windup):",
    "--   anchor   Self (on the enemy, facing its target) | Target (where the target stood)",
    "--   lanes    parallel lanes in front of the enemy; `safe` of them stay unmarked per wave",
    "--   variants one is picked per attack and its label is shown first (a readable symbol)",
    "--   safe     display-only safe areas (green); decoys = display-only silhouettes",
    "--   dash / leap  the enemy moves along its first strike / onto the marked circle",
    "--   sight    a strike needs line of sight from the enemy (cover counters it)",
    "--   track    hunter: seconds the line follows the target before it locks",
    "--   interruptible  a hit of Families[f].interruptPct of its health during the tell cancels it",
    "--   recover  the counter window after the attack (else the family's)",
    "--   tether   posts in the anchor frame linked by striking lines (ticks); sever",
    "--            Ends | Valve = hittable posts: breaking one ends its links",
    "--   status   a status the strikes put on who they hit",
    "--   shield   guardian plate shift: its guarded arc turns this many degrees",
    "--            during the tell and the recovery (and keeps guarding while exposed)",
    "--   perch / turn / catch  fleer: bolts perch studs, turn degrees off straight",
    "--            away; a player in a safe shape when it lands catches it",
    "-- Catalog = the 32 inherited catalog enemies (H.E1..A.E8, OB-E-29): their",
    "-- own family + pattern on top of their Config/Guards type (its stats).",
    "-- Families / Elites / numbers below: [DEFAULT] (0.47 autonomous design) unless",
    "-- copied from the bible (elite telegraph / modifier / mechanic / counter).",
    "",
    'export type FamilyId = "caster" | "guardian" | "skirmisher" | "ambusher" | "hunter" | "pack" | "fleer"',
    "-- Shared/Util/SpellPatterns shapes (Circle / Ring / Sector / Line); Strike = Shape + at",
    "export type Shape = {",
    "	shape: string,",
    "	offset: { number }?,",
    "	radius: number?,",
    "	inner: number?,",
    "	angle: number?,",
    "	width: number?,",
    "	length: number?,",
    "}",
    "export type Strike = {",
    "	shape: string,",
    "	offset: { number }?,",
    "	radius: number?,",
    "	inner: number?,",
    "	angle: number?,",
    "	width: number?,",
    "	length: number?,",
    "	at: number,",
    "	link: number?, -- tether link this strike belongs to",
    "}",
    "export type Variant = { label: string, anchor: string, strikes: { Strike } }",
    "export type Pattern = {",
    "\tanchor: string,",
    "\tstrikes: { Strike }?,",
    "\tlanes: {",
    "\t\tcount: number,",
    "\t\twidth: number,",
    "\t\tlength: number,",
    "\t\tsafe: number,",
    "\t\twaves: number,",
    "\t\tgap: number,",
    "\t\talternate: boolean?,",
    "\t}?,",
    "\tvariants: { Variant }?,",
    "\tsafe: { Shape }?,",
    "\tdecoys: { Shape }?,",
    "\tdash: boolean?,",
    "\tleap: boolean?,",
    "\tsight: boolean?,",
    "\tinterruptible: boolean?,",
    "\ttrack: number?,",
    "\trecover: number?,",
    "\ttether: Tether?,",
    "\tstatus: { id: string, duration: number, magnitude: number? }?,",
    "\tshield: number?,",
    "\tperch: number?,",
    "\tturn: number?,",
    "\tcatch: boolean?,",
    "}",
    "export type Tether = { points: { { number } }, links: { { number } }, width: number, ticks: { number }, sever: string? }",
    "export type Stats = { hp: number, damage: number, telegraph: number, cooldown: number, leash: number }",
    "export type Enemy = {",
    "\tid: string,",
    "\tname: string,",
    "\tregion: string,",
    "\tdistrict: string,",
    "\tfamily: FamilyId,",
    "\thabitat: string, -- GDE.Site.* (Config/Exploration047 when built, else the district)",
    "\tlore: string,",
    "\tattack: string, -- the bible tell + attack (shown over the enemy)",
    "\tcounter: string, -- the bible counterplay",
    "\tsignature: string,",
    "\tstats: Stats,",
    "\trare: { string }, -- Elites ids it may roll",
    "\tpool: string, -- GDE.Pool.* district pool its kill rolls (LootTables.DistrictPools)",
    "\tpattern: Pattern,",
    "\twalkSpeed: number?, -- catalog binding: its Config/Guards walk speed",
    "}",
    "-- OB-E-29: an inherited catalog enemy's behavior binding (bible source_definition)",
    "export type Binding = {",
    "\tid: string, -- catalog id = AuthoredEnemyId, Bestiary key \"Enemy:<id>\"",
    "\tname: string,",
    "\tregion: string,",
    "\thabitat: string, -- catalog district",
    "\tmechanic: string, -- catalog role (AuthoredWorld.enemyTypes -> its Config/Guards type)",
    "\tfamily: FamilyId,",
    "\ttelegraph: string, -- the bible telegraph",
    "\tcounter: string, -- the bible counter",
    "\tpool: string, -- catalog drop pool (unchanged)",
    "\tpattern: Pattern,",
    "}",
    "export type Family = {",
    "\twalkSpeed: number,",
    "\taggro: number, -- sight range (an ambusher's reveal range); never above the leash",
    "\trange: number, -- attack distance",
    "\trecover: number, -- counter window seconds after an attack",
    "\tinterruptPct: number, -- share of max health a hit must take during an interruptible tell",
    "\tcolor: Color3,",
    "\tguardRadius: number?, -- guardian: never steps farther than this from its post",
    "\tfrontal: number?, -- guardian: damage taken from its front arc (shielded side)",
    "\tretreat: number?, -- skirmisher: studs it falls back after each attack",
    "\thidden: boolean?, -- ambusher: hidden until its tell",
    "\tpackSize: number?, -- pack: members per spawn",
    "\tseparation: number?, -- pack: a member with no packmate this close bites weaker",
    "\talone: number?, -- pack: damage factor of a separated member",
    "\tcircle: number?, -- pack: radius the waiting members circle at",
    "\ttrackStep: number?, -- hunter: seconds between tracking marker updates",
    "\tflees: boolean?, -- fleer: runs from the nearest player, bolts to a marked perch",
    "}",
    "export type Elite = {",
    "\tid: string,",
    "\tkey: string, -- short name (Strings AI.Enemy047Elite.<key>)",
    "\ttelegraph: string,",
    "\tmechanic: string,",
    "\tcounter: string,",
    "\thpPct: number?,",
    "\tdamagePct: number?,",
    "\tspeedPct: number?,",
    "\tcolor: Color3,",
    "}",
    "",
    "local enemies: { Enemy } = {",
]

for e in new:
    s = e["stats_candidate"]
    lines += [
        "\t{",
        f"\t\tid = {L(e['id'])},",
        f"\t\tname = {L(e['name'])},",
        f"\t\tregion = {L(e['region'])},",
        f"\t\tdistrict = {L(e['district_id'])},",
        f"\t\tfamily = {L(e['behavior_family'])},",
        f"\t\thabitat = {L(e['habitat'])},",
        f"\t\tlore = {L(e['lore'])},",
        f"\t\tattack = {L(e['attack'])},",
        f"\t\tcounter = {L(e['counterplay'])},",
        f"\t\tsignature = {L(e['signature'])},",
        f"\t\tstats = {{ hp = {s['hp']}, damage = {s['base_damage']}, telegraph = {num(s['telegraph_seconds'])}, cooldown = {num(s['attack_cooldown_seconds'])}, leash = {s['leash_studs']} }},",
        "\t\trare = { " + ", ".join(L(r) for r in e["rare_variants"]) + " },",
        f"\t\tpool = {L(e['reward_pool'])},",
    ]
    lines += lua_pattern(PATTERNS[e["id"]], 2)
    lines.append("\t},")
lines.append("}")
lines.append("")

inherited = [e for e in encounters if e.get("kind") == "enemy" and "source_definition" in e]
assert len(inherited) == 32 and set(CATALOG) == {e["id"] for e in inherited}
lines.append("local catalog: { Binding } = {")
for e in inherited:
    sd = e["source_definition"]
    family, pattern = CATALOG[e["id"]]
    lines += [
        "\t{",
        f"\t\tid = {L(sd['id'])},",
        f"\t\tname = {L(sd['name'])},",
        f"\t\tregion = {L(sd['region'])},",
        f"\t\thabitat = {L(sd['habitat'])},",
        f"\t\tmechanic = {L(sd['mechanic'])},",
        f"\t\tfamily = {L(family)},",
        f"\t\ttelegraph = {L(sd['telegraph'])},",
        f"\t\tcounter = {L(sd['counter'])},",
        f"\t\tpool = {L(sd['dropPool'])},",
    ]
    lines += lua_pattern(pattern, 2)
    lines.append("\t},")
lines.append("}")
lines.append("")

ELITE_EXTRA = {
    "GDE.Elite.Warded": ("Warded", "Color3.fromRGB(86, 180, 233)"),
    "GDE.Elite.Roving": ("Roving", "Color3.fromRGB(240, 228, 66)"),
    "GDE.Elite.Resonant": ("Resonant", "Color3.fromRGB(204, 121, 167)"),
    "GDE.Elite.Ancient": ("Ancient", "Color3.fromRGB(160, 160, 160)"),
}
lines.append("local elites: { Elite } = {")
for el in elites:
    key, color = ELITE_EXTRA[el["id"]]
    mod = el["modifier"]
    parts = [
        f"id = {L(el['id'])}",
        f'key = "{key}"',
        f"telegraph = {L(el['telegraph'])}",
        f"mechanic = {L(el['mechanic'])}",
        f"counter = {L(el['counter'])}",
    ]
    if "hp_pct" in mod:
        parts.append(f"hpPct = {mod['hp_pct']}")
    if "damage_pct" in mod:
        parts.append(f"damagePct = {mod['damage_pct']}")
    if "ground_speed_pct" in mod:
        parts.append(f"speedPct = {mod['ground_speed_pct']}")
    parts.append(f"color = {color}")
    lines.append("\t{ " + ", ".join(parts) + " },")
lines.append("}")

lines += open(os.path.join(os.path.dirname(__file__), "enemies047_tail.luau.in"), encoding="utf8").read().splitlines()
with open(os.path.join(WT, "src/shared/Config/Enemies047.luau"), "w", encoding="utf8", newline="\n") as f:
    f.write("\n".join(lines) + "\n")

# ---------------------------------------------------------------- Bestiary
b = [
    "--!strict",
    "-- 0.47 E01: the 80 Bestiary journal entries (bible Bestiary_80): lore,",
    "-- habitat, tell and counter notes. NO combat stats (bible reward rule).",
    "-- GENERATED by tools/audit/enemies047.py: edit the generator.",
    "-- key = the Grimoire entry \"Enemy:<subject>\" (subject = the bible encounter id:",
    "-- catalog enemy H.E1..A.E8 = its AuthoredEnemyId, GDE.Enemy.NN = its Config/Guards",
    "-- type, bosses H.B1..A.B2 / GDE.Boss.NN). live = counted in the Grimoire",
    "-- Bestiary chapter (a runtime source exists). The 16 bosses are live since the",
    "-- 0.47 E seams pass: EncounterService calls GrimoireService:BestiaryObserved /",
    "-- BestiaryVerified for them (OB-E-06; Grimoire Bestiary v3).",
    "-- Unlock: observed = Discovered (lore, habitat, tell); verified contribution",
    "-- (your own damage on a defeated one) = Catalogued (full counter notes).",
    "",
    "export type Entry = {",
    "\tid: string, -- GDE.Bestiary.*",
    "\tsubject: string, -- bible encounter id",
    "\tkey: string, -- Grimoire entry key",
    '\tkind: "enemy" | "boss",',
    "\tname: string,",
    "\tlore: string,",
    "\thabitat: string, -- readable place",
    "\tdistrict: string,",
    "\ttell: string?,",
    "\tcounter: string,",
    "\tlive: boolean,",
    "}",
    "",
    "local entries: { Entry } = {",
]
for row in bestiary:
    subject = row["encounter_id"]
    enc = by_id.get(subject, {})
    kind = "boss" if "Boss" in subject or ".B" in subject else "enemy"
    if subject.startswith("GDE.Enemy."):
        site = buildings.get(enc.get("habitat", ""))
        district = enc["district_id"]
        habitat = f"{site['name']}, {DISTRICTS[district]}" if site else DISTRICTS[district]
        tell = enc["attack"]
    else:
        district = row["habitat"]
        habitat = DISTRICTS.get(district, district)
        src = enc.get("source_definition") or {}
        tell = src.get("telegraph")
    live = True  # 0.47 E seams (OB-E-06): enemies (AIService) and bosses (EncounterService) are hooked
    b += [
        "\t{",
        f"\t\tid = {L(row['id'])},",
        f"\t\tsubject = {L(subject)},",
        f'\t\tkey = "Enemy:{subject}",',
        f'\t\tkind = "{kind}",',
        f"\t\tname = {L(row['name'])},",
        f"\t\tlore = {L(row['lore'])},",
        f"\t\thabitat = {L(habitat)},",
        f"\t\tdistrict = {L(district)},",
    ]
    if tell:
        b.append(f"\t\ttell = {L(tell)},")
    b += [f"\t\tcounter = {L(row['counterplay'])},", f"\t\tlive = {'true' if live else 'false'},", "\t},"]
b += [
    "}",
    "",
    "local byKey: { [string]: Entry } = {}",
    "local bySubject: { [string]: Entry } = {}",
    "for _, entry in entries do",
    "\tassert(not byKey[entry.key], `Duplicate Bestiary entry {entry.key}`)",
    "\tbyKey[entry.key] = entry",
    "\tbySubject[entry.subject] = entry",
    "\ttable.freeze(entry)",
    "end",
    "",
    "return table.freeze({",
    "\tList = table.freeze(entries),",
    "\tByKey = table.freeze(byKey),",
    "\tBySubject = table.freeze(bySubject),",
    "})",
]
with open(os.path.join(WT, "src/shared/Config/Bestiary047.luau"), "w", encoding="utf8", newline="\n") as f:
    f.write("\n".join(b) + "\n")
print("enemies", len(new), "bestiary", len(bestiary))
