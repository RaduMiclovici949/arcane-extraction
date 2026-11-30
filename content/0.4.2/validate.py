"""Verify offline design references and founder-approved scope using Python 3."""

import hashlib
import json
import re
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent


def check(condition, message):
    if not condition:
        raise ValueError(message)


def load(name):
    return json.loads((ROOT / "catalog" / f"{name}.json").read_text(encoding="utf-8"))


def register(rows, label):
    registry = {row["id"]: row for row in rows}
    check(len(registry) == len(rows), f"Duplicate {label} ID")
    return registry


regions = register(load("regions"), "region")
neighborhoods = register(load("neighborhoods"), "neighborhood")
npcs = register(load("npcs"), "NPC")
quests = register(load("quests"), "quest")
items = register(load("items"), "item")
enemies = register(load("enemies"), "enemy")
bosses = register(load("bosses"), "boss")
secrets = register(load("secrets"), "secret")
events = register(load("events"), "event")
from validate_final import run_final_regressions, validate_final
from validate_revision import run_regressions, validate_revision

districts = register([d for r in regions.values() for d in r["districts"]], "district")
gates = register([g for r in regions.values() for g in r["gates"]], "gate")
containers = register([c for d in districts.values() for c in d["containers"]], "container")
pools = register([p for r in regions.values() for p in r["lootPools"]], "pool")
locations = districts.keys() | neighborhoods.keys() | {"TAVERN"}

all_ids = [
    key
    for registry in (regions, neighborhoods, npcs, quests, items, enemies, bosses,
                     secrets, events, districts, gates, containers, pools)
    for key in registry
]
check(len(all_ids) == len(set(all_ids)), "IDs collide across registries")

targets = {"H": (1, 135), "S": (10, 150), "M": (35, 165), "A": (60, 180)}
check(set(regions) == set(targets), "Expected four named region namespaces")
check(len(neighborhoods) == 4, "Expected four neighborhoods")
check(len(items) == len(pools) == 16, "Expected 16 items and pools")
check(len(containers) == 630, "Expected 630 unique container slots")
check(sum(c["reuseBaseline"] for c in containers.values()) == 58, "Legacy reserves")
check(len(gates) == 28, "Expected 28 gate definitions")


def reachable(graph, start):
    visited = {start}
    frontier = [start]
    while frontier:
        for destination in graph[frontier.pop()]:
            if destination not in visited:
                visited.add(destination)
                frontier.append(destination)
    return visited


for code, region in regions.items():
    own = {d["id"]: d for d in region["districts"]}
    graph = {d["id"]: d["neighbors"] for d in own.values()}
    check(region["neighborhood"] in neighborhoods, code)
    check((region["level"], sum(len(d["containers"]) for d in own.values())) == targets[code], code)
    check(len(own) == 10 and all(e in own for e in region["entry"]), f"{code} layout")
    for node, neighbors in graph.items():
        check(len(neighbors) == len(set(neighbors)) and node not in neighbors, node)
        check(all(n in own and node in graph[n] for n in neighbors), f"{node} edge")
        check(reachable(graph, node) == own.keys(), f"{node} disconnected")
    counts = Counter(g["type"] for g in region["gates"])
    check(counts == {"permanent": 5, "temporary": 2}, f"{code} gate counts")
    check(all(g["at"] in own for g in region["gates"]), f"{code} gate location")
    check(len({g["at"] for g in region["gates"] if g["type"] == "permanent"}) >= 5, code)
    for registry, expected in ((enemies, 8), (bosses, 2), (secrets, 5), (items, 4)):
        check(sum(x["region"] == code for x in registry.values()) == expected, f"{code} content")
    residents = [n for n in npcs.values() if n["work"] in own]
    check(len(residents) == 20, f"{code} NPC count")
    for npc in residents:
        points = npc["schedule"]
        times = [p[0] for p in points]
        check(times == sorted(set(times)), npc["id"])
        check(all(re.fullmatch(r"(?:[01][0-9]|2[0-3]):[0-5][0-9]", t) for t in times), npc["id"])
        check({p[1] for p in points} == {"rest", "travel", "work", "socialize", "return"}, npc["id"])
        check(npc["leisure"] in own and npc["home"] == region["neighborhood"], npc["id"])
        check(npc["fallback"]["public"] and npc["routeAnchors"], npc["id"])
        check(all(npc["dialogue"][k] for k in ("greeting", "work", "offDuty", "rumor", "danger")), npc["id"])
    print(f"{region['name']}: 10 districts, {targets[code][1]} containers, 20 NPCs, "
          "8 enemies, 2 bosses, 5 secrets, 5 permanent and 2 temporary gates")

for hood in neighborhoods.values():
    graph = {}
    for left, right in hood["adjacency"]:
        graph.setdefault(left, []).append(right)
        graph.setdefault(right, []).append(left)
    check("Arrival" in graph and reachable(graph, "Arrival") == graph.keys(), hood["id"])
    check(set(hood["services"]) <= graph.keys() and hood["playtest"], hood["id"])
    check(sum(n["work"] == hood["id"] for n in npcs.values()) == 2, hood["id"])

check(len(npcs) == 101 and sum(n["work"] == "TAVERN" for n in npcs.values()) == 13, "NPC totals")
check(len({n["name"].casefold() for n in npcs.values()}) == len(npcs), "Duplicate NPC name")
for npc in npcs.values():
    check(npc["work"] in locations and npc["home"] in locations, npc["id"])
    expected = {q["id"] for q in quests.values() if q["giver"] == npc["id"]}
    check(set(npc["dialogue"]["quests"]) == expected, f"{npc['id']} dialogue links")

expected_quests = dict(side=80, main=40, contract=30, merchant=20,
                       watch=15, hand=15, hidden=12, tutorial=8)
