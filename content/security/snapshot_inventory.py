"""Inventory committed endpoint declarations and report credential-shaped matches by location only."""
import argparse
import io
import json
import re
import subprocess
import tarfile

PATTERNS = {
    "private-key-header": re.compile(rb"-----BEGIN (?:[A-Z0-9 ]+ )?PRIVATE KEY-----"),
    "github-token-shape": re.compile(rb"\b(?:gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{40,})\b"),
    "aws-access-id-shape": re.compile(rb"\b(?:AKIA|ASIA)[A-Z0-9]{16}\b"),
    "credential-bearing-url": re.compile(rb"https?://[^\s:/]{1,64}:[^\s/@]{8,}@"),
}
DECLARATION = re.compile(r'^\s*"((?:Request)[A-Za-z]+)",')
REMOTE_ALIAS = re.compile(r'local (\w+)\s*=\s*Net\.get\("(Request\w+)"\)')
HANDLER = re.compile(r'(?:Net\.get\("(Request\w+)"\)|(\w+))\.OnServer(Event|Invoke)')


def committed(commit):
    exact = subprocess.check_output(["git", "rev-parse", f"{commit}^{{commit}}"], text=True).strip()
    data = subprocess.check_output(["git", "archive", exact])
    with tarfile.open(fileobj=io.BytesIO(data)) as archive:
        return exact, {entry.name: archive.extractfile(entry).read() for entry in archive if entry.isfile()}


def inventory(commit):
    exact, files = committed(commit)
    credentials = []
    for path, contents in files.items():
        if bytes([0]) in contents:
            continue
        for line, body in enumerate(contents.splitlines(), 1):
            for category, pattern in PATTERNS.items():
                if pattern.search(body):
                    credentials.append({"path": path, "line": line, "pattern": category})
    declarations = {}
    for line, body in enumerate(files["src/shared/Net.luau"].decode().splitlines(), 1):
        match = DECLARATION.match(body)
        if match:
            declarations[match[1]] = {
                "declarationLine": line, "declaredInput": body.partition("--")[2].strip(), "bindings": [],
            }
    functions = []
    for path, contents in files.items():
        if not path.startswith("src/server/") or not path.endswith(".luau"):
            continue
        text = contents.decode()
        aliases = dict(REMOTE_ALIAS.findall(text))
        rate_hints = [
            {"line": number, "seconds": float(match[1])} for number, candidate in enumerate(text.splitlines(), 1)
            if (match := re.search(r"RateLimit\.new\(([0-9]+(?:\.[0-9]+)?)\)", candidate))
        ]
        for line, body in enumerate(text.splitlines(), 1):
            for direct, alias, kind in HANDLER.findall(body):
                name = direct or aliases.get(alias, alias)
                binding = {"path": path, "line": line, "kind": kind,
                           "moduleRateLimitHints": rate_hints,
                           "reviewStatus": "source locator only"}
                if kind == "Invoke":
                    functions.append(binding)
                if name in declarations:
                    declarations[name]["bindings"].append(binding)
    pins = dict(line.split("=", 1) for line in files.get("tools/pins.txt", b"").decode().splitlines()
                if "=" in line and not line.startswith("#"))
    pin_issues = [
        key for key in ("LUAU_DEFS_SHA256", "ROKIT_INSTALL_SHA256")
        if not re.fullmatch(r"[0-9a-fA-F]{64}", pins.get(key, ""))
    ]
    return {"pinIssues": pin_issues, "sourceCommit": exact, "requests": declarations, "serverInvokeBindings": functions,
            "credentialCandidates": credentials,
            "scanScope": "tracked text in this commit; no historical/private config coverage"}


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("commit")
    cli.add_argument("--check", action="store_true", help="Fail on unbound requests, credential patterns or missing pins")
    args = cli.parse_args()
    result = inventory(args.commit)
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.check:
        raise SystemExit(bool(result["credentialCandidates"] or result["pinIssues"]
                              or any(not row["bindings"] for row in result["requests"].values())))
