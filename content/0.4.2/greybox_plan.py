"""Generate a deterministic district and road greybox plan for isolated previews."""

import argparse
import json

from binding_inventory import indexed, read_catalog


def plan(region, cell, road):
    if not 0 < road < cell:
        raise ValueError("Road width must be positive and smaller than the cell size")
    districts = indexed(region["districts"], "district")
    cells = [tuple(district["grid"]) for district in districts.values()]
    if len(cells) != len(set(cells)):
        raise ValueError("District grid cells overlap")
    parts = []
    for district_id, district in sorted(districts.items()):
        x, z = district["grid"]
        parts.append({
            "kind": "districtFootprint", "districtId": district_id,
            "center": [x * cell, -1, z * cell], "size": [cell, 1, cell],
        })
        for neighbor_id in sorted(district["neighbors"]):
            neighbor = districts.get(neighbor_id)
            if not neighbor or district_id not in neighbor["neighbors"]:
                raise ValueError(f"{district_id}: nonreciprocal road to {neighbor_id}")
            a, b = neighbor["grid"]
            if abs(a - x) + abs(b - z) != 1:
                raise ValueError(f"{district_id}: nonadjacent road to {neighbor_id}")
            if district_id < neighbor_id:
                parts.append({
                    "kind": "publicRoad", "districtIds": [district_id, neighbor_id],
                    "center": [(a + x) * cell / 2, 0, (b + z) * cell / 2],
                    "size": [cell if a != x else road, 1, cell if b != z else road],
                })
    return {
        "regionId": region["id"], "purpose": "isolated_placeholder_preview",
        "cellSizeStuds": cell, "roadWidthStuds": road,
        "parts": parts,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("region", choices=("H", "S", "M", "A"))
    parser.add_argument("--cell-studs", type=int, required=True)
    parser.add_argument("--road-studs", type=int, required=True)
    args = parser.parse_args()
    regions = indexed(read_catalog("regions"), "region")
    print(json.dumps(plan(regions[args.region], args.cell_studs, args.road_studs), indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
