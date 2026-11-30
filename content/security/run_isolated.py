"""Run pinned defensive checks in a temporary committed snapshot."""
import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile

from snapshot_inventory import committed

HERE = Path(__file__).resolve().parent
PIN = "0e159069096897a9371bab94cabb95c634faa686"


def run(commit, lune, rojo, seed, steps):
    exact, sources = committed(commit)
    with tempfile.TemporaryDirectory(prefix="arcane-security-tests-") as scratch:
        root = Path(scratch).resolve()
        for name, blob in sources.items():
            path = (root / name).resolve()
            if not path.is_relative_to(root):
                raise ValueError("Invalid committed path")
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(blob)
        target = root / "content" / "security" / "check_invariants.luau"
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(HERE / target.name, target)
        subprocess.run([rojo, "sourcemap", "default.project.json", "-o", "sourcemap.json"], cwd=root, check=True)
        subprocess.run([lune, "run", "tests/run"], cwd=root, check=True)
        subprocess.run([lune, "run", str(target), str(seed) if seed is not None else "", str(steps)],
                       cwd=root, check=True)
        print(f"Verified snapshot {exact}; runtime Studio and DataStores were not used")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--commit", default=PIN)
    cli.add_argument("--lune", required=True)
    cli.add_argument("--rojo", required=True)
    cli.add_argument("--seed", type=int)
    cli.add_argument("--steps", type=int, default=128)
    args = cli.parse_args()
    run(args.commit, args.lune, args.rojo, args.seed, args.steps)
