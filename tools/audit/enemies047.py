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


def sector(r, w, at=0, angle=None):
    s = {"shape": "Sector", "radius": r, "width": w, "at": at}
    if angle is not None:
        s["angle"] = angle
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
        out.append(pad + "\tlanes = { " + ", ".join(f"{k} = {num(lanes[k])}" for k in ("count", "width", "length", "safe", "waves", "gap")) + " },")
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
    for key in ("dash", "leap", "sight", "interruptible"):
        if p.get(key):
            out.append(f"{pad}\t{key} = true,")
    for key in ("track", "recover"):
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
    "-- Families / Elites / numbers below: [DEFAULT] (0.47 autonomous design) unless",
    "-- copied from the bible (elite telegraph / modifier / mechanic / counter).",
    "",
    'export type FamilyId = "caster" | "guardian" | "skirmisher" | "ambusher" | "hunter" | "pack"',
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
    "}",
    "export type Variant = { label: string, anchor: string, strikes: { Strike } }",
    "export type Pattern = {",
    "\tanchor: string,",
    "\tstrikes: { Strike }?,",
    "\tlanes: { count: number, width: number, length: number, safe: number, waves: number, gap: number }?,",
    "\tvariants: { Variant }?,",
    "\tsafe: { Shape }?,",
    "\tdecoys: { Shape }?,",
    "\tdash: boolean?,",
    "\tleap: boolean?,",
    "\tsight: boolean?,",
    "\tinterruptible: boolean?,",
    "\ttrack: number?,",
    "\trecover: number?,",
    "}",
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
