"""Offline acceptance checks for the F01–F07 design contracts."""
import copy
import json
import re

from validate_revision import check, indexed, load_catalog

ORDINARY = {"EV1", "EV2", "EV3", "EV4", "EV5", "EV6", "EV7", "EV8",
            "EV9", "EV10", "EV12", "EV13"}


def validate_final(root, data=None, rules=None):
    data = load_catalog(root) if data is None else data
    if rules is None:
        rules = json.loads((root / "catalog/final_rules.json").read_text(encoding="utf8"))
    decisions = (root / "FOUNDER_DECISIONS.md").read_text(encoding="utf8")
    check(re.findall(r"^\| (F0[1-7]) \| Approved \|", decisions, re.M)
          == [f"F0{number}" for number in range(1, 8)], "F01–F07 approval register")
    quests = indexed(data["quests"], "quest")
    first = quests["MAIN.038"]
    proof = rules["F01"]
    predicate = first["objective"]["requirements"][0]
    check(proof["scope"] == "character" and proof["source"] == predicate["source"] == "expedition.settle"
          and proof["writeAt"] == "first_qualifying_committed_settlement"
          and proof["requiresQuestActivation"] is False
          and proof["survivesAscensionAndHistoryPruning"] is True
          and proof["order"] == "authoritative_character_settlement_sequence"
          and predicate["proofReference"] == proof["proofKey"] != proof["claimKey"] == first["reward"]["claimKey"]
          and first["reward"]["claimScope"] == "character" and first["reward"]["replayGrants"] is False
          and first["activation"]["receiptMustFollowActivation"] is False
          and {"characterId", "receiptId", "expeditionId", "outcome", "admissionReceipt", "regionId",
               "ascensionRankAtAdmission", "ascensionResetReceiptId", "settlementSequence", "settledAt"}
          == set(proof["proofFields"]) == set(predicate["evidenceFields"]), "F01 durable proof and separate claim")

    for boss in data["bosses"]:
        policy = boss["personalSettlement"]
        check(policy["claimScope"] == ["characterId", "encounterInstanceId"] and policy["claimCap"] == 1
              and policy["reward"] == boss["reward"] and policy["idleCredit"] is False
              and set(policy["requires"]) == {"terminal_success", "eligible_contribution_in_successful_attempt"}
              and set(policy["contributionKinds"]) == {"effective_damage", "effective_healing", "verified_phase_or_control"}
              and policy["onRetry"] == "return_committed_receipt_or_resume_pending"
              and policy["wipe"] == "clear_failed_attempt_credit_keep_instance_and_committed_grants",
              f"F02 {boss['id']} personal boss award")

    events = indexed(data["events"], "event")
    check({e["id"] for e in events.values() if "personalSettlement" in e} == ORDINARY, "F03 ordinary event coverage")
    action_sets = set()
    for event in ORDINARY:
        policy = events[event]["personalSettlement"]
        actions = tuple(policy["qualifyingActions"])
        check(actions and len(set(actions)) == len(actions) and actions not in action_sets
              and all(action.endswith(("_committed", "_verified", "_collected", "_recovered")) for action in actions)
              and set(policy["eligibilityFields"]) == {"characterId", "eventInstanceId", "variantRegion", "phaseId",
                                                      "targetId", "contributionId", "authorizationReceiptId"}
              and policy["claimScope"] == ["characterId", "eventInstanceId"] and policy["claimCap"] == 1
              and policy["requiresCommittedContribution"] is True and policy["idleCredit"] is False
              and policy["onClose"] == "freeze_eligible_contributors_and_settle_only_committed_contributions"
              and policy["onRetry"] == "return_committed_receipt_or_resume_pending"
              and policy["onReconnect"] == "restore_same_instance_progress_or_existing_claim"
              and policy["physicalLoot"] == "inherited_ownership_and_crime_policy", f"F03 {event} contribution")
        action_sets.add(actions)

    eclipse = rules["F04"]
    dust = quests["SIDE.079"]
    astral = indexed(data["regions"], "region")["A"]
    check(eclipse["id"] == dust["objective"]["constraints"]["scheduleId"] == "A.eclipse"
          and eclipse["id"] in astral["environmentalVariations"]
          and eclipse["site"] == dust["location"] == "A.D09"
          and eclipse["kind"] == "scheduled_environmental_variation"
          and eclipse["clueSources"] == [dust["giver"], dust["service"]["fallbackProviderId"]]
          and eclipse["clock"] == "server" and eclipse["repeats"] is True
          and eclipse["countdownAfterClue"] is True and eclipse["windowRule"]
          and {"scheduleId", "windowId", "committedAt"} <= set(dust["objective"]["requirements"][0]["evidenceFields"]),
          "F04 scheduled reachable eclipse and clue countdown")

    board = rules["F05"]
    check((board["dailyChoices"], board["weeklyContracts"], board["maxActiveAcrossTypes"],
           board["freeRerollsPerCategoryCycle"]) == (3, 5, 5, 1)
          and board["rotatingCategories"] == ["daily", "weekly"] and board["persistentCategories"] == ["grand", "career"]
          and board["tierRange"] == ["Apprentice", "Archmage"] and board["unfinishedExpiryPenalty"] is False
          and board["rerollOnlyUnaccepted"] is True
          and {"issuedOfferId", "category", "cycleId", "version", "expiresAt", "progress", "rewardId"} <= set(board["offerFields"]),
          "F05 issuance, reroll and active limits")
    for template in (q for q in quests.values() if q["category"] == "contract"):
        check(template["repeat"]["issuancePolicy"] == "F05"
              and {"current offer version", "five-active global cap"} <= set(template["activation"]["offerRequirements"])
              and template["reward"]["instanceKey"] == "issuedOfferId", f"F05 {template['id']} offer binding")

    echo = next(v["encounter"] for v in events["EV14"]["variants"] if v["region"] == "M")
    check(echo["id"] == "EB.EV14.M" and echo["approval"] == "F06"
          and echo["status"] == "founder_approved_regional_variant"
          and len(events) == 14 and sum(len(e["variants"]) for e in events.values()) == 28, "F06 EV14 variant scope")

    timing = rules["F07"]
    check(timing["clock"] == "server" and timing["standardChannelSeconds"] == 8
          and timing["supersedesHistoricalSeconds"] == 5
          and all(gate["standardChannelSeconds"] == 8 for r in data["regions"] for gate in r["gates"]),
          "F07 extraction timing")


