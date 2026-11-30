"""Project offline safe-hub directory data from the authored neighborhoods."""

import argparse
import json

from binding_inventory import indexed, read_catalog


def directory():
    neighborhoods = indexed(read_catalog("neighborhoods"), "neighborhood")
    regions = indexed(read_catalog("regions"), "region")
    linked = {region["neighborhood"]: region_id for region_id, region in regions.items()}
    if set(linked) != set(neighborhoods) or len(linked) != len(regions):
        raise ValueError("Each expedition region must have one distinct neighborhood")
    result = []
    for identity, neighborhood in neighborhoods.items():
        destinations = []
        for label, facilities in neighborhood["services"].items():
            if not label or not facilities or not all(isinstance(name, str) and name for name in facilities):
                raise ValueError(f"{identity}: invalid directory destination or facility")
            destinations.append({"label": label, "facilities": facilities})
        result.append({
            "neighborhoodId": identity,
            "regionId": linked[identity],
            "displayName": neighborhood["name"],
            "destinations": destinations,
        })
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--query", default="")
    query = parser.parse_args().query.strip().casefold()
    result = directory()
    if query:
        result = [
            {**row, "destinations": matches}
            for row in result
            if (matches := [
                destination for destination in row["destinations"]
                if any(query in label.casefold() for label in [
                    row["displayName"], destination["label"], *destination["facilities"],
                ])
            ])
        ]
    print(json.dumps(result, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