check(Counter(q["category"] for q in quests.values()) == expected_quests, "Quest category counts")
check(len({q["title"] for q in quests.values()}) == 220, "Quest title duplicates")
check(Counter(q["storySection"] for q in quests.values() if q["category"] == "main") ==
      {"Prologue": 4, "Hollowmere": 8, "Silverport": 8, "Moonspire": 8,
       "Astral Dominion": 8, "Ascension Epilogue": 4}, "Story section distribution")
check(sum(bool(q["branches"]) for q in quests.values()) >= 5, "Branch coverage")

done = set()


def check_chain(key, path):
    check(key in quests and key not in path, f"Invalid prerequisite chain at {key}")
    if key in done:
        return
    for parent in quests[key]["prerequisites"]:
        check_chain(parent, path | {key})
    done.add(key)


anchors = set()
for q in quests.values():
    key = q["id"]
    check_chain(key, set())
    check(q["giver"] in npcs and q["location"] in locations, key)
    check(q["region"] == ("T" if q["location"] == "TAVERN" else q["location"].split(".")[0]), key)
    check(q["reward"]["item"] in items.keys() | {"none"}, key)
    check(all(q[k] for k in ("title", "recovery", "credit", "hint", "playerText", "trigger")), key)
    check(q["dialogue"]["offer"] and q["dialogue"]["turnIn"], key)
    check(q["secret"] is None or q["secret"] in secrets, key)
    check(bool(q["repeat"]) == (q["category"] == "contract"), key)
    objective = q["objective"]
    check(objective["at"] == q["location"] and objective["target"] and objective["evidence"], key)
    check(q["steps"][1]["anchor"] == objective["authoringAnchor"] not in anchors, key)
    anchors.add(objective["authoringAnchor"])
    if "ref" in objective:
        encounter = bosses.get(objective["ref"], enemies.get(objective["ref"]))
        check(encounter and encounter.get("arena", encounter.get("habitat")) == q["location"], key)
    for step in q["steps"]:
        check("npc" not in step or step["npc"] in npcs, key)
        check("secret" not in step or step["secret"] in secrets, key)
        check("at" not in step or step["at"] in locations, key)
print("220 quests and templates:", ", ".join(f"{name} {count}" for name, count in expected_quests.items()))
print("40 main quests in six sections. All prerequisite and dialogue links resolve.")

for item in items.values():
    check(item["source"] in districts and item["source"].startswith(item["region"] + "."), item["id"])
for pool in pools.values():
    check(pool["localItem"] in items, pool["id"])
for district in districts.values():
    for slot in district["containers"]:
        check(slot["pool"] in pools and slot["pool"].split(".")[0] == district["id"].split(".")[0], slot["id"])
for enemy in enemies.values():
    check(enemy["habitat"] in districts and enemy["dropPool"] in pools and enemy["counter"], enemy["id"])
for boss in bosses.values():
    check(boss["arena"] in districts and boss["reward"] in items and len(boss["phases"]) == 3, boss["id"])
for secret in secrets.values():
    check(secret["at"] in districts and secret["reward"] in items and len(secret["steps"]) >= 3, secret["id"])

roster = {"Arcane Storm", "Merchant Caravan", "Starfall", "Wandering Witch", "Lost Expedition",
          "Fairy Migration", "Smuggler Arrival", "Crimson Moon", "Treasury Transfer", "Goblin Invasion",
          "Relic Awakening", "Arcane Rift", "Royal Visit", "The Hollow King"}
check(len(events) == 14 and {e["name"] for e in events.values()} == roster, "0.3 event roster")
check(Counter(e["size"] for e in events.values()) == {"minor": 7, "major": 7}, "Event size distribution")
variants = set()
for event in events.values():
    check(len(event["variants"]) == 2, event["id"])
    check({v["region"] for v in event["variants"]} == set(event["eligibility"]), event["id"])
    for v in event["variants"]:
        check(v["name"] not in variants and v["mechanic"], event["id"])
        check(v["district"] in districts and v["district"].startswith(v["region"] + "."), event["id"])
        check(v["reward"] in pools and v["reward"].startswith(v["region"] + "."), event["id"])
        variants.add(v["name"])

decisions = (ROOT / "FOUNDER_DECISIONS.md").read_text(encoding="utf-8")
check([int(n) for n in re.findall(r"^### (\d+)\.", decisions, re.M)] == list(range(1, 68)),
      "Founder decision sequence")
for document in ROOT.rglob("*.md"):
    for destination in re.findall(r"\]\(([^)]+)\)", document.read_text(encoding="utf-8")):
        if "://" not in destination and not destination.startswith("#"):
            check((document.parent / destination.split("#")[0]).is_file(), f"{document.name}: {destination}")

baseline = ROOT / "references" / "Arcane_Extraction_0.3_FINAL_HANDOFF.zip"
check(baseline.is_file() and hashlib.sha256(baseline.read_bytes()).hexdigest() ==
      "edc97d93343239dedc6bc95442b68251ff204a80fb255131b3cfd7dfe44a6b1d", "0.3 archive SHA-256")

validate_revision(ROOT)
validate_final(ROOT)
print("FINAL DESIGN PASS: F01–F07 approval register and affected catalogs.")

print("Verified 67 numbered founder decisions, 4 neighborhoods, 101 named NPCs including 21 service roles, "
      "14 event systems and 28 variants.")
print("Verified 0.3 archive hash, catalog references, package links and district connectivity.")
print("PASS — offline only. Studio geometry, bindings, balance and accepted 0.3 runtime remain G0/runtime checks.")

if __name__ == "__main__":
    import sys
    if "--self-test" in sys.argv:
        run_regressions(ROOT)
        run_final_regressions(ROOT)
