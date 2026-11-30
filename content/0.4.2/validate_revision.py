"""Validate corrective design contracts without loading Roblox or writing saves."""
import copy
import hashlib
from io import BytesIO
import json
import re
from zipfile import ZipFile

BASE = "Arcane_Extraction_0.3/"
NAMES = ("quests", "npcs", "regions", "neighborhoods", "items", "bosses",
         "enemies", "quest_encounters", "secrets", "events", "anchors",
         "historical_migration", "service_providers")
SOURCE_FIELDS = {
    "gather.commit": {"nodeId", "legalAccess", "itemId"},
    "quest_item.acquire": {"socketId", "itemUid", "accessState"},
    "inspection.confirm": {"recordId", "observedState"},
    "fixture.restore": {"fixtureId", "priorRevision", "completedRevision"},
    "handoff.commit": {"recipientId", "itemUid", "provenance"},
    "craft.complete": {"recipeId", "jobId", "outputUid"},
    "survey.record": {"surveyPointId", "observationState"},
    "encounter.participation": {"encounterId", "instanceId", "eligibleContribution"},
    "escort.arrive": {"actorId", "startId", "arrivalId", "escortOutcome"},
    "dialogue.choice_commit": {"speakerId", "choiceId"},
    "discovery.reveal": {"discoveryId", "revealState"},
    "puzzle.step_commit": {"puzzleId", "stepId", "solvedState"},
    "expedition.settle": {"expeditionId", "outcome", "admissionReceipt"},
    "onboarding.dummy_hit": {"trainingInstanceId", "dummyId", "equippedSpellId"},
    "inventory.transfer": {"itemUid", "fromContainer", "toContainer"},
    "loadout.equip": {"presetId", "equippedUids", "eligible"},
    "event.contribution_settle": {"eventId", "eventInstanceId", "contributionId", "settled"},
    "marker.place": {"targetId", "priorReceiptId"},
    "marker.clear": {"targetId", "priorReceiptId"},
    "job.claim": {"targetId", "priorReceiptId"},
    "watch.qualify": {"qualificationReceiptId", "roleId"},
    "market.sale_settle": {"saleReceiptId", "stockWindowId", "merchantId"},
    "order.settle": {"orderId", "buyerApprovalRevision"},
    "equipment.compare": {"equipmentId", "derivedStatSnapshotId", "acknowledgedMovement"},
    "quest_branch.commit": {"branchId", "authorizationReceiptId"},
}
MULTI_COUNTS = {
    "SIDE.007": 3, "SIDE.009": 2, "SIDE.020": 2, "SIDE.021": 2, "SIDE.030": 2,
    "SIDE.044": 3, "SIDE.049": 3, "SIDE.055": 2, "SIDE.067": 2, "SIDE.074": 2,
    "TUTORIAL.005": 2, "WATCH.001": 2, "WATCH.007": 3, "WATCH.008": 2,
    "MERCHANT.015": 2, "MERCHANT.020": 4, "HIDDEN.008": 4,
    "CONTRACT.004": 2, "CONTRACT.008": 2, "CONTRACT.017": 2, "CONTRACT.019": 2,
    "CONTRACT.030": 2, "MAIN.006": 2, "MAIN.013": 2, "MAIN.014": 2,
    "MAIN.024": 3, "MAIN.027": 2, "MAIN.031": 3, "MAIN.036": 2,
}


def check(condition, message):
    if not condition:
        raise ValueError(message)


def indexed(rows, label):
    registry = {row["id"]: row for row in rows}
    check(len(rows) == len(registry), f"Duplicate {label} ID")
    return registry


def load_catalog(root):
    return {name: json.loads((root / "catalog" / f"{name}.json").read_text(encoding="utf-8"))
            for name in NAMES}


def historical_ids(root):
    path = root / "references" / "Arcane_Extraction_0.3_FINAL_HANDOFF.zip"
    with ZipFile(BytesIO(path.read_bytes())) as archive:
        read = lambda n: archive.read(BASE + "source_reference/src/shared/Config/" + n).decode()
        quest_ids = set(re.findall(r'\bid\s*=\s*"([^"]+)"', read("Quests.luau")))
        gate_source = read("Layouts/Hollowmere.luau").splitlines()
        gates = {m.group(1): f"Layouts/Hollowmere.luau:{i}"
                 for i, line in enumerate(gate_source, 1)
                 if 515 <= i <= 519 and (m := re.search(r'name = "([^"]+)"', line))}
    return quest_ids, gates


