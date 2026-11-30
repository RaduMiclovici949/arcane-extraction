"""WP1: validate Blender glTF exports against the 0.5 catalogue and recorded asset profiles."""
import argparse
from collections import Counter
import csv
import hashlib
import io
import json
import math
from pathlib import Path
import re
from zipfile import ZipFile

# Art Bible draft1 candidate caps, not release limits.
CAPS = {"small_prop": 1500, "large_prop": 6000, "building_module": 5000,
        "character": 18000, "boss": 30000}
STAGES = {"planned", "blockout", "sample accepted", "production", "imported", "reviewed", "accepted"}


def catalogue(archive):
    with ZipFile(archive) as source:
        prefix = "Arcane_Extraction_0.5_Visual/"
        bible = source.read(prefix + "ART_BIBLE.md").decode("utf-8-sig")
        if not all(str(cap) in bible for cap in CAPS.values()):
            raise ValueError("Art Bible caps changed; review the candidate profile")
        rows = list(csv.DictReader(io.StringIO(
            source.read(prefix + "MASTER_ASSET_CATALOGUE.csv").decode("utf-8-sig"))))
    result = {row["asset_id"]: row for row in rows}
    if len(result) != len(rows):
        raise ValueError("Duplicate catalogue visual ID")
    return result


def source_path(root, name):
    path = (root / name).resolve()
    if not path.is_relative_to(root) or not path.is_file():
        raise ValueError(f"Missing or out-of-root asset: {name}")
    return path