def run_final_regressions(root):
    data = load_catalog(root)
    rules = json.loads((root / "catalog/final_rules.json").read_text(encoding="utf8"))
    cases = [
        ("F01 activation-dependent proof", lambda d, r: r["F01"].update(requiresQuestActivation=True)),
        ("F01 proof treated as reward", lambda d, r: r["F01"].update(proofKey=r["F01"]["claimKey"])),
        ("F02 duplicate boss reward", lambda d, r: d["bosses"][0]["personalSettlement"].update(claimCap=2)),
        ("F02 credit from failed attempt", lambda d, r: d["bosses"][0]["personalSettlement"]["requires"].pop()),
        ("F03 idle event payout", lambda d, r: d["events"][0]["personalSettlement"].update(idleCredit=True)),
        ("F03 reconnect changes instance", lambda d, r: d["events"][0]["personalSettlement"].update(onReconnect="new_instance")),
        ("F04 missing discoverable countdown", lambda d, r: r["F04"].update(countdownAfterClue=False)),
        ("F04 one-off window", lambda d, r: r["F04"].update(repeats=False)),
        ("F05 sixth active contract", lambda d, r: r["F05"].update(maxActiveAcrossTypes=6)),
        ("F05 second free reroll", lambda d, r: r["F05"].update(freeRerollsPerCategoryCycle=2)),
        ("F06 approval missing", lambda d, r: next(e for e in d["events"] if e["id"] == "EV14")["variants"][1]["encounter"].update(approval="")),
        ("F07 historical gate timing", lambda d, r: d["regions"][0]["gates"][0].update(standardChannelSeconds=5)),
    ]
    for label, mutate in cases:
        mutated_data, mutated_rules = copy.deepcopy((data, rules))
        mutate(mutated_data, mutated_rules)
        try:
            validate_final(root, mutated_data, mutated_rules)
        except ValueError as error:
            check(str(error).startswith(label[:3]), f"{label} unexpectedly rejected: {error}")
            print(f"REJECTED {label}: {error}")
        else:
            raise ValueError(f"Validator accepted defective fixture: {label}")
    print(f"FINAL REGRESSIONS PASS: {len(cases)} defective fixtures rejected.")
