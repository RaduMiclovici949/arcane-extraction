"""Verify committed-source backups and compare branches without changing refs."""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile

ORIGIN = "https://github.com/RaduMiclovici949/arcane-extraction"


def git(*args, cwd=None):
    return subprocess.check_output(["git", *args], cwd=cwd, text=True).strip()


def refs():
    return {
        name: sha for name, sha in (line.split() for line in git(
            "for-each-ref", "--format=%(refname) %(objectname)", "refs/heads", "refs/tags"
        ).splitlines())
    }


def divergence():
    if git("remote", "get-url", "origin") != ORIGIN:
        raise ValueError("Remote differs from authorized destination")
    remote = {name: sha for sha, name in (line.split() for line in
              git("ls-remote", "--heads", "origin").splitlines())}
    local = {name: sha for name, sha in refs().items() if name.startswith("refs/heads/")}
    return [
        {"ref": name, "local": local.get(name), "remote": remote.get(name),
         "status": ("matching" if local.get(name) == remote.get(name) else
                    "remote_only" if name not in local else "local_only" if name not in remote else "differs")}
        for name in sorted(local.keys() | remote.keys())
    ]


def backup(bundle):
    bundle = bundle.resolve()
    before = refs()
    if bundle.exists():
        raise FileExistsError(bundle)
    git("bundle", "create", str(bundle), "--branches", "--tags")
    subprocess.run(["git", "bundle", "verify", str(bundle)], check=True, capture_output=True)
    actual = {name: sha for sha, name in
              (line.split() for line in git("bundle", "list-heads", str(bundle)).splitlines())}
    if actual != before:
        raise ValueError("Bundle differs from captured refs; retry after concurrent writes stop")
    with tempfile.TemporaryDirectory(prefix="arcane-restore-") as scratch:
        restored = Path(scratch) / "restored.git"
        git("clone", "--quiet", "--mirror", str(bundle), str(restored))
        git("fsck", "--full", "--strict", cwd=restored)
        mirror = dict(line.split() for line in git(
            "for-each-ref", "--format=%(refname) %(objectname)", "refs/heads", "refs/tags", cwd=restored
        ).splitlines())
        if mirror != before:
            raise ValueError("Restored refs differ from bundle")
    return {"bundle": str(bundle), "refsVerified": len(before), "restore": "passed",
            "workingFilesIncluded": False}


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    group = cli.add_mutually_exclusive_group(required=True)
    group.add_argument("--backup", type=Path, help="New destination for a verified full bundle")
    group.add_argument("--divergence", action="store_true")
    args = cli.parse_args()
    print(json.dumps(backup(args.backup) if args.backup else divergence(), indent=2, sort_keys=True))