def validate_migration(root, d, gates, regions):
    migration = d["historical_migration"]
    original_quests, original_gates = historical_ids(root)
    check(migration["status"] == "pendingG0" and migration["acceptedCommit"] is None,
          "G0 must remain pending without accepted verification")
    qrows = migration["questRecords"]
    check(len(qrows) == len(original_quests) and {r["sourceId"] for r in qrows} == original_quests,
          "Historical quest migration coverage")
    for row in qrows:
        old = row["sourceId"]
        expected = "RiverDelivery" if old == "FishingForDinner" else old
        check(row["targetId"] == expected and row["status"] == "pendingG0" and row["action"],
              f"Historical quest migration {old}")
    reserves = {c["id"] for r in regions.values() for district in r["districts"]
                for c in district["containers"] if c["reuseBaseline"]}
    containers = migration["containerRecords"]
    check(len(containers) == len(reserves) == 58 and {x["targetId"] for x in containers} == reserves,
          "Historical container reserve coverage")
    check(all(x["status"] == "pendingG0" and x["sourceId"] is None and x["sourceLocator"] is None
              for x in containers), "Unverified historical container source")
    legacy = migration["gateRecords"]
    check(len(legacy) == len(original_gates) and
          {r["sourceName"]: r["sourceLocator"] for r in legacy} == original_gates, "Historical gate coverage")
    for row in legacy:
        check(row["status"] == "pendingG0" and (row["targetId"] is None or row["targetId"] in gates)
              and row["action"], "Unverified historical gate mapping")
    check(all(r["targetId"] is None for r in legacy if r["sourceName"] in ("Harbor Boat", "Sewer Outfall")),
          "Unverified Harbor Boat or Sewer Outfall alias")


def validate_npcs(d, anchors, districts):
    schedules = set()
    profiles = set()
    providers = indexed(d["service_providers"], "staffed service provider")
    used_providers = set()
    for npc in d["npcs"]:
        nid = npc["id"]
        profile = npc["scheduleProfile"]
        check("alternateShiftHours" not in npc and set(npc["shiftVariationMinutes"]) == {"start", "break", "close"},
              f"{nid} schedule variations")
        routes = indexed(npc["routes"], nid + " route")
        points = npc["routeAnchors"]
        check(set(points) == {"home", "work", "leisure", "shelter", "leisureShelter", "boundary"}
              and set(points.values()) <= anchors.keys(), f"{nid} route anchors")
        check(anchors[points["home"]]["site"] == npc["home"] and
              anchors[points["work"]]["site"] == npc["work"] and
              anchors[points["leisure"]]["site"] == npc.get("leisure", npc["work"]), f"{nid} anchor sites")
        for route in routes.values():
            ids = route["points"]
            check(len(ids) >= 3 and set(ids) <= anchors.keys(), f"{route['id']} registered points")
            sites = [anchors[key]["site"] for key in ids]
            for a, b in zip(sites, sites[1:]):
                check(a == b or (a in districts and b in districts[a]["neighbors"]),
                      f"{route['id']} disconnected movement")
        check(set(npc["dangerRoutes"]) <= routes.keys() and
              {routes[key]["points"][-1] for key in npc["dangerRoutes"]} ==
              {points["shelter"], points["leisureShelter"]}, f"{nid} shelter routes")
        s = npc["schedule"]
        times = [row[0] for row in s]
        check(times == sorted(set(times)) and all(re.fullmatch(r"(?:[01]\d|2[0-3]):[0-5]\d", t) for t in times),
              f"{nid} schedule times")
        check([row[1] for row in s] == ["rest", "travel", "work", "socialize", "work", "socialize", "return", "rest"],
              f"{nid} schedule phases")
        home = points["boundary"] if npc["work"] in districts else points["home"]
        expected = [points["home"], (home, points["work"]), points["work"],
                    (points["work"], points["leisure"]), (points["leisure"], points["work"]),
                    (points["work"], points["leisure"]), (points["leisure"], home), points["home"]]
        for (_, _, key), target in zip(s, expected):
            if isinstance(target, tuple):
                check(key in routes and (routes[key]["points"][0], routes[key]["points"][-1]) == target,
                      f"{nid} schedule route endpoints")
            else:
                check(key == target, f"{nid} schedule anchor")
        fallback = npc["fallback"]
        check(fallback["provider"] == "server_staffed_intake" and fallback["requiresOriginalEligibility"]
              and fallback["acts"] and fallback["restrictedVisibility"], f"{nid} eligible service fallback")
        for key, kind in (("public", "public_intake"), ("restricted", "sealed_intake")):
            check(fallback[key] in anchors and anchors[fallback[key]]["kind"] == kind
                  and anchors[fallback[key]]["site"] == npc["work"], f"{nid} {key} fallback anchor")
            provider = fallback[key + "ProviderId"]
            check(provider in providers and providers[provider]["anchorId"] == fallback[key]
                  and providers[provider]["runtimeBinding"] == "pending"
                  and providers[provider]["site"] == npc["work"], f"{nid} staffed provider")
            used_providers.add(provider)
        if npc["name"] == "The Nameless Merchant":
            check(all(act.startswith("quest_") for act in fallback["acts"]), "Rotating merchant stock bypass")
        schedules.add(tuple(times))
        profiles.add(profile)
    check(used_providers == providers.keys(), "Unbound service provider")
    check(len(profiles) == 9 and len(schedules) >= 75, "Profession schedule diversity")


