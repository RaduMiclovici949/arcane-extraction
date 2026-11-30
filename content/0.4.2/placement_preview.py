"""Build local placeholder interiors and object rows for offline Studio fixtures."""

import argparse
from collections import defaultdict
import json

from binding_inventory import indexed, read_catalog
from greybox_plan import plan


def placement(region, cell, road):
    if cell < 96 or road < 6:
        raise ValueError("Preview requires cells >= 96 studs and roads >= 6 studs")
    geometry = plan(region, cell, road)
    sites = defaultdict(list)
    for name, site_field in (("anchors", "site"), ("enemies", "habitat")):
        for row in read_catalog(name):
            sites[row[site_field]].append({"id": row["id"], "kind": name})
    anchors = indexed(read_catalog("anchors"), "anchor")
    for npc in read_catalog("npcs"):
        work_anchor = npc["routeAnchors"]["work"]
        if work_anchor not in anchors:
            raise ValueError(f"{npc['id']}: missing work anchor")
        sites[anchors[work_anchor]["site"]].append({"id": npc["id"], "kind": "npc", "workAnchor": work_anchor})
    for gate in region["gates"]:
        sites[gate["at"]].append({"id": gate["id"], "kind": "gate"})

    structures, markers = [], []
    for district in region["districts"]:
        identity = district["id"]
        x, z = (coordinate * cell for coordinate in district["grid"])
        width = (cell / 2 - road / 2 - 4) / 2
        # The road centerlines stay open. Preview rooms sit in one quadrant.
        start_x, start_z = x + road / 2 + 2, z + road / 2 + 2
        room_size = [width - 4, 1, width - 4]
        for index, site in enumerate(district["sites"]):
            if index >= 4:
                raise ValueError(f"{identity}: exceeds four preview interior bays")
            structures.append({
                "districtId": identity, "label": site["socket"], "purpose": site["use"],
                "floorCenter": [start_x + (index % 2 + 0.5) * width, 0.5,
                                start_z + (index // 2 + 0.5) * width],
                "floorSize": room_size, "openEntry": True,
            })
        rows = sites[identity] + [
            {"id": row["id"], "kind": "container", "pool": row["pool"], "access": row["access"]}
            for row in district["containers"]
        ]
        # Evenly spaced non-colliding locators; never use these to bind persisted sockets.
        columns = max(1, (cell - road - 8) // 6)
        for index, row in enumerate(sorted(rows, key=lambda item: (item["kind"], item["id"]))):
            marker_x = x - cell / 2 + 4 + (index % columns) * 3
            marker_z = z - cell / 2 + 4 + (index // columns) * 3
            if marker_x >= x - road / 2 or marker_z >= z - road / 2:
                raise ValueError(f"{identity}: preview markers exceed their reserved quadrant")
            markers.append({**row, "districtId": identity, "position": [marker_x, 1, marker_z]})
    return {**geometry, "interiors": structures, "markers": markers}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("region", choices=("H", "S", "M", "A"))
    parser.add_argument("--cell-studs", type=int, default=160)
    parser.add_argument("--road-studs", type=int, default=12)
    args = parser.parse_args()
    region = indexed(read_catalog("regions"), "region")[args.region]
    print(json.dumps(placement(region, args.cell_studs, args.road_studs), indent=2, sort_keys=True))
