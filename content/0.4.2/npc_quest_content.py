"""Build the offline NPC and quest content package for runtime handoff."""

import argparse
import json
import re

from binding_inventory import indexed, read_catalog

DAY_MINUTES = 1440


def minute_of_day(clock):
    if not re.fullmatch(r"(?:[01][0-9]|2[0-3]):[0-5][0-9]", clock):
        raise ValueError(f"Invalid world time: {clock!r}")
    hour, minute = map(int, clock.split(":"))
    return hour * 60 + minute


def schedule_windows(npc, anchors):
    npc_id = npc["id"]
    routes = indexed(npc["routes"], f"{npc_id} route")
    for route_id, route in routes.items():
        if not route["points"] or any(point not in anchors for point in route["points"]):
            raise ValueError(f"{route_id}: unresolved route points")
    if any(route not in routes for route in npc["dangerRoutes"]):
        raise ValueError(f"{npc_id}: unresolved danger route")
    schedule = npc["schedule"]
    starts = [minute_of_day(clock) for clock, _, _ in schedule]
    if not starts or starts[0] != 0 or starts != sorted(set(starts)):
        raise ValueError(f"{npc_id}: schedule must run in order from midnight")
    windows = []
    for start, end, (_, activity, destination) in zip(starts, starts[1:] + [DAY_MINUTES], schedule):
        if destination in routes:
            destination_type = "route"
        elif destination in anchors:
            destination_type = "anchor"
        else:
            raise ValueError(f"{npc_id}: unresolved {activity} destination {destination}")
        windows.append({
            "fromMinute": start, "untilMinute": end, "activity": activity,
            "targetType": destination_type, "targetId": destination,
        })
    return windows


def prerequisite_order(quests):
    complete, active, order = set(), set(), []

    def visit(quest_id):
        if quest_id in complete:
            return
        if quest_id in active or quest_id not in quests:
            raise ValueError(f"Missing or circular prerequisite: {quest_id}")
        active.add(quest_id)
        for previous in quests[quest_id]["prerequisites"]:
            visit(previous)
        active.remove(quest_id)
        complete.add(quest_id)
        order.append(quest_id)

    for quest_id in quests:
        visit(quest_id)
    return order


def package():
    npcs = indexed(read_catalog("npcs"), "NPC")
    quests = indexed(read_catalog("quests"), "quest")
    anchors = indexed(read_catalog("anchors"), "anchor")
    providers = indexed(read_catalog("service_providers"), "provider")
    item_ids = indexed(read_catalog("items"), "item")
    offered = {npc_id: [] for npc_id in npcs}
    ordered_ids = prerequisite_order(quests)
    for quest_id in ordered_ids:
        quest = quests[quest_id]
        giver = quest["giver"]
        if giver not in npcs or quest["activation"]["completedQuestIds"] != quest["prerequisites"]:
            raise ValueError(f"{quest_id}: invalid giver or activation history")
        service = quest["service"]
        provider = providers.get(service["fallbackProviderId"])
        fallback = npcs[giver]["fallback"]
        allowed = {fallback["publicProviderId"], fallback["restrictedProviderId"]}
        if (service["primary"] != giver or not provider or provider["id"] not in allowed
                or provider["anchorId"] != service["fallback"]):
            raise ValueError(f"{quest_id}: provider does not belong to the giver")
        if quest["category"] in ("hand", "hidden") and provider["kind"] != "restricted":
            raise ValueError(f"{quest_id}: requires a restricted provider")
        if any(row["anchorId"] not in anchors for row in quest["objective"]["requirements"]):
            raise ValueError(f"{quest_id}: unresolved objective anchor")
        reward = quest["reward"]
        if reward["item"] != "none" and reward["item"] not in item_ids:
            raise ValueError(f"{quest_id}: unresolved reward item")
        if reward["replayGrants"]:
            raise ValueError(f"{quest_id}: replay cannot grant rewards")
        if quest["category"] == "contract" and reward.get("instanceKey") != "issuedOfferId":
            raise ValueError(f"{quest_id}: contract reward must scope to an issued offer")
        offered[giver].append(quest_id)

    npc_rows = []
    for npc_id, npc in npcs.items():
        for audience in ("public", "restricted"):
            provider = providers.get(npc["fallback"][audience + "ProviderId"])
            if (not provider or provider["kind"] != audience or provider["site"] != npc["work"]
                    or provider["anchorId"] != npc["fallback"][audience]):
                raise ValueError(f"{npc_id}: unresolved {audience} intake")
        if any(quest_id not in quests for quest_id in npc["dialogue"]["quests"]):
            raise ValueError(f"{npc_id}: unresolved quest dialogue")
        npc_rows.append({
            **npc,
            "scheduleWindows": schedule_windows(npc, anchors),
            "offeredQuestIds": offered[npc_id],
        })
    return {
        "sourceRevision": "0.4.2", "runtimeBindings": "pending",
        "npcs": npc_rows, "providers": list(providers.values()),
        "quests": [quests[quest_id] for quest_id in ordered_ids],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    content = package()
    if args.json:
        print(json.dumps(content, indent=2, sort_keys=True))
        return
    print(f"NPCs: {len(content['npcs'])}; schedule windows: "
          f"{sum(len(npc['scheduleWindows']) for npc in content['npcs'])}")
    print(f"Providers: {len(content['providers'])}; ordered quests/templates: {len(content['quests'])}")


if __name__ == "__main__":
    main()
