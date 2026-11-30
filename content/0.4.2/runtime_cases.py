"""Generate manual integration cases and target IDs from authored 0.4.2 data."""

import argparse
import json

from binding_inventory import indexed, read_catalog
from world_qa import checklist


def authored_cases():
    world = checklist()
    cases = {}
    cases["quests"] = [{
        "id": q["id"], "prerequisites": q["prerequisites"],
        "providerId": q["service"]["fallbackProviderId"],
        "evidenceSources": sorted({r["source"] for r in q["objective"]["requirements"]}),
        "steps": ["issue as eligible", "reject wrong target and replayed evidence",
                  "complete with authorized evidence", "retry claim and verify a single award"],
    } for q in read_catalog("quests")]
    cases["npcs"] = [{
        "id": n["id"], "times": [row[0] for row in n["schedule"]],
        "providerIds": [n["fallback"][f"{kind}ProviderId"] for kind in ("public", "restricted")],
        "steps": ["inspect at each transition and midnight", "interrupt and recover from danger",
                  "verify the off-shift provider preserves offer permissions"],
    } for n in read_catalog("npcs")]
    cases["gates"] = [{
        "id": g["id"], "type": g["type"], "durationSeconds": g["standardChannelSeconds"],
        "steps": ["extract at server duration", "cancel on damage, own cast and leaving range",
                  "verify one terminal settlement"] + (
            ["compare active and stale event windows", "verify permanent fallback"] if g["type"] == "temporary" else []
        ),
    } for g in world["extractionGates"]]
    cases["bosses"] = [{
        "id": b["id"], "phases": b["phases"],
        "steps": ["exercise each phase", "reject idle and failed-attempt reward",
                  "commit successful contribution once across reconnect"],
    } for b in read_catalog("bosses")]
    cases["eventVariants"] = [{
        "id": f"{event['id']}:{variant['region']}:{variant['district']}",
        "eventId": event["id"], "regionId": variant["region"], "districtId": variant["district"],
        "steps": ["activate exact authored variant", "reject wrong-phase and idle credit",
                  "freeze eligibility and retry claim", "clear hazards and verify the fallback route"],
    } for event in read_catalog("events") for variant in event["variants"]]
    cases["crossCutting"] = [
        {"id": "accessibility", "steps": ["traverse all public district routes and shelters without gated loot access",
                                         "repeat on touch, keyboard, and without sound cues"]},
        {"id": "progression", "steps": ["follow fresh tutorial and main quest prerequisites",
                                       "record eligible post-Ascension extraction before MAIN.038 activation",
                                       "verify separate once-only quest turn-in after reconnect"]},
        {"id": "ui", "steps": ["open all sections at wide and narrow widths",
                              "exercise focus, search, empty/error, tracking and HUD toggles",
                              "verify private, undiscovered and unavailable data remains withheld"]},
        {"id": "multiplayer", "steps": ["race two loot requests", "verify squad quest credit and individual permissions",
                                       "disconnect a contributor before settlement", "retry personal claims concurrently"]},
    ]
    for name, rows in cases.items():
        indexed(rows, name)
        for row in rows:
            row["runtimeResult"] = "not_run"
    return cases


def schedule_rows():
    # The WP4 resolver selects the active schedule row. Route and anchor binding
    # are separate runtime responsibilities; retain original logical IDs.
    return {
        npc["id"]: [{"at": time, "activity": action, "anchor": destination}
                    for time, action, destination in npc["schedule"]]
        for npc in read_catalog("npcs")
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--schedule-fixture", action="store_true")
    args = parser.parse_args()
    data = schedule_rows() if args.schedule_fixture else authored_cases()
    print(json.dumps(data, sort_keys=True, indent=2))
