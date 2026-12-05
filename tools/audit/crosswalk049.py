"""0.49 CH00 (G02): the 212 0.46 remediation items, crosswalked to 0.49 loops and chapters.

Source of truth: docs/audits/0.46/requirements.json (rows whose auditStatus is a gap verdict).
Loop/decision links come from docs/audits/0.49/registers/loop_register.csv (the 0.49 Bible copy).
Regression column: the Lune spec(s) the closure evidence names, checked to still exist in tests/.

Usage: python -I -X utf8 tools/audit/crosswalk049.py [--check]
Writes docs/audits/0.49/REMEDIATION_212.csv; --check exits 1 if the file would change.
"""

from __future__ import annotations

import csv
import io
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REQ = ROOT / "docs/audits/0.46/requirements.json"
LOOPS = ROOT / "docs/audits/0.49/registers/loop_register.csv"
OUT = ROOT / "docs/audits/0.49/REMEDIATION_212.csv"
GAP = {"PARTIAL", "MISSING", "DISCONNECTED", "INCORRECT"}
ACCEPTED = "v0.46 (b7544cb), carried through v0.47 and v0.48 (bacf326)"

# 0.46 requirement area -> 0.49 loops (Bible loop_register). Cross-cutting areas have no loop.
AREA_LOOPS = {
    "expedition": ["L01", "L02", "L08"], "extraction": ["L05"], "loot": ["L03"], "containers": ["L03"],
    "inventory": ["L04"], "death": ["L07"], "downed": ["L17"], "crime": ["L18", "L20"],
    "arrest": ["L62"], "watch": ["L21", "L70"], "travel": ["L02", "L08"], "consumables": ["L01"],
    "squad": ["L16"], "combat": ["L09", "L10"], "spells": ["L09"], "status": ["L10"],
    "bosses": ["L12"], "encounters": ["L10"], "duels": ["L15"], "brooms": ["L14"],
    "equipment": ["L56"], "mastery": ["L54"], "housing": ["L47"], "property": ["L49"],
    "facilities": ["L40"], "storage": ["L63"], "crafting": ["L36"], "research": ["L39"],
    "merchant": ["L41"], "economy": ["L41"], "market": ["L46"], "trade": ["L45"],
    "collections": ["L51"], "exploration": ["L25"], "secrets": ["L26"], "quests": ["L30"],
    "world": ["L29"], "npcs": ["L30"], "achievements": ["L58"], "reputation": ["L69"],
    "path": ["L53"], "lineage": ["L52"], "identity": ["L52"], "ascension": ["L57"],
    "progression": ["L55"], "social": ["L60"], "onboarding": ["L71"], "tutorial": ["L71"],
}
AREA_CHAPTER = {"ui": "CH07", "performance": "CH07", "other": "CH07", "monetization": "CH04"}
LOOP_CHAPTER = {}
for ch, ids in {
    "CH01": "L01 L02 L03 L04 L05 L06 L07 L08 L14 L16 L17 L18 L19 L20 L21 L22 L23 L24 L61 L62 L64 L70",
    "CH02": "L09 L10 L11 L12 L13 L15 L54 L56",
    "CH03": "L33 L34 L35 L36 L37 L38 L39 L40 L47 L48 L49 L63",
    "CH04": "L41 L42 L43 L44 L45 L46 L65 L72",
    "CH05": "L25 L26 L27 L28 L29 L30 L31 L32 L50 L51 L68",
    "CH06": "L52 L53 L55 L57 L58 L59 L60 L66 L67 L69 L71",
}.items():
    for lid in ids.split():
        LOOP_CHAPTER[lid] = ch

SPEC = re.compile(r"\b([A-Z][A-Za-z]+0(?:3|4|45|46|47[A-H]?|48)[A-Za-z]*)\b")


def main() -> int:
    reqs = json.loads(REQ.read_text(encoding="utf-8"))["requirements"]
    loop_dec = {
        r["loop_id"]: r["related_decisions"].split()
        for r in csv.DictReader(LOOPS.open(encoding="utf-8-sig"))
    }
    specs = {p.name.removesuffix(".spec.luau") for p in (ROOT / "tests").glob("*.spec.luau")}
    sources = {p.name.split(".")[0] for p in (ROOT / "src").rglob("*.luau")}
    rows = []
    for r in reqs:
        if r.get("auditStatus") not in GAP:
            continue
        loops = AREA_LOOPS.get(r["area"], [])
        chapter = LOOP_CHAPTER[loops[0]] if loops else AREA_CHAPTER.get(r["area"], "CH07")
        decisions = sorted({d for lid in loops for d in loop_dec.get(lid, [])}, key=lambda d: (d[:2], int(re.sub(r"\D", "", d) or 0)))
        ev = r.get("evidence") or ""
        named = sorted(set(SPEC.findall(ev)))
        present = [n for n in named if n in specs]
        missing = [n for n in named if n not in specs and n not in sources]
        if present:
            regression = " ".join(f"tests/{n}.spec.luau" for n in present)
            status = "Closed 0.46; regression spec in suite"
        elif r["status"] == "VERIFIED_RUNTIME":
            regression = "docs/audits/0.46/runtime (Studio record)"
            status = "Closed 0.46; runtime evidence, no named spec"
        else:
            regression = ""
            status = f"Closed 0.46 ({r['status']}); no named spec"
        if missing:
            status += f"; evidence names absent spec(s): {' '.join(missing)}"
        rows.append({
            "remediation_id": r["id"],
            "source_path": "docs/audits/0.46/requirements.json",
            "description": f"[{r['auditStatus']}] {r['text']}",
            "accepted_fix_commit": ACCEPTED,
            "test_evidence": f"{r['status']}: {ev}",
            "related_E_ids": " ".join(decisions),
            "related_L_ids": " ".join(loops),
            "affected_chapter": chapter,
            "regression_test": regression,
            "status": status,
        })
    buf = io.StringIO()
    w = csv.DictWriter(buf, fieldnames=list(rows[0].keys()), lineterminator="\n")
    w.writeheader()
    w.writerows(rows)
    text = buf.getvalue()
    if "--check" in sys.argv:
        same = OUT.exists() and OUT.read_text(encoding="utf-8") == text
        print("clean" if same else "drift")
        return 0 if same else 1
    OUT.write_text(text, encoding="utf-8")
    by = {}
    for row in rows:
        by[row["status"].split(";")[1].strip() if ";" in row["status"] else row["status"]] = by.get(row["status"].split(";")[1].strip() if ";" in row["status"] else row["status"], 0) + 1
    print(f"{len(rows)} rows -> {OUT.relative_to(ROOT)}")
    for k, v in sorted(by.items()):
        print(f"  {v:4d}  {k}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
