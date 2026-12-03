"""Applies the per-WP status files (docs/audits/0.46/status/WPxx.json:
{ "<requirement id>": ["STATUS", "evidence"] }) to requirements.json.
Fails on an unknown id or status, or a row owned by another WP.
WP16.json (remediation) is applied last and may update any WP's row; such
rows get "resolvedIn": "WP16", keep their original "wp" and record the
owning WP's verdict as "auditStatus".
Run: python -X utf8 tools/audit/apply_status.py"""
import json, glob, os, sys

ROOT = "docs/audits/0.46"
VOCAB = {"VERIFIED_RUNTIME", "VERIFIED_AUTOMATED", "VERIFIED_STATIC", "IMPLEMENTED_UNVERIFIED",
         "PARTIAL", "MISSING", "DISCONNECTED", "INCORRECT", "INTENTIONALLY_GATED",
         "DEFERRED_APPROVED", "BLOCKED_EXTERNAL", "BLOCKED_SOURCE", "NOT_APPLICABLE"}
path = os.path.join(ROOT, "requirements.json")
doc = json.load(open(path, encoding="utf-8"))
rows = {r["id"]: r for r in doc["requirements"]}
bad = []
for file in sorted(glob.glob(os.path.join(ROOT, "status", "WP*.json"))):
    wp = os.path.basename(file)[:-5]
    for rid, (status, evidence) in json.load(open(file, encoding="utf-8")).items():
        row = rows.get(rid)
        if row is None or status not in VOCAB or (row["wp"] != wp and wp != "WP16"):
            bad.append(f"{wp}: {rid} {status} (row wp {row and row['wp']})")
            continue
        if wp == "WP16":
            # the owning WP's audit verdict (applied earlier in this run)
            row["auditStatus"] = row.get("status")
        row["status"] = status
        row["evidence"] = evidence
        if wp == "WP16" and row["wp"] != "WP16":
            row["resolvedIn"] = "WP16"
if bad:
    sys.exit("\n".join(bad))
with open(path, "w", encoding="utf-8", newline="\n") as out:
    json.dump(doc, out, indent=1, ensure_ascii=False)
    out.write("\n")
from collections import Counter
print(Counter(r["status"] for r in doc["requirements"]))
