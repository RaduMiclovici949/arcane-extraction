"""Assemble the authored world and encounter content by expedition region."""

import argparse
import json

from binding_inventory import indexed, read_catalog
from world_qa import checklist


def regions_package():
    world = checklist()
    catalog = indexed(read_catalog("regions"), "region")
    neighborhoods = indexed(world["neighborhoods"], "neighborhood")
    districts = indexed(world["districts"], "district")
    anchors = indexed(read_catalog("anchors"), "anchor")
    items = indexed(read_catalog("items"), "item")
    enemies = indexed(read_catalog("enemies"), "enemy")
    events = indexed(read_catalog("events"), "event")
    result = {
        region_id: {
            "region": region, "neighborhood": neighborhoods[region["neighborhood"]],
            "anchors": [], "secrets": [], "enemies": [], "bosses": [],
            "eventVariants": [], "questEncounters": [], "legacySocketReservations": [],
        }
        for region_id, region in catalog.items()
    }
    hubs = []
    hub_sites = {packet["neighborhood"]["id"]: region_id for region_id, packet in result.items()}
    for anchor in anchors.values():
        site = anchor["site"]
        if site in districts:
            result[districts[site]["regionId"]]["anchors"].append(anchor)
        elif site in hub_sites:
            result[hub_sites[site]]["anchors"].append(anchor)
        else:
            hubs.append(anchor)

    def region_at(site):
        if site not in districts:
            raise ValueError(f"Unknown expedition district: {site}")
        return districts[site]["regionId"]

    for kind, site_field in [("enemies", "habitat"), ("bosses", "arena"), ("secrets", "at")]:
        for entry in indexed(read_catalog(kind), kind).values():
            region_id = region_at(entry[site_field])
            if entry["region"] != region_id:
                raise ValueError(f"{entry['id']}: wrong-region site")
            if kind == "enemies":
                if entry["dropPool"] not in {pool["id"] for pool in catalog[region_id]["lootPools"]}:
                    raise ValueError(f"{entry['id']}: missing regional drop pool")
            elif entry["reward"] not in items:
                raise ValueError(f"{entry['id']}: missing reward")
            if kind == "bosses":
                claim = entry["personalSettlement"]
                if (not entry["phases"] or claim["claimScope"] != ["characterId", "encounterInstanceId"]
                        or claim["claimCap"] != 1 or claim["idleCredit"]):
                    raise ValueError(f"{entry['id']}: invalid personal encounter award")
            if kind == "secrets" and any(anchor not in anchors for anchor in entry["puzzleAnchors"]):
                raise ValueError(f"{entry['id']}: unresolved puzzle anchor")
            result[region_id][kind].append(entry)

    encounter_ids = set()
    for event_id, event in events.items():
        for variant in event["variants"]:
            region_id = region_at(variant["district"])
            if variant["region"] != region_id:
                raise ValueError(f"{event_id}: wrong-region variant")
            encounter = variant.get("encounter")
            if encounter:
                encounter_id = encounter["id"]
                if (encounter_id in encounter_ids or not encounter["phases"]
                        or region_at(encounter["arena"]) != region_id):
                    raise ValueError(f"{encounter_id}: invalid event encounter")
                if encounter_id == "EB.EV14.M" and event_id != "EV14":
                    raise ValueError("F06: Moonspire echo must belong to EV14")
                encounter_ids.add(encounter_id)
            else:
                claim = event["personalSettlement"]
                if (claim["claimScope"] != ["characterId", "eventInstanceId"]
                        or claim["claimCap"] != 1 or claim["idleCredit"]
                        or not claim["requiresCommittedContribution"]):
                    raise ValueError(f"{event_id}: invalid ordinary contribution award")
            result[region_id]["eventVariants"].append({"eventId": event_id, **variant})
    if "EB.EV14.M" not in encounter_ids:
        raise ValueError("F06: missing Moonspire echo")

    for entry in indexed(read_catalog("quest_encounters"), "quest encounter").values():
        region_id = region_at(entry["at"])
        if entry["base"] not in enemies or enemies[entry["base"]]["region"] != region_id:
            raise ValueError(f"{entry['id']}: unresolved regional archetype")
        result[region_id]["questEncounters"].append(entry)
    history = read_catalog("historical_migration")
    for row in history["containerRecords"]:
        result[region_at(row["targetDistrict"])]["legacySocketReservations"].append(row)
    return {
        "sourceRevision": "0.4.2", "runtimeBindings": "pending",
        "regions": result, "sharedAnchors": hubs,
        "events": [{key: value for key, value in event.items() if key != "variants"}
                   for event in events.values()],
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--region", choices=("H", "S", "M", "A"))
    args = parser.parse_args()
    report = regions_package()
    if args.region:
        region = report["regions"][args.region]
        events = {variant["eventId"] for variant in region["eventVariants"]}
        report["regions"] = {args.region: region}
        report["events"] = [event for event in report["events"] if event["id"] in events]
    print(json.dumps(report, indent=2, sort_keys=True))