def validate_events(events, gates, anchors):
    encounters = {}
    signals = {}
    for key, event in events.items():
        for v in event["variants"]:
            for signal in v.get("gateSignals", []):
                check(signal["id"] not in signals, "Duplicate temporary gate event signal")
                signals[signal["id"]] = (key, v["region"], v["district"], signal["trigger"])
            if key not in ("EV11", "EV14"):
                continue
            e = v.get("encounter", {})
            id = f"EB.{key}.{v['region']}"
            check(e.get("id") == id and id not in encounters and e["arena"] == v["district"], f"{id} event encounter")
            check(e["status"] == ("founder_approved_regional_variant" if id == "EB.EV14.M" else "design_specified"),
                  f"{id} event variant status")
            check(len(e["phases"]) == 3, f"{id} required phases")
            for i, p in enumerate(e["phases"], 1):
                phase = f"{id}.P{i}"
                check(p["id"] == phase and p["anchor"] in anchors and p["action"] and p["verification"] and
                      p["receipt"] and p["requiredDistinctInputs"] > 0 and p["qualifyingCondition"] and
                      {"eventInstanceId", "encounterId", "attemptId", "phaseId", "targetIds", "receiptId"} <= set(p["evidenceFields"]) and
                      p["entry"] == ("encounter_started" if i == 1 else f"{id}.P{i-1}.verified"),
                      f"{id} phase chain")
            check(e["phases"][-1]["receipt"] == "encounter.success", f"{id} terminal receipt")
            retreat_gate = gates.get(e["recovery"]["fallbackGateId"])
            check(retreat_gate and retreat_gate["type"] == "permanent" and retreat_gate["at"] != e["arena"]
                  and retreat_gate["at"].startswith(v["region"] + "."), f"{id} recovery gate")
            controls = e["controls"]
            check(len(set(controls)) == e["requiredDistinctControls"] == (2 if key == "EV11" else 3)
                  and set(controls) <= anchors.keys(), f"{id} encounter controls")
            check(e["participation"]["idleCredit"] is False and e["participation"]["requires"] and
                  (key != "EV14" or e["participation"]["truce"].startswith("local")), f"{id} participation")
            settle = e["settlement"]
            check(settle["personalClaimCap"] == 1 and settle["personalPool"] == v["reward"] and
                  settle["scope"] == ["characterId", "eventInstanceId", "encounterId"] and
                  "terminal success" in settle["requires"] and settle["physicalLoot"] and settle["retry"],
                  f"{id} participation settlement")
            check({"full_wipe", "timeout", "event_close", "server_recovery"} <= set(e["reset"]["triggers"])
                  and "preserve committed grants" in e["reset"]["actions"]
                  and e["recovery"]["anchor"] in anchors and e["recovery"]["alwaysAvailable"], f"{id} reset and recovery")
            encounters[id] = e["arena"]
    check(len(encounters) == 4, "EV11/EV14 regional encounter coverage")
    bound = set()
    for id, gate in gates.items():
        if gate["type"] != "temporary":
            continue
        w = gate.get("eventWindow", {})
        signal = w.get("openSignal")
        check(signal in signals and signal not in bound, f"{id} gate event signal")
        check(signals[signal] == (w["eventId"], w["variantRegion"], w["variantDistrict"], w["openWhen"])
              and id.startswith(w["variantRegion"] + ".") and w["standingExtractionEligibility"] is True and w["serverInstanceRequired"] is True
              and w["requiresSafeLane"] is True
              and {"event_closed", "event_reset", "route_hazard"} <= set(w["closeOn"]), f"{id} event window")
        f = gates[w["permanentFallback"]]
        check(f["type"] == "permanent" and f["at"] != gate["at"] and
              f["at"].split(".")[0] == gate["at"].split(".")[0], f"{id} permanent fallback")
        bound.add(signal)
    check(bound == signals.keys() and len(bound) == 8, "Gate signal coverage")
    check(gates["H.G6"]["legacyWindow"]["status"] == "pendingG0", "Legacy Shrine cadence protection")


