"""Extend the original seeded progression probe with an auditable scenario ledger."""
import argparse
from collections import Counter
from contextlib import redirect_stdout
import io
import json
import math
from pathlib import Path
import random
import runpy
import statistics
import tempfile

from upstream import stage

# Unmeasured scenario inputs. Existing tier progression/kit/loot values come from the probe.
DEFAULTS = {
    "hours": 100, "trials": 128, "seed": 38000, "successShift": 0,
    "questAndContractGoldPerSuccess": 20, "craftAndUpgradeSpendPerSuccess": 65,
    "housingCost": 2500, "businessGoldPerRun": 20, "marketShare": 0.2,
    "listingFee": 0.01, "saleTax": 0.05, "sigilCoverage": 1000,
    "paidStartingSigils": 10, "paidPlanSigilsPerHour": 0, "ascendAt100": True,
}


def account(base, config, paid, seed):
    rng = random.Random(seed)
    gold, xp, level, rank = 500, 0, 1, 0
    entries, owned = Counter(), None
    housing = False
    credits = config["paidStartingSigils"] if paid else 0

    def post(key, amount):
        nonlocal gold
        if gold + amount < 0:
            raise ValueError(f"Unfunded {key}")
        entries[key] += amount
        gold += amount

    for step in range(config["hours"] * 4):
        i = max(i for i, gate in enumerate(base["gates"]) if gate <= level)
        kit = base["kits"][i]
        if gold < (kit if owned != i else 0) + round(kit * 0.05):
            entries["recoveryPeriods"] += 1
            post("legalRecovery", round(kit * 0.25))
            xp += round(base["acts"][i] * 0.75)
        else:
            if owned != i:
                post("replacement", -kit)
                owned = i
            post("admissionSupplies", -round(kit * 0.05))
            if paid and step % 4 == 0:
                credits += config["paidPlanSigilsPerHour"]
            insured = credits > 0
            if insured:
                credits -= 1
                entries["sigilsConsumed"] += 1
            chance = min(0.95, max(0.05, base["probs"][i] + config["successShift"]))
            success = rng.random() < chance
            xp += round((base["acts"][i] + (base["bonus"][i] if success else 0)) * (1 + 0.02 * rank))
            if success:
                loot = round(base["loots"][i] * rng.lognormvariate(-0.5 * 0.55**2, 0.55))
                market = round(loot * config["marketShare"]) if level >= 5 else 0
                post("directLoot", loot - market)
                # Seller proceeds are transfers, tracked separately from gold creation.
                if market:
                    post("marketTransfers", market)
                    post("marketFees", -math.ceil(market * config["listingFee"]) - math.ceil(market * config["saleTax"]))
                post("questAndContractGold", config["questAndContractGoldPerSuccess"])
                post("craftingAndUpgrades", -min(gold, config["craftAndUpgradeSpendPerSuccess"]))
                entries["successes"] += 1
            else:
                entries["failures"] += 1
                if insured:
                    coverage = min(kit, config["sigilCoverage"])
                    entries["protectedKitValue"] += coverage
                    # Scenario abstraction: apply protection to replacement at loss, never create currency.
                    remainder = kit - coverage
                    if gold >= remainder:
                        post("insuredReplacement", -remainder)
                    else:
                        owned = None
                else:
                    owned = None
        if not housing and gold >= config["housingCost"] + kit:
            post("housing", -config["housingCost"])
            housing = True
        if housing:
            post("businessIncome", config["businessGoldPerRun"])
        while level < 100 and xp >= 150 + 50 * level:
            xp -= 150 + 50 * level
            level += 1
            post("levelGold", min(10 * level, 500) + {10: 100, 35: 250, 60: 500, 100: 1000}.get(level, 0))
        if level == 100 and rank == 0 and config["ascendAt100"]:
            post("ascensionGoldReset", -gold)
            rank, level, xp, owned, housing = 1, 1, 0, None, False
    cash_keys = set(entries) - {"recoveryPeriods", "sigilsConsumed", "protectedKitValue", "successes", "failures"}
    assert gold == 500 + sum(entries[key] for key in cash_keys)
    return {"gold": gold, "level": level, "rank": rank, "ledger": entries}


def run(archive, config, output):
    with tempfile.TemporaryDirectory() as scratch:
        root = Path(scratch)
        stage(archive, root, ["progression_probe.py", "simulate.py", "SPELL_CATALOGUE_v0.1.csv"])
        with redirect_stdout(io.StringIO()):
            base = runpy.run_path(str(root / "progression_probe.py"))
            runpy.run_path(str(root / "simulate.py"))
        output.mkdir(parents=True, exist_ok=True)
        for report in sorted(root.glob("*_probe.csv")):
            (output / ("upstream_" + report.name)).write_bytes(report.read_bytes())
    scenarios = {}
    for label, paid in [("free_fixture", False), ("paid_sigil_fixture", True)]:
        cohort = [account(base, config, paid, config["seed"] + i) for i in range(config["trials"])]
        keys = set().union(*(row["ledger"] for row in cohort))
        scenarios[label] = {
            "medianGold": statistics.median(row["gold"] for row in cohort),
            "medianLevel": statistics.median(row["level"] for row in cohort),
            "ascendedFraction": sum(row["rank"] for row in cohort) / len(cohort),
            "medianLedger": {key: statistics.median(row["ledger"][key] for row in cohort) for key in sorted(keys)},
        }
    return {"status": "synthetic sensitivity only, not actual players or a market-clearing simulation",
            "assumptions": config, "cohorts": scenarios}


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("handoff", type=Path)
    cli.add_argument("output", type=Path)
    cli.add_argument("--assumptions", type=Path)
    args = cli.parse_args()
    overrides = json.loads(args.assumptions.read_text(encoding="utf-8")) if args.assumptions else {}
    if set(overrides) - DEFAULTS.keys():
        cli.error("Unknown assumption keys")
    config = {**DEFAULTS, **overrides}
    if (config["hours"] < 1 or config["trials"] < 1 or not 0 <= config["marketShare"] <= 1
            or not 0 <= config["listingFee"] + config["saleTax"] <= 1
            or any(not math.isfinite(value) or value < 0 for key, value in config.items() if key != "successShift")
            or not math.isfinite(config["successShift"])):
        cli.error("Invalid simulation assumptions")
    print(json.dumps(run(args.handoff, config, args.output), indent=2, sort_keys=True))
