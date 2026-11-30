"""Build eight local Studio places from approved authoring and isolated fixtures."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from binding_inventory import read_catalog
from placement_preview import placement

NAMES = {
    "H": "Hollowmere", "S": "Silverport", "M": "Moonspire", "A": "Astral Dominion",
    "H.HOME": "Willowbrook", "S.HOME": "Silvergrove", "M.HOME": "Mooncrest", "A.HOME": "Aetherhaven",
}


def hub_plan(hub):
    identity = hub["id"]
    rows = [a for a in read_catalog("anchors") if a["site"] == identity]
    anchors = {row["id"] for row in rows}
    actors = [{"id": npc["id"], "kind": "npc", "workAnchor": npc["routeAnchors"]["work"]}
              for npc in read_catalog("npcs") if npc["routeAnchors"]["work"] in anchors]
    markers = [
        {**row, "kind": row.get("kind", "anchor"), "position": [12 + i % 12 * 4, 1, -28 + i // 12 * 4]}
        for i, row in enumerate(rows + actors)
    ]
    return {
        "parts": [
            {"kind": "districtFootprint", "center": [0, -1, 0], "size": [180, 1, 120]},
            {"kind": "publicRoad", "center": [0, 0, 0], "size": [170, 1, 12]},
        ],
        "interiors": [
            {"districtId": identity, "label": label, "purpose": ", ".join(services),
             "floorCenter": [-56 + i * 36, 0.5, 24], "floorSize": [26, 1, 25]}
            for i, (label, services) in enumerate(hub["services"].items())
        ],
        "markers": markers,
        "map": [{"id": identity, "name": hub["name"], "grid": [0, 0]}],
    }


def sources():
    secrets = read_catalog("secrets")
    for region in read_catalog("regions"):
        data = placement(region, 160, 12)
        by_id = {row["id"]: row for row in data["markers"]}
        for secret in secrets:
            if secret["region"] == region["id"]:
                anchor = by_id[secret["puzzleAnchors"][0]]
                data["markers"].append({"id": secret["id"], "kind": "secret",
                                        "position": anchor["position"], "anchorId": anchor["id"]})
        data["map"] = [{k: d[k] for k in ("id", "name", "grid")} for d in region["districts"]]
        yield region["id"], data
    for hub in read_catalog("neighborhoods"):
        yield hub["id"], hub_plan(hub)


def build(output, lune, rojo):
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="aetheria-preview-") as temp:
        staging = Path(temp)
        for filename in ("world.luau", "client.client.luau", "asset_registry.luau"):
            shutil.copyfile(HERE / filename, staging / filename)
        shutil.copyfile(HERE.parent / "qol_views.luau", staging / "qol_views.luau")
        for identity, data in sources():
            data["id"], data["name"] = identity, NAMES[identity]
            payload = json.dumps(data, ensure_ascii=True)
            (staging / "world.json").write_text(payload, encoding="utf-8")
            (staging / "MapData.luau").write_text(
                "return game:GetService('HttpService'):JSONDecode([==[" + json.dumps(
                    {"name": data["name"], "districts": data["map"]}, ensure_ascii=True) + "]==])",
                encoding="utf-8",
            )
            subprocess.run([lune, "run", "world.luau"], cwd=staging, check=True)
            project = {
                "name": NAMES[identity], "tree": {"$className": "DataModel",
                    "Workspace": {"$className": "Workspace", "Preview": {"$path": "world.rbxmx"}},
                    "StarterPlayer": {"$className": "StarterPlayer", "StarterPlayerScripts": {
                        "$className": "StarterPlayerScripts",
                        "PreviewClient": {"$path": "client.client.luau",
                                          "MapData": {"$path": "MapData.luau"},
                                          "Views": {"$path": "qol_views.luau"}},
                    }},
                },
            }
            (staging / "preview.project.json").write_text(json.dumps(project), encoding="utf-8")
            subprocess.run([rojo, "build", "preview.project.json", "-o",
                            str(output / (NAMES[identity] + ".rbxlx"))], cwd=staging, check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--lune", default="lune")
    parser.add_argument("--rojo", default="rojo")
    args = parser.parse_args()
    build(args.output.resolve(), args.lune, args.rojo)
