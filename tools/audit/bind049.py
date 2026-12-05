"""0.49 CH00: fold the per-chapter source bindings into the canonical Bible registers.

Inputs : docs/audits/0.49/ch00/WPxx_decisions.csv, WPxx_loops.csv (written at CH00, then
         updated by each chapter), docs/audits/0.49/ch00/WP00_WP07_decisions.csv.
Outputs: docs/audits/0.49/registers/requirements_traceability.csv and loop_register.csv
         (only the actual-source / status columns are rewritten; Bible text is kept).
Checks : every decision and loop id is bound exactly once; every cited repo path exists.

Usage: python -I -X utf8 tools/audit/bind049.py [--check]   (--check: exit 1 on drift or gaps)
"""

from __future__ import annotations

import csv
import glob
import io
import os
import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CH00 = ROOT / "docs/audits/0.49/ch00"
REG = ROOT / "docs/audits/0.49/registers"
DISPOSITIONS = {"SATISFIED", "PARTIAL", "MISSING", "PROTOTYPE", "FUTURE", "REJECTED", "BLOCKED", "PROCESS"}


def read(path: Path) -> tuple[list[str], list[dict[str, str]]]:
    with path.open(encoding="utf-8-sig", newline="") as f:
        r = csv.DictReader(f)
        return list(r.fieldnames or []), list(r)


def write(path: Path, header: list[str], rows: list[dict[str, str]]) -> str:
    buf = io.StringIO()
    w = csv.DictWriter(buf, fieldnames=header, lineterminator="\n")
    w.writeheader()
    w.writerows(rows)
    return "﻿" + buf.getvalue()


def path_ok(tok: str) -> bool:
    tok = tok.strip("`()")
    for c in (tok, f"src/{tok}", f"src/shared/{tok}", f"src/server/{tok}", f"src/client/{tok}"):
        if (ROOT / c).exists() or (ROOT / f"{c}.luau").exists():
            return True
    return bool(glob.glob(str(ROOT / "src/**" / (os.path.basename(tok) + "*")), recursive=True))


def bindings(kind: str) -> dict[str, dict[str, str]]:
    out: dict[str, dict[str, str]] = {}
    key = "id" if kind == "decisions" else "loop_id"
    for f in sorted(CH00.glob(f"WP*_{kind}.csv")):
        for row in read(f)[1]:
            rid = (row.get(key) or "").strip()
            if rid in out:
                raise SystemExit(f"{rid} bound twice ({f.name})")
            out[rid] = row
    return out


def main() -> int:
    problems: list[str] = []
    dec = bindings("decisions")
    loops = bindings("loops")
    for rid, row in list(dec.items()) + list(loops.items()):
        d = (row.get("disposition") or "").strip()
        if d not in DISPOSITIONS:
            problems.append(f"{rid}: disposition {d!r}")
        for tok in re.split(r"[\s;,]+", row.get("actual_source") or ""):
            if "/" in tok and not tok.startswith("http") and not path_ok(tok):
                problems.append(f"{rid}: missing path {tok}")

    th, trace = read(REG / "requirements_traceability.csv")
    for r in trace:
        b = dec.get(r["id"])
        if not b:
            problems.append(f"{r['id']}: no binding")
            continue
        r["implementation_status"] = f"CH00 {b['disposition']}"
        r["source_path"] = b["actual_source"]
        r["actual_ids"] = b["actual_ids"]
        r["evidence"] = b["evidence"]
        r["blocker"] = b["blocker"]
        r["baseline_candidate_evidence"] = b["deficiency_to_check"]
    lh, lreg = read(REG / "loop_register.csv")
    for r in lreg:
        b = loops.get(r["loop_id"])
        if not b:
            problems.append(f"{r['loop_id']}: no binding")
            continue
        r["actual_source"] = b["actual_source"]
        r["actual_stable_ids"] = b["actual_ids"]
        r["runtime_disposition"] = f"CH00 {b['disposition']}"
        r["evidence"] = b["evidence"]

    outputs = {
        REG / "requirements_traceability.csv": write(REG / "requirements_traceability.csv", th, trace),
        REG / "loop_register.csv": write(REG / "loop_register.csv", lh, lreg),
    }
    if "--check" in sys.argv:
        drift = [p.name for p, t in outputs.items() if p.read_text(encoding="utf-8") != t]
        for p in problems + [f"drift {d}" for d in drift]:
            print(p)
        print("clean" if not problems and not drift else "not clean")
        return 0 if not problems and not drift else 1
    for p, t in outputs.items():
        p.write_text(t, encoding="utf-8")
    c = Counter(b["disposition"] for b in dec.values())
    lc = Counter(b["disposition"] for b in loops.values())
    print(f"decisions {len(dec)}: " + ", ".join(f"{k} {v}" for k, v in sorted(c.items())))
    print(f"loops {len(loops)}: " + ", ".join(f"{k} {v}" for k, v in sorted(lc.items())))
    for p in problems:
        print("PROBLEM", p)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
