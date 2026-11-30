"""Project authored 0.4.2 lore into offline Grimoire and Atlas records."""

import json

from binding_inventory import indexed, read_catalog


def entries():
    regions = indexed(read_catalog("regions"), "region")
    districts = indexed(
        [dict(district, regionId=region_id) for region_id, region in regions.items()
         for district in region["districts"]],
        "district",
    )
    output = {
        "regions": [
            {"id": row["id"], "name": row["name"], "lore": row["lore"]}
            for row in regions.values()
        ],
        "districts": [
            {"id": row["id"], "name": row["name"], "regionId": row["regionId"],
             "neighbors": row["neighbors"]}
            for row in districts.values()
        ],
    }
    fields_by_type = {
        "items": ("id", "name", "region", "source", "role", "uses"),
        "enemies": ("id", "name", "region", "habitat", "telegraph", "counter"),
        "bosses": ("id", "name", "region", "arena"),
        "events": ("id", "name", "size", "objective"),
        "secrets": ("id", "name", "region", "at"),
    }
    site_fields = {"items": "source", "enemies": "habitat", "bosses": "arena", "secrets": "at"}
    for kind, fields in fields_by_type.items():
        records = indexed(read_catalog(kind), kind)
        output[kind] = []
        for row in records.values():
            if kind in site_fields:
                site = districts.get(row[site_fields[kind]])
                if not site or site["regionId"] != row["region"]:
                    raise ValueError(f"{row['id']}: missing or wrong-region site")
            entry = {field: row[field] for field in fields}
            if kind == "events":
                entry["sites"] = [variant["district"] for variant in row["variants"]]
                for variant in row["variants"]:
                    site = districts.get(variant["district"])
                    if not site or site["regionId"] != variant["region"]:
                        raise ValueError(f"{row['id']}: missing or wrong-region event site")
            if kind == "secrets":
                # Store this content server-side when integrated. The accepted
                # discovery/admission owner must authorize each reveal.
                entry["revealBinding"] = "pending"
            output[kind].append(entry)
    return output


if __name__ == "__main__":
    print(json.dumps(entries(), indent=2, sort_keys=True))