def validate(catalog, manifest, root):
    root = root.resolve()
    issues, metrics, claims, digests, mapped = [], [], {}, {}, set()

    def issue(asset, message, level="error"):
        issues.append({"id": asset, "level": level, "message": message})

    for row in manifest:
        asset = row["id"]
        if asset not in catalog or asset in claims or not re.fullmatch(r"[A-Za-z0-9_.-]+", asset):
            issue(asset, "Unknown, duplicate or invalid visual ID")
            continue
        stage = row.get("status", "planned")
        claims[asset] = stage
        if stage not in STAGES:
            issue(asset, "Invalid production state")
        if stage in {"sample accepted", "imported", "reviewed", "accepted"} and not row.get("reviewEvidence"):
            issue(asset, "Missing checkpoint evidence")
        placeholder = row.get("placeholderId")
        if placeholder:
            if placeholder in mapped:
                issue(asset, "Duplicate placeholder replacement")
            mapped.add(placeholder)
            if not row.get("anchorId") or not row.get("rollbackRef"):
                issue(asset, "Replacement needs preserved anchor and rollback reference")
        if stage == "planned" and not row.get("model"):
            continue
        try:
            model_path = source_path(root, row["model"])
            if model_path.suffix.lower() != ".gltf":
                raise ValueError("Use Blender glTF Separate format (.gltf)")
            if not re.fullmatch(r"AE_[A-Za-z0-9_-]+_v[0-9]{3}", model_path.stem):
                issue(asset, "Filename does not match the Art Bible versioned naming convention")
            model = json.loads(model_path.read_text(encoding="utf-8"))
            if model["asset"]["version"] != "2.0":
                raise ValueError("Expected glTF 2.0")
            hashes = [model_path.read_bytes()]
            for buffer in model.get("buffers", []):
                blob = source_path(model_path.parent, buffer["uri"]).read_bytes()
                if len(blob) != buffer["byteLength"]:
                    issue(asset, "Buffer byte length differs from declaration")
                hashes.append(blob)
            fingerprint = hashlib.sha256(b"".join(hashlib.sha256(blob).digest() for blob in hashes)).hexdigest()
            if fingerprint in digests and row.get("reuseOf") != digests[fingerprint]:
                issue(asset, f"Duplicate export of {digests[fingerprint]} without reuse record")
            digests.setdefault(fingerprint, asset)
            nodes = model.get("nodes", [])
            names = {node.get("name") for node in nodes}
            triangles = 0
            cap = CAPS.get(row.get("budgetProfile"))
            if cap is None and row.get("geometryRequired", True):
                issue(asset, "No Art Bible budget profile selected", "pending")
            meshes = model.get("meshes", [])
            access = model.get("accessors", [])
            used_materials = model.get("materials", [])
            for mesh in meshes:
                count = 0
                for primitive in mesh["primitives"]:
                    if primitive.get("mode", 4) != 4:
                        issue(asset, "Visible geometry must export as triangles")
                        continue
                    index = primitive.get("indices", primitive["attributes"]["POSITION"])
                    vertices = access[index]["count"]
                    if vertices <= 0 or vertices % 3:
                        issue(asset, "Invalid triangle index count")
                    count += vertices // 3
                    if "material" in primitive and not 0 <= primitive["material"] < len(used_materials):
                        issue(asset, "Invalid material reference")
                triangles += count
                if cap and count > cap:
                    issue(asset, f"Visible mesh exceeds candidate cap ({count}>{cap})")
            if not meshes and row.get("geometryRequired", True):
                issue(asset, "Geometry required by profile")
            for image in model.get("images", []):
                texture = source_path(model_path.parent, image["uri"])
                blob = texture.read_bytes()
                if blob[:8] != bytes.fromhex("89504e470d0a1a0a") or blob[12:16] != b"IHDR":
                    issue(asset, "Texture dimensions not verified; supply exported PNG", "pending")
                    continue
                width, height = (int.from_bytes(blob[i:i+4], "big") for i in (16, 20))
                if not min(width, height) or max(width, height) > row.get("maxTexture", 1024):
                    issue(asset, f"Texture outside recorded candidate profile: {width}x{height}")
            for node in nodes:
                if "mesh" in node and (node.get("scale", [1, 1, 1]) != [1, 1, 1]
                        or node.get("rotation", [0, 0, 0, 1]) != [0, 0, 0, 1] or "matrix" in node):
                    issue(asset, "Mesh has unapplied export scale/orientation")
            expected = row.get("dimensionsMeters")
            measured = row.get("measuredDimensionsMeters")
            if expected:
                if not measured or len(expected) != 3 or len(measured) != 3 or any(
                    not math.isclose(got, want, abs_tol=row.get("toleranceMeters", 0))
                    for got, want in zip(measured, expected)
                ):
                    issue(asset, "Units/bounds differ from recorded sample")
            else:
                issue(asset, "No accepted dimension reference recorded", "pending")
            basis = row.get("basis")
            if basis and basis != row.get("measuredBasis"):
                issue(asset, "Orientation differs from recorded sample")
            elif not basis:
                issue(asset, "Orientation reference pending", "pending")
            required = row.get("attachments", []) + row.get("rigJoints", [])
            for name in required + [row[k] for k in ("pivotNode", "collisionNode") if row.get(k)]:
                if name not in names:
                    issue(asset, f"Missing required node {name}")
            if row.get("rigJoints"):
                joint_ids = {index for skin in model.get("skins", []) for index in skin["joints"]}
                if not set(row["rigJoints"]) <= {nodes[index].get("name") for index in joint_ids}:
                    issue(asset, "Recorded rig joints not present in skin")
            if row.get("collisionNode") in names and row.get("collisionNode"):
                collider = next((node for node in nodes if node.get("name") == row["collisionNode"]), {})
                if "mesh" not in collider:
                    issue(asset, "Collision marker does not reference geometry")
            if not row.get("license"):
                issue(asset, "Missing license/provenance")
            metrics.append({"id": asset, "triangles": triangles, "meshes": len(meshes), "fingerprint": fingerprint})
        except (KeyError, TypeError, ValueError, IndexError, OSError) as exc:
            issue(asset, str(exc))
    return {"catalogueEntries": len(catalog), "statusCounts": dict(Counter(claims.values())),
            "untracked": sorted(set(catalog) - claims.keys()), "metrics": metrics, "findings": issues,
            "runtimeCollisionAndRigFit": "not_run"}


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("visual_archive", type=Path)
    cli.add_argument("manifest", type=Path)
    args = cli.parse_args()
    report = validate(catalogue(args.visual_archive), json.loads(args.manifest.read_text(encoding="utf-8-sig")),
                      args.manifest.resolve().parent)
    print(json.dumps(report, indent=2, sort_keys=True))
    raise SystemExit(any(row["level"] == "error" for row in report["findings"]))
