"""Repeatable synthetic regressions. No Studio, profile store or telemetry."""
import json
from pathlib import Path
import tempfile
import unittest

from analytics import summarize as analytics
from assets import validate as assets
from economy import DEFAULTS, account
from localization import compare, english
from performance import summarize as performance
from preview_security import verify


class ToolChecks(unittest.TestCase):
    def test_asset_rejects_duplicate_and_missing_attachment(self):
        with tempfile.TemporaryDirectory() as path:
            root = Path(path)
            model = "AE_H_ENV_HouseWall_A_v001.gltf"
            (root / model).write_text(json.dumps({
                "asset": {"version": "2.0"}, "nodes": [{"name": "Pivot", "mesh": 0}],
                "accessors": [{"count": 3}], "meshes": [{"primitives": [{"attributes": {"POSITION": 0}}]}],
            }), encoding="utf-8")
            row = dict(id="REG.H", model=model, status="blockout",
                       budgetProfile="building_module", license="fixture", pivotNode="Pivot")
            result = assets({"REG.H": {}, "REG.S": {}}, [row, dict(row, id="REG.S", collisionNode="Absent")], root)
            self.assertEqual(result["metrics"][0]["triangles"], 1)
            messages = [finding["message"] for finding in result["findings"] if finding["level"] == "error"]
            self.assertEqual(len(messages), 2)
            self.assertTrue(any("Duplicate export" in message for message in messages))
            self.assertIn("Missing required node Absent", messages)

    def test_account_repeats_and_paid_protection_never_creates_cash(self):
        base = {"gates": [1], "kits": [200], "acts": [300], "bonus": [200],
                "probs": [0.75], "loots": [250]}
        config = {**DEFAULTS, "hours": 2, "successShift": -0.7}
        first = account(base, config, True, 38000)
        self.assertEqual(first, account(base, config, True, 38000))
        self.assertGreater(first["ledger"]["sigilsConsumed"], 0)
        self.assertLessEqual(first["ledger"]["insuredReplacement"], 0)
        self.assertGreaterEqual(first["gold"], 0)

    def test_preview_isolation(self):
        self.assertEqual(verify()["sourceChecks"], "passed")

    def test_benchmark_duplicate_and_unit_checks(self):
        row = dict(build="fixture", scenario="district_walk", device="synthetic", settings="fixture",
                   metric="frame_ms", sample="a", value="20", unit="ms")
        self.assertEqual(performance([row])[0]["p95NearestRank"], 20)
        with self.assertRaises(ValueError):
            performance([row, row])
        with self.assertRaises(ValueError):
            performance([dict(row, unit="FPS")])

    def test_translation_preserves_variables_and_marks_unrendered(self):
        keys = english()
        self.assertIn("quest.MAIN.038.title", keys)
        self.assertGreater(len(keys), 900)
        result = compare({"one": "Hi {name}", "two": "Text"}, {"one": "Hi {wrong}"}, 1.35)
        self.assertEqual(result["missing"], ["two"])
        self.assertEqual(result["invalid"], ["one"])
        self.assertEqual(result["renderedTextOverflow"], "not_run")

    def test_analytics_rejects_personal_columns_and_missing_is_not_zero(self):
        row = dict(build="fixture", cohort="new", window="day1", event="cohort_size", count="10")
        self.assertIsNone(analytics([row])[0]["d1"])
        with self.assertRaises(ValueError):
            analytics([dict(row, playerId="1")])


if __name__ == "__main__":
    unittest.main()
