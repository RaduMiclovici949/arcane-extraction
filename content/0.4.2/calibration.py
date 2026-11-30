"""Report authored content distributions and summarize supplied playtest observations."""

import argparse
from collections import Counter, defaultdict
import csv
import json
import math
from pathlib import Path
from statistics import median

from binding_inventory import read_catalog

METRICS = {
    "quest_reward_gold": "gold",
    "quest_reward_xp": "xp",
    "loot_value_extracted": "gold",
    "progression_xp_per_hour": "xp/hour",
    "redeploy_seconds": "seconds",
    "encounter_clear_seconds": "seconds",
    "encounter_damage_taken": "hp",
}


def authored():
    quests = read_catalog("quests")
    regions = read_catalog("regions")
    return {
        "questCategories": dict(Counter(quest["category"] for quest in quests)),
        "itemRewardQuantities": dict(Counter(
            quest["reward"]["itemQuantity"] for quest in quests
        )),
        "rewardProgressSources": dict(Counter(quest["reward"]["progressSource"] for quest in quests)),
        "regionLootSlotsByPool": {
            region["id"]: dict(Counter(
                slot["pool"] for district in region["districts"] for slot in district["containers"]
            )) for region in regions
        },
        "bossPhaseCounts": {boss["id"]: len(boss["phases"]) for boss in read_catalog("bosses")},
        "status": "authored counts only; probabilities, rewards, pacing and difficulty are unmeasured",
    }


def observations(rows):
    groups = defaultdict(list)
    seen = set()
    for line, row in enumerate(rows, 2):
        metric = row["metric"]
        identity = (row["buildSha"], row["cohort"], row["scenario"], metric, row["sampleId"])
        if (metric not in METRICS or row["unit"] != METRICS[metric]
                or not all(field.strip() for field in identity) or identity in seen):
            raise ValueError(f"Line {line}: invalid metric, unit or sample identity")
        value = float(row["value"])
        if not math.isfinite(value) or value < 0:
            raise ValueError(f"Line {line}: expected a finite nonnegative observation")
        seen.add(identity)
        groups[identity[:-1]].append(value)
    report = []
    for (build, cohort, scenario, metric), sample in sorted(groups.items()):
        sample.sort()
        report.append({
            "buildSha": build, "cohort": cohort, "scenario": scenario, "metric": metric,
            "unit": METRICS[metric], "count": len(sample),
            "minimum": sample[0], "median": median(sample),
            "p90NearestRank": sample[math.ceil(0.9 * len(sample)) - 1],
            "maximum": sample[-1],
        })
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--observations", type=Path, help="CSV of collected playtest samples")
    args = parser.parse_args()
    report = {"authored": authored()}
    if args.observations:
        with args.observations.open(encoding="utf-8-sig", newline="") as stream:
            report["observations"] = observations(csv.DictReader(stream))
    print(json.dumps(report, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
