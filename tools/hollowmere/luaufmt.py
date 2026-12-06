"""Format generated Luau with the pinned StyLua so generated config passes tools/check.ps1 (CI) unchanged.

StyLua is found via the STYLUA environment variable, then PATH, then the shared toolchain next to the worktrees
(`<repo>/../../shared-toolchain/stylua.exe`). Missing StyLua is an error: an unformatted config fails CI.
"""
from __future__ import annotations

import os
import shutil
import subprocess
from pathlib import Path


def stylua() -> str:
    for c in (os.environ.get("STYLUA"), shutil.which("stylua")):
        if c and Path(c).exists():
            return c
    repo = Path(__file__).resolve().parents[2]
    for c in (repo.parent.parent / "shared-toolchain" / "stylua.exe", repo.parent / "shared-toolchain" / "stylua.exe"):
        if c.exists():
            return str(c)
    raise SystemExit("stylua not found: set STYLUA or put it on PATH (generated Luau must be formatted for CI)")


def format_files(*paths) -> None:
    files = [str(p) for p in paths]
    if files:
        subprocess.run([stylua(), *files], check=True)
