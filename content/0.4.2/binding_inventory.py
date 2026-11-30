"""Build the offline 0.4.2 pending binding inventory from authored IDs."""

import argparse
from collections import Counter
import json
from pathlib import Path

CATALOG = Path(__file__).resolve().parent / "catalog"


def read_catalog(name):
    return json.loads((CATALOG / f"{name}.json").read_text(encoding="utf-8"))


def indexed(records, namespace):
    result = {}
    for record in records:
        identity = record["id"]
        if not isinstance(identity, str) or not identity or identity in result:
            raise ValueError(f"Invalid or repeated {namespace} ID: {identity!r}")
        result[identity] = record
    return result


def resolve_at_site(anchors, identity, site, source):
    anchor = anchors.get(identity)
    if anchor is None or (site is not None and anchor["site"] != site):
        raise ValueError(f"{source}: missing or wrong-site anchor {identity}")
    return anchor


def pending_sites(records, namespace):
    for identity, record in records.items():
        if record["runtimeBinding"] != "pending":
            raise ValueError(f"{namespace} {identity}: runtime binding requires the accepted handoff")
        yield {"id": identity, "site": record["site"], "kind": record["kind"], "status": "pending"}


def inventory():
    anchors = indexed(read_catalog("anchors"), "world anchor")
    providers = indexed(read_catalog("service_providers"), "NPC provider")
    quests = indexed(read_catalog("quests"), "quest")
    anchor_rows = list(pending_sites(anchors, "world anchor"))
    provider_rows = list(pending_sites(providers, "NPC provider"))
    for row in provider_rows:
        provider = providers[row["id"]]
        anchor = resolve_at_site(anchors, provider["anchorId"], row["site"], row["id"])
        expected = {"public": "public_intake", "restricted": "sealed_intake"}[row["kind"]]
        if anchor["kind"] != expected:
            raise ValueError(f"{row['id']}: provider permission does not match {anchor['id']}")
        row["anchorId"] = anchor["id"]

    predicates = []
    for quest_id, quest in quests.items():
        requirements = indexed(quest["objective"]["requirements"], f"{quest_id} predicate")
        for predicate_id, predicate in requirements.items():
            anchor = resolve_at_site(anchors, predicate["anchorId"], None, predicate_id)
            predicates.append({
                "questId": quest_id,
                "id": predicate_id,
                "source": predicate["source"],
                "anchorId": anchor["id"],
                "site": anchor["site"],
                "evidenceFields": predicate["evidenceFields"],
                "bindings": predicate["bindings"],
                "status": "pending",
            })
    return {"questEvidence": predicates, "npcProviders": provider_rows, "worldAnchors": anchor_rows}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", action="store_true", help="Emit all pending rows as JSON")
    args = parser.parse_args()
    report = inventory()
    if args.json:
        print(json.dumps(report, indent=2, sort_keys=True))
        return
    for catalog, records in report.items():
        print(f"{catalog}: {len(records)} pending")
    counts = Counter(row["source"] for row in report["questEvidence"])
    for source, count in sorted(counts.items()):
        print(f"  {source}: {count}")


if __name__ == "__main__":
    main()
