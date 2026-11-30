"""WP7: export stable 0.4 translation keys or check a candidate translation."""
import argparse
import json
from pathlib import Path
import re
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "0.4.2"))
from binding_inventory import read_catalog

TOKEN = re.compile(r"\{[A-Za-z_][A-Za-z0-9_]*\}")


def english():
    output = {}
    for records, name in [("npcs", "npc"), ("quests", "quest")]:
        for row in read_catalog(records):
            key = f"{name}.{row['id']}"
            text = {"name": row["name"]} if name == "npc" else {"title": row["title"]}
            if name == "quest" and isinstance(row["playerText"], str):
                text["playerText"] = row["playerText"]
            text.update({f"dialogue.{field}": value for field, value in row["dialogue"].items()
                         if isinstance(value, str) and value})
            for field, value in text.items():
                identity = f"{key}.{field}"
                if identity in output:
                    raise ValueError(f"Duplicate localization key: {identity}")
                output[identity] = value
    return output


def compare(source, translation, max_ratio):
    missing, extra = set(source) - translation.keys(), set(translation) - source.keys()
    invalid, overflow_review = [], []
    for key in sorted(source.keys() & translation.keys()):
        localized = translation[key]
        if (not isinstance(localized, str) or not localized.strip()
                or sorted(TOKEN.findall(source[key])) != sorted(TOKEN.findall(localized))):
            invalid.append(key)
        elif len(localized) > len(source[key]) * max_ratio:
            overflow_review.append(key)
    return {"missing": sorted(missing), "extra": sorted(extra), "invalid": invalid,
            "potentialOverflow": overflow_review, "renderedTextOverflow": "not_run"}


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--translation", type=Path)
    cli.add_argument("--review-expansion", type=float, default=1.35)
    args = cli.parse_args()
    source = english()
    if args.translation:
        result = compare(source, json.loads(args.translation.read_text(encoding="utf-8-sig")),
                         args.review_expansion)
        print(json.dumps(result, ensure_ascii=True, indent=2, sort_keys=True))
        raise SystemExit(bool(result["missing"] or result["invalid"]))
    print(json.dumps(source, ensure_ascii=True, indent=2, sort_keys=True))
