"""Prepare isolated fixture inputs and reuse the existing integration cases."""
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from runtime_cases import authored_cases

PROFILES = {
    "fresh": {"purpose": "tutorial and first extraction", "fixtureLevel": 1, "fixtureRank": 0},
    "returning": {"purpose": "storage, equipment and redeploy", "fixtureLevel": 20, "fixtureRank": 0},
    "ascended": {"purpose": "post-reset proof before quest activation", "fixtureLevel": 60, "fixtureRank": 1},
}
SCENARIOS = [
    {"id": "UI-inventory", "fixture": "returning",
     "steps": ["filter inventory", "sort by value", "inspect an item", "cancel equip", "confirm equip"]},
    {"id": "UI-accessibility", "fixture": "fresh",
     "steps": ["navigate wide and narrow menus", "increase touch target size", "select a map district",
               "track an objective", "toggle minimap and walk the preview"]},
    {"id": "economy-retry", "fixture": "returning",
     "steps": ["record initial currency and UID counts", "submit a valid authorized transaction",
               "retry the same receipt", "check one debit and one grant"]},
    {"id": "storage-protected", "fixture": "returning",
     "steps": ["attempt destructive action on locked item", "reject stale quote",
               "verify unchanged inventory and balances"]},
]


def suite():
    cases = authored_cases()
    deferred = [row for row in cases["crossCutting"] if row["id"] == "multiplayer"]
    cases["crossCutting"] = [row for row in cases["crossCutting"] if row["id"] != "multiplayer"]
    return {
        "fixtureProfiles": PROFILES,
        "additionalScenarios": [{**case, "runtimeResult": "not_run"} for case in SCENARIOS],
        "existingCases": cases,
        "deferredUntil06": deferred,
        "profileFormat": "descriptive fixtures; never import as persisted profiles",
    }


if __name__ == "__main__":
    print(json.dumps(suite(), indent=2, sort_keys=True))