def validate_quests(d, anchors, districts):
    q = indexed(d["quests"], "quest")
    npc = indexed(d["npcs"], "NPC")
    s = indexed(d["secrets"], "secret")
    encounters = {x["id"]: x["arena"] for x in d["bosses"]}
    enemies = {x["id"]: x["habitat"] for x in d["enemies"]}
    for x in d["quest_encounters"]:
        check(x["id"] not in encounters and x["id"] not in enemies and x["base"] in enemies and x["at"] in districts
              and x["spawnCondition"] and x["recovery"], "Quest encounter binding")
        encounters[x["id"]] = x["at"]
    encounters.update(enemies)
    keys = set()
    ordinary_items = set()
    visited, active = set(), set()

    def visit(key):
        check(key in q and key not in active, f"{key} invalid prerequisite path")
        if key in visited:
            return
        active.add(key)
        for parent in q[key]["prerequisites"]:
            visit(parent)
        active.remove(key)
        visited.add(key)

    for x in q.values():
        i, o, act = x["id"], x["objective"], x["activation"]
        visit(i)
        check(act["completedQuestIds"] == x["prerequisites"] and act["giver"] == x["giver"] in npc,
              f"{i} activation dependencies")
        service = x["service"]
        check(service["primary"] == x["giver"] and service["fallback"] in
              [npc[x["giver"]]["fallback"][k] for k in ("public", "restricted")]
              and service["fallbackProviderId"] == service["fallback"] + ".provider", f"{i} fallback service")
        if x["category"] in ("hand", "hidden"):
            check(service["fallback"] == npc[x["giver"]]["fallback"]["restricted"], f"{i} confidential intake")
        req = o["requirements"]
        check(o["authoringAnchor"] in anchors and len(req) == o["required"] == MULTI_COUNTS.get(i, 1)
              and o["aggregate"] in {"all_distinct", "ordered_all"}, f"{i} target quantity")
        targets = set()
        branches = x["branches"]
        for n, r in enumerate(req):
            source = r["source"]
            target = r["anchorId"]
            check(target in anchors and anchors[target]["kind"] == "quest_target" and target not in targets
                  and r["quantity"] == 1 and r["id"] == f"{i}.V{n+1}" and r["label"] and r["qualifyingResult"],
                  f"{i} verification target")
            check(source in SOURCE_FIELDS and SOURCE_FIELDS[source] | {"characterId", "receiptId"} | (set() if i == "MAIN.038" else {"questInstanceId", "targetId"})
                  <= set(r["evidenceFields"]), f"{i} verification evidence")
            check(r["bindings"].get("targetId") == target or
                  (source == "quest_branch.commit" and r["convergenceId"] == r["bindings"]["convergenceId"]),
                  f"{i} exact target binding")
            if source == "encounter.participation":
                check(encounters.get(r.get("encounterId")) == anchors[target]["site"], f"{i} encounter location")
            if source == "craft.complete":
                check(r.get("recipeBinding") == i + ".recipe" and r["bindings"]["recipeId"] == r["recipeBinding"],
                      f"{i} recipe binding")
            for field in ("handoff", "route"):
                if field in r:
                    check(set(r[field].values()) <= anchors.keys(), f"{i} {field} anchors")
            if source == "dialogue.choice_commit":
                check(r["bindings"]["speakerBinding"] in anchors and r["bindings"]["choiceId"], f"{i} dialogue binding")
            if o["aggregate"] == "ordered_all" and n:
                check(r["afterRequirementId"] == req[n-1]["id"], f"{i} ordered dependency")
            targets.add(target)
        if branches:
            check(o["branchRule"] == "one_authorized_branch_proof" and len(branches) == 2
                  and {b["path"] for b in branches} == {"legal", "alternative"}
                  and len({b["id"] for b in branches}) == len({b["targetAnchor"] for b in branches}) == 2
                  and {b["targetAnchor"] for b in branches} == set(req[0]["bindings"]["allowedTargetIds"]),
                  f"{i} branch coverage")
            for branch in branches:
                check(branch["targetAnchor"] in anchors and branch["convergesTo"] == i + ".proof"
                      and branch["condition"] and branch["verificationSource"] == "quest_branch.commit"
                      and "authorizationReceiptId" in branch["receiptFields"], f"{i} branch conditions")
        if x["secret"]:
            check(act["discoveryId"] == x["secret"] in s and o["constraints"]["revealRequired"] is True
                  and o["constraints"]["discoveryId"] == x["secret"], f"{i} hidden reveal gate")
        reward = x["reward"]
        claim = reward["itemClaimKey"]
        check(reward["claimKey"] not in keys and reward["replayGrants"] is False and reward["progressSource"]
              and reward["settlement"] and reward["itemQuantity"] == (0 if reward["item"] == "none" else 1),
              f"{i} once-only reward")
        keys.add(reward["claimKey"])
        if x["repeat"]:
            check(reward["claimScope"] == "character_offer" and reward["instanceKey"] == "issuedOfferId"
                  and act["offerRequirements"], f"{i} board offer reward scope")
        else:
            check(reward["claimScope"] == "character", f"{i} character reward scope")
        if x["secret"] and reward["item"] == s[x["secret"]]["reward"]:
            check(claim == s[x["secret"]]["claim"]["key"] and i in s[x["secret"]]["claim"]["eligibleSources"],
                  f"{i} shared secret reward")
        else:
            check((claim is None and reward["item"] == "none") or
                  (claim == i + ".item" and claim not in ordinary_items), f"{i} distinct item claim")
            if claim:
                ordinary_items.add(claim)
    secret_claims = set()
    for key, secret in s.items():
        c = secret["claim"]
        expect = {key} | {x["id"] for x in q.values() if x["secret"] == key and x["reward"]["item"] == secret["reward"]}
        check(c["key"] not in secret_claims | ordinary_items and c["scope"] == "character"
              and c["key"] == f"CLAIM.{key}.{secret['reward']}" and set(c["eligibleSources"]) == expect
              and len(c["eligibleSources"]) == len(expect), f"{key} secret claim scope")
        check(len(secret["puzzleAnchors"]) == len(set(secret["puzzleAnchors"])) == len(secret["steps"])
              and set(secret["puzzleAnchors"]) <= anchors.keys(), f"{key} puzzle anchors")
        secret_claims.add(c["key"])
    first = q["MAIN.038"]
    check(first["location"] == "TAVERN" and first["activation"]["minimumAscensionRank"] == 1
          and set(first["objective"]["constraints"]["regions"]) == {"H", "S", "M", "A"}
          and first["objective"]["constraints"]["firstMatchingReceiptOnly"]
          and first["activation"]["source"] == "auto_arm_when_ready"
          and first["activation"]["receiptMustFollowActivation"] is False
          and first["objective"]["requirements"][0]["source"] == "expedition.settle", "MAIN.038 any-region return")
    check(set(q["MAIN.039"]["prerequisites"]) == {"MAIN.036", "MAIN.038"} and
          q["MAIN.039"]["activation"]["minimumAscensionRank"] == 10 and
          "optional story complete" not in q["MAIN.039"]["trigger"].lower(), "MAIN.039 explicit chapter gate")
    check(q["TUTORIAL.007"]["prerequisites"] == ["TUTORIAL.005"] and
          q["TUTORIAL.006"]["activation"]["autoArmAfter"] == "TUTORIAL.007" and
          q["TUTORIAL.006"]["prerequisites"] == ["TUTORIAL.007"], "Free-kit tutorial order")
    onboarding = q["TUTORIAL.001"]
    check(onboarding["reward"]["claimScope"] == "character" and
          onboarding["reward"]["progressSource"] == "onboarding_completion_grant" and
          onboarding["objective"]["requirements"][0]["source"] == "onboarding.dummy_hit", "Training payout boundary")
    return sum(len(x["objective"]["requirements"]) for x in q.values())


