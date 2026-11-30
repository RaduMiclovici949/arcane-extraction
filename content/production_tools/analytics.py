"""WP7: proposed event definitions and aggregate-only offline analytics."""
import argparse
import csv
import json
from pathlib import Path

# Semantic proposals; use existing committed server events and owners when wired.
EVENTS = {
    "tutorial_start": "Eligible profile starts onboarding.",
    "kit_claim": "First eligible kit claim commits.",
    "expedition_admitted": "An expedition admission commits.",
    "expedition_extracted": "One admitted expedition commits an extraction.",
    "expedition_died": "One admitted expedition commits a death.",
    "expedition_arrested": "One admitted expedition commits an arrest.",
    "quest_completed": "One quest instance's completion commits.",
    "gold_source": "Aggregate committed gold creation.",
    "gold_sink": "Aggregate committed gold destruction.",
    "cohort_size": "Aggregate count of eligible new profiles.",
    "cohort_active_d1": "Aggregate eligible cohort activity next day.",
    "cohort_active_d7": "Aggregate eligible cohort activity on day seven.",
}


def summarize(rows):
    totals = {}
    allowed = {"build", "cohort", "window", "event", "count"}
    for row in rows:
        if set(row) != allowed or row["event"] not in EVENTS:
            raise ValueError("Expected aggregate-only columns and registered event")
        identity = row["build"], row["cohort"], row["window"]
        count = int(row["count"])
        events = totals.setdefault(identity, {})
        if not all(identity) or count < 0 or row["event"] in events:
            raise ValueError("Duplicate or invalid aggregate")
        events[row["event"]] = count
    def ratio(n, d):
        return n / d if d and n is not None else None
    report = []
    for (build, cohort, window), c in sorted(totals.items()):
        get = lambda event: c.get(event, 0)
        admitted = get("expedition_admitted")
        cohort_size = get("cohort_size")
        if any(get(event) > cohort_size for event in ("cohort_active_d1", "cohort_active_d7")):
            raise ValueError("Retention numerator exceeds the eligible cohort")
        report.append({"build": build, "cohort": cohort, "window": window, "counts": c,
                       "extractionPerAdmission": ratio(c.get("expedition_extracted"), admitted),
                       "d1": ratio(c.get("cohort_active_d1"), cohort_size),
                       "d7": ratio(c.get("cohort_active_d7"), cohort_size),
                       "netGoldCreated": get("gold_source") - get("gold_sink")})
    return report


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--aggregates", type=Path)
    args = cli.parse_args()
    report = {"eventDefinitions": EVENTS, "collection": "not_configured"}
    if args.aggregates:
        with args.aggregates.open(encoding="utf-8-sig", newline="") as source:
            report["summaries"] = summarize(csv.DictReader(source))
    print(json.dumps(report, indent=2, sort_keys=True))
