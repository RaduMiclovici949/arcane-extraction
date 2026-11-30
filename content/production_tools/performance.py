"""WP5: benchmark scenarios and offline measurement aggregation."""
import argparse
from collections import defaultdict
import csv
import json
import math
from pathlib import Path
import statistics

METRICS = {
    "server_memory_mb": "MB", "client_memory_mb": "MB", "frame_ms": "ms",
    "npc_sim_ms": "ms", "enemy_sim_ms": "ms", "network_in_kbps": "KB/s",
    "network_out_kbps": "KB/s", "stream_initial_ms": "ms", "stream_cells": "count",
    "remote_events_per_second": "events/s", "visible_triangles": "triangles",
    "active_emitters": "count", "visible_particles": "count",
}

SCENARIOS = {
    "hub_idle": "Warm up the client and hold at the same hub entrance.",
    "district_walk": "Follow an identical district route and record streaming transitions.",
    "npc_shift": "Hold the same camera while the configured population changes shifts.",
    "encounter": "Repeat the same enemy or boss phase and spell sequence.",
    "crowded_casts": "Repeat concurrent spell effects only after 0.6 multiplayer access.",
}


def summarize(rows):
    groups = defaultdict(list)
    seen = set()
    for row in rows:
        dimensions = tuple(row[key] for key in ("build", "scenario", "device", "settings", "metric"))
        _, scenario, _, _, metric = dimensions
        identity = (*dimensions, row["sample"])
        value = float(row["value"])
        if (scenario not in SCENARIOS or METRICS.get(metric) != row["unit"]
                or not all(identity) or identity in seen or not math.isfinite(value) or value < 0):
            raise ValueError(f"Invalid or duplicate measurement: {identity}")
        seen.add(identity)
        groups[dimensions].append(value)
    return [
        dict(zip(("build", "scenario", "device", "settings", "metric"), dims))
        | {"count": len(values), "median": statistics.median(values),
           "p95NearestRank": sorted(values)[math.ceil(len(values) * 0.95) - 1], "peak": max(values)}
        for dims, values in sorted(groups.items())
    ]


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--samples", type=Path)
    args = cli.parse_args()
    result = {"scenarios": SCENARIOS, "metricUnits": METRICS, "status": "not_run"}
    if args.samples:
        with args.samples.open(encoding="utf-8-sig", newline="") as source:
            result["summaries"] = summarize(csv.DictReader(source))
        if result["summaries"]:
            result["status"] = "supplied_measurements"
    print(json.dumps(result, indent=2, sort_keys=True))
