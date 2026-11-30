"""Validate shared schemas, archive integrity and representative proposed records."""
import argparse
import copy
import hashlib
import json
from pathlib import Path
from zipfile import ZipFile

from jsonschema import Draft202012Validator


def load_schema(path):
    schema = json.loads(path.read_text(encoding="utf-8-sig"))
    Draft202012Validator.check_schema(schema)
    return {
        name: Draft202012Validator({**schema, "$ref": f"#/$defs/{name}"})
        for name in schema["$defs"] if name != "id"
    }


def verify_archive(path):
    with ZipFile(path) as archive:
        bad_file = archive.testzip()
        if bad_file:
            raise ValueError(f"{path.name}: CRC mismatch for {bad_file}")
        manifests = [name for name in archive.namelist() if name.endswith("/MANIFEST.sha256")]
        for manifest in manifests:
            root = manifest.rsplit("/", 1)[0]
            lines = archive.read(manifest).decode("utf-8-sig").splitlines()
            for line in lines:
                digest, name = line.split(maxsplit=1)
                actual = hashlib.sha256(archive.read(f"{root}/{name}")).hexdigest()
                if actual != digest:
                    raise ValueError(f"{path.name}: invalid digest for {name}")
        print(f"{path.name}: CRC and {len(manifests)} manifest(s) verified")


def validate_catalog(archive_path, validators):
    total = 0
    with ZipFile(archive_path) as archive:
        for name, validator in validators.items():
            entry = f"Arcane_Extraction_0.4.2/catalog/{name}.json"
            records = json.loads(archive.read(entry))
            seen = set()
            for record in records:
                validator.validate(record)
                record_id = record["id"]
                if record_id in seen:
                    raise ValueError(f"{entry}: duplicate ID {record_id}")
                seen.add(record_id)
            total += len(records)
    print(f"Content contract: {total} records across {len(validators)} catalogs")


def validate_examples(validators):
    source = {"namespace": "items", "id": "H.I1"}
    receipt = {"receiptId": "r1", "characterId": "c1", "operationId": "o1", "source": "gather.commit", "target": source}
    cases = [
        ("binding", {"source": source, "status": "pending"}, {"status": "verified"}),
        ("equipment", {"id": "armor", "kind": "Armor", "tier": 1}, {"tier": 5}),
        ("spell", {"id": "Fireball", "displayName": "Fireball", "kind": "Projectile", "tier": 1,
                   "source": "Buy", "manaCost": 20, "cooldown": 0.8}, {"manaCost": -1}),
        ("lootPool", {"id": "H.P1", "entries": [{"itemId": "H.I1", "weight": 1}]},
         {"entries": [{"itemId": "H.I1", "weight": 0}]}),
        ("progressionLevel", {"level": 1, "cumulativeXp": 0, "xpToNext": 200}, {"level": 0}),
        ("questReceipt", {"receipt": receipt, "questInstanceId": "q1", "requirementId": "SIDE.001.V1"},
         {"questInstanceId": ""}),
        ("settlementReceipt", {"receiptId": "r1", "characterId": "c1", "expeditionId": "e1",
                               "admissionId": "a1", "outcome": "extract", "state": "committed"},
         {"state": "pending"}),
    ]
    for name, valid, invalid_fields in cases:
        validator = validators[name]
        validator.validate(valid)
        invalid = copy.deepcopy(valid)
        invalid.update(invalid_fields)
        if validator.is_valid(invalid):
            raise ValueError(f"{name}: defective fixture was accepted")
    print(f"Supplemental contract: {len(cases)} valid and {len(cases)} rejected fixtures")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archives", type=Path, help="Folder containing the four handoff ZIPs")
    args = parser.parse_args()
    schema_dir = Path(__file__).resolve().parents[1] / "docs" / "coordination" / "v1"
    archives = (
        "Arcane_Extraction_025_Claude_Handoff.zip",
        "Arcane_Extraction_0.3_FINAL_HANDOFF.zip",
        "Arcane_Extraction_0.4.2_Claude_Code_Handoff.zip",
        "Arcane_Extraction_0.5_Visual_Production_Package.zip",
    )
    for name in archives:
        verify_archive(args.archives / name)
    validate_catalog(args.archives / archives[2], load_schema(schema_dir / "content.schema.json"))
    validate_examples(load_schema(schema_dir / "supplemental.schema.json"))


if __name__ == "__main__":
    main()
