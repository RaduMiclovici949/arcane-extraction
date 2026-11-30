"""Check consistency across 0.4 authored exports without a live runtime."""

import unittest

from binding_inventory import inventory
from grimoire_atlas import entries
from npc_quest_content import package
from placement_preview import placement
from regional_content import regions_package
from runtime_cases import authored_cases, schedule_rows


class OfflineIntegration(unittest.TestCase):
    def test_quest_exports_and_runtime_cases_use_same_authority(self):
        content = package()
        cases = {row["id"]: row for row in authored_cases()["quests"]}
        providers = {row["id"] for row in content["providers"]}
        bindings = inventory()["questEvidence"]
        self.assertEqual(len(cases), 220)
        self.assertEqual(len(bindings), 259)
        self.assertEqual(set(cases), {quest["id"] for quest in content["quests"]})
        for quest in content["quests"]:
            with self.subTest(quest=quest["id"]):
                case = cases[quest["id"]]
                self.assertEqual(case["prerequisites"], quest["prerequisites"])
                self.assertIn(case["providerId"], providers)
                self.assertEqual(case["providerId"], quest["service"]["fallbackProviderId"])
                self.assertEqual(set(case["evidenceSources"]), {
                    row["source"] for row in bindings if row["questId"] == quest["id"]
                })

    def test_schedule_adapter_preserves_exact_destinations(self):
        content = package()
        rows = schedule_rows()
        cases = {row["id"]: row for row in authored_cases()["npcs"]}
        self.assertEqual(len(rows), 101)
        self.assertEqual(len(cases), 101)
        self.assertEqual(sum(len(schedule) for schedule in rows.values()), 808)
        for npc in content["npcs"]:
            with self.subTest(npc=npc["id"]):
                schedule = rows[npc["id"]]
                self.assertEqual([[r["at"], r["activity"], r["anchor"]] for r in schedule], npc["schedule"])
                self.assertEqual([r["at"] for r in schedule], cases[npc["id"]]["times"])

    def test_world_preview_matches_regional_acceptance_targets(self):
        regions = regions_package()["regions"]
        cases = authored_cases()
        gates, bosses, event_variants, containers = set(), set(), set(), set()
        for region in regions.values():
            preview = placement(region["region"], 160, 12)
            gates.update(row["id"] for row in preview["markers"] if row["kind"] == "gate")
            containers.update(row["id"] for row in preview["markers"] if row["kind"] == "container")
            bosses.update(row["id"] for row in region["bosses"])
            event_variants.update(
                f"{row['eventId']}:{row['region']}:{row['district']}" for row in region["eventVariants"]
            )
        self.assertEqual(len(containers), 630)
        for name, ids, count in [("gates", gates, 28), ("bosses", bosses, 8), ("eventVariants", event_variants, 28)]:
            self.assertEqual(len(ids), count)
            self.assertEqual(ids, {case["id"] for case in cases[name]})
        self.assertTrue(all(row["durationSeconds"] == 8 for row in cases["gates"]))
        self.assertTrue(all(row["runtimeResult"] == "not_run" for rows in cases.values() for row in rows))

    def test_atlas_keeps_secret_disclosure_pending(self):
        secrets = entries()["secrets"]
        self.assertEqual(len(secrets), 20)
        for row in secrets:
            self.assertEqual(row["revealBinding"], "pending")
            self.assertTrue({"steps", "clue", "reward"}.isdisjoint(row))


if __name__ == "__main__":
    unittest.main()