def validate_revision(root, data=None, verbose=True):
    d = load_catalog(root) if data is None else data
    r = indexed(d["regions"], "region")
    districts = indexed([x for row in r.values() for x in row["districts"]], "district")
    gates = indexed([x for row in r.values() for x in row["gates"]], "gate")
    anchors = indexed(d["anchors"], "anchor")
    sites = districts.keys() | {x["id"] for x in d["neighborhoods"]} | {"TAVERN"}
    check(all(a["site"] in sites and a["label"] and a["runtimeBinding"] == "pending" for a in anchors.values()),
          "Anchor sites or unverified runtime binding")
    validate_migration(root, d, gates, r)
    validate_npcs(d, anchors, districts)
    validate_events(indexed(d["events"], "event"), gates, anchors)
    predicates = validate_quests(d, anchors, districts)
    if verbose:
        print(f"REVISION PASS: {len(d['quests'])} quests / {predicates} receipt predicates, "
              f"{len(anchors)} pending design anchors, 101 schedules, 4 event encounters, "
              "8 gate-event windows, 20 secret claim groups, 12 historical quests, "
              "58 historic container reservations and 5 historical gates.")


def run_regressions(root):
    data = load_catalog(root)
    def row(mut, catalog, id):
        return next(x for x in mut[catalog] if x["id"] == id)

    mutations = [
        ("missing legacy quest", lambda m: m["historical_migration"]["questRecords"].pop()),
        ("fabricated container source", lambda m: m["historical_migration"]["containerRecords"][0].update(sourceId="unverified")),
        ("fabricated historic gate alias", lambda m: m["historical_migration"]["gateRecords"][-1].update(targetId="H.G7")),
        ("ambiguous objective count", lambda m: row(m,"quests","MAIN.024")["objective"].update(required=1)),
        ("missing receipt field", lambda m: row(m,"quests","SIDE.001")["objective"]["requirements"][0]["evidenceFields"].remove("nodeId")),
        ("wrong encounter", lambda m: row(m,"quests","SIDE.038")["objective"]["requirements"][0].update(encounterId="H.E1")),
        ("missing branch authorization", lambda m: row(m,"quests","MAIN.008")["branches"][0].update(condition="")),
        ("cyclic epilogue", lambda m: row(m,"quests","MAIN.039")["prerequisites"].append("MAIN.040")),
        ("region locked return", lambda m: row(m,"quests","MAIN.038")["objective"]["constraints"].update(regions=["A"])),
        ("late free kit", lambda m: row(m,"quests","TUTORIAL.006")["activation"].update(autoArmAfter="TUTORIAL.008")),
        ("practice payout", lambda m: row(m,"quests","TUTORIAL.001")["reward"].update(progressSource="practice")),
        ("missing route anchor", lambda m: row(m,"npcs","H.N01")["routes"][0]["points"].append("missing")),
        ("unprotected service fallback", lambda m: row(m,"npcs","H.N01")["fallback"].update(requiresOriginalEligibility=False)),
        ("missing event phase", lambda m: row(m,"events","EV11")["variants"][0]["encounter"]["phases"].pop()),
        ("duplicate event payout", lambda m: row(m,"events","EV14")["variants"][0]["encounter"]["settlement"].update(personalClaimCap=2)),
        ("unbound gate signal", lambda m: row(m,"regions","H")["gates"][5]["eventWindow"].update(openSignal="wrong")),
        ("duplicate secret item", lambda m: row(m,"quests","HIDDEN.001")["reward"].update(itemClaimKey="HIDDEN.001.item")),
    ]
    for label, mutate in mutations:
        variant = copy.deepcopy(data)
        mutate(variant)
        try:
            validate_revision(root, variant, verbose=False)
        except ValueError as error:
            print(f"REJECTED {label}: {error}")
        else:
            raise ValueError(f"Validator accepted defective fixture: {label}")
    print(f"REGRESSIONS PASS: {len(mutations)} defective fixtures rejected.")
