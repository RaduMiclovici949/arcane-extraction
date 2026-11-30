"""Emit the 0.4.2 static world inspection checklist from authored data."""

import argparse
from collections import Counter
import json

from binding_inventory import indexed, read_catalog


def checklist():
    regions = indexed(read_catalog("regions"), "region")
    neighborhoods = indexed(read_catalog("neighborhoods"), "neighborhood")
    history = read_catalog("historical_migration")
    standard_seconds = read_catalog("final_rules")["F07"]["standardChannelSeconds"]
    if standard_seconds != 8:
        raise ValueError("F07 requires eight standard extraction seconds")
    events = indexed(read_catalog("events"), "event")
    all_districts, all_sockets, all_gates = [], [], []
    for region_id, region in regions.items():
        districts = indexed(region["districts"], f"{region_id} district")
        pools = indexed(region["lootPools"], f"{region_id} loot pool")
        gates = indexed(region["gates"], f"{region_id} gate")
        if region["neighborhood"] not in neighborhoods:
            raise ValueError(f"{region_id}: unknown neighborhood")
        for district_id, district in districts.items():
            all_districts.append({"id": district_id, "regionId": region_id})
            for socket in district["containers"]:
                if socket["pool"] not in pools:
                    raise ValueError(f"{socket['id']}: unknown regional pool")
                all_sockets.append({**socket, "districtId": district_id, "regionId": region_id})
        for gate_id, gate in gates.items():
            if gate["at"] not in districts or gate["standardChannelSeconds"] != standard_seconds:
                raise ValueError(f"{gate_id}: invalid district or extraction duration")
            if gate["type"] == "temporary":
                window = gate["eventWindow"]
                fallback = gates.get(window["permanentFallback"])
                if not fallback or fallback["type"] != "permanent":
                    raise ValueError(f"{gate_id}: requires a permanent regional fallback")
                event = events.get(window["eventId"])
                matching_variants = [
                    variant for variant in event["variants"]
                    if variant["region"] == region_id
                    and variant["district"] == window["variantDistrict"]
                ] if event else []
                if (window["variantRegion"] != region_id
                        or window["variantDistrict"] not in districts
                        or len(matching_variants) != 1):
                    raise ValueError(f"{gate_id}: unresolved event window")
            elif gate["type"] != "permanent":
                raise ValueError(f"{gate_id}: invalid gate type")
            all_gates.append({**gate, "regionId": region_id})

    indexed(all_districts, "district")
    sockets = indexed(all_sockets, "loot socket")
    indexed(all_gates, "gate")
    reserved = {row["targetId"]: row["targetDistrict"] for row in history["containerRecords"]}
    if len(reserved) != len(history["containerRecords"]) or reserved != {
        row["id"]: row["districtId"] for row in sockets.values() if row.get("reuseBaseline")
    }:
        raise ValueError("Historical socket reservations differ from the world catalogue")
    return {
        "districts": all_districts,
        "lootSockets": all_sockets,
        "extractionGates": all_gates,
        "neighborhoods": list(neighborhoods.values()),
        "historicalSocketTargets": reserved,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", action="store_true", help="Emit the full authored checklist")
    report = checklist()
    if parser.parse_args().json:
        print(json.dumps(report, indent=2, sort_keys=True))
        return
    districts = Counter(row["regionId"] for row in report["districts"])
    sockets = Counter(row["regionId"] for row in report["lootSockets"])
    gates = Counter((row["regionId"], row["type"]) for row in report["extractionGates"])
    for region in districts:
        print(f"{region}: {districts[region]} districts, {sockets[region]} sockets, "
              f"{gates[region, 'permanent']} permanent and {gates[region, 'temporary']} temporary gates")
    print(f"{len(report['neighborhoods'])} neighborhoods; "
          f"{len(report['historicalSocketTargets'])} historical socket reservations")


if __name__ == "__main__":
    main()
