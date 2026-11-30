"""Run production probes in a temporary archive of a named verified Git commit."""
import argparse
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
CHECKPOINT = "0e159069096897a9371bab94cabb95c634faa686"


def run(commit, lune, rojo, report):
    with tempfile.TemporaryDirectory(prefix="arcane-snapshot-") as scratch:
        snapshot = Path(scratch)
        archive = snapshot / "source.tar"
        exact = subprocess.check_output(["git", "rev-parse", f"{commit}^{{commit}}"], cwd=ROOT, text=True).strip()
        subprocess.run(["git", "archive", "-o", str(archive), exact], cwd=ROOT, check=True)
        # Only accept paths inside the snapshot and ordinary committed files.
        with tarfile.open(archive) as source:
            for member in source:
                if (not (snapshot / member.name).resolve().is_relative_to(snapshot)
                        or not (member.isdir() or member.isfile())):
                    raise ValueError(f"Unsafe archive path: {member.name}")
                source.extract(member, snapshot)
        dest = snapshot / "content" / "production_tools"
        dest.mkdir(parents=True, exist_ok=True)
        for name in ("combat.luau", "gameplay_checks.luau"):
            shutil.copyfile(HERE / name, dest / name)
        subprocess.run([rojo, "sourcemap", "default.project.json", "-o", "sourcemap.json"],
                       cwd=snapshot, check=True)
        subprocess.run([lune, "run", str(dest / "gameplay_checks.luau")], cwd=snapshot, check=True)
        data = subprocess.check_output([lune, "run", str(dest / "combat.luau")], cwd=snapshot)
        import json
        result = json.loads(data)
        result["sourceCommit"] = exact
        report.parent.mkdir(parents=True, exist_ok=True)
        report.write_text(json.dumps(result, indent=2, sort_keys=True), encoding="utf-8")
        print(f"{result['rows']} combat cases; report {report}")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("report", type=Path)
    cli.add_argument("--commit", default=CHECKPOINT)
    cli.add_argument("--lune", default="lune")
    cli.add_argument("--rojo", default="rojo")
    args = cli.parse_args()
    run(args.commit, args.lune, args.rojo, args.report)
