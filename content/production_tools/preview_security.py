"""WP6: check that preview source is excluded from the game's default project."""
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]
PREVIEW = ROOT / "content" / "0.4.2" / "studio_preview"
FORBIDDEN = (
    "DataStoreService", "MemoryStoreService", "MessagingService", "MarketplaceService",
    "TeleportService", "FireServer", "InvokeServer", "OnServerEvent", "OnServerInvoke",
    "RemoteEvent", "RemoteFunction", "GetAsync", "PostAsync", "RequestAsync", "loadstring",
)


def project_paths(tree):
    if isinstance(tree, dict):
        for key, value in tree.items():
            if key == "$path":
                yield value
            else:
                yield from project_paths(value)


def verify(root=ROOT):
    project = json.loads((root / "default.project.json").read_text(encoding="utf-8"))
    preview = (root / PREVIEW.relative_to(ROOT)).resolve()
    drivers = [preview / "client.client.luau", preview.parent / "qol_views.luau"]
    for path in project_paths(project):
        mapped = (root / path).resolve()
        if any(source.is_relative_to(mapped) for source in drivers):
            raise ValueError(f"Preview driver can enter the production Rojo tree: {path}")
    client = drivers[0].read_text(encoding="utf-8")
    code = chr(10).join(line for line in client.splitlines() if not line.lstrip().startswith("--"))
    if not re.match(r'^\s*local RunService = game:GetService\("RunService"\)\s+'
                    r'if not RunService:IsStudio\(\) then\s+return\s+end', code):
        raise ValueError("Preview must exit before doing any work outside Studio")
    for path in drivers:
        source = path.read_text(encoding="utf-8")
        for name in FORBIDDEN:
            if re.search(rf"\b{re.escape(name)}\b", source):
                raise ValueError(f"Unexpected runtime capability {name} in {path.name}")
    return {"sourceChecks": "passed", "serializedChecks": "run studio_preview/verify.luau on local place files",
            "futureDebugAuthorization": "pending; Studio-only server gate, explicit permissions, isolated stores, owner APIs",
            "liveRuntime": "not_run"}


if __name__ == "__main__":
    print(json.dumps(verify(), indent=2, sort_keys=True))
