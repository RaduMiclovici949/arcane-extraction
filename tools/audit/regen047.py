"""0.47 E closure OB-E-23: re-run every 0.47 generator end to end and report drift.

    python -I tools/audit/regen047.py --bible <bible root> --toolchain <folder with lune / stylua> [--repo .]

The committed config and audit docs must be exactly what the generators
produce: nothing generated is ever hand-patched (fix the generator instead).
This script snapshots every tracked file, then runs, in order:

  rojo sourcemap                     (needed by the Lune dumps)
  items047.py gen                    Items/Catalog047, Special047, SpecialLoot047, ...
  bosses047.py / events047.py / wildlife047.py / enemies047.py /
  quests047.py / npcs047.py / deep047.py
  lune explore047 -> explore047.py   Exploration047 + its Strings block (obstacle dump)
  items047.py gen                    again: clears sourcePending of live pool items
  sites047_reconcile.py              E/SITES.md reconciliation block
  lune sockets047 -> sockets047.py   B/SOCKETS.csv, POOLS.csv, ACQUISITION.csv, SOCKETS.md
  lune items047 -> items047.py audit C/ITEMS.csv + ITEMS.md
  e047_catalogue.py (+ lune)         E/CATALOGUE_AUDIT.md + tests/fixtures/Catalogue047E.json
                                     (FA-0.47-03 full catalogue audit; fails on an unregistered finding)
  f047_catalogue.py (+ lune)         F/CATALOGUE_AUDIT.md + tests/fixtures/Catalogue047F.json
                                     (FA-0.47-03 Chapter F catalogue audit; reads runtime/F-BENCH-*)

  collections047.py / mastery047.py / identity047.py   the Chapter G generated configs
  g047_catalogue.py (+ lune)         G/CATALOGUE_AUDIT.md + tests/fixtures/Catalogue047G.json
                                     (FA-0.47-03 Chapter G catalogue audit; reads runtime/G-BENCH-*;
                                     runs after the G generators it audits)

  h047_acceptance.py (+ lune)        H/ACCEPTANCE.md + tests/fixtures/Acceptance047H.json
                                     (H05 crosswalk of the 484 SP / crafting acceptance tests; after
                                     the catalogue steps: it reads Catalogue047F.json and runtime/*-BENCH-*)
  lune h047 bosses                   H/BOSS_RECONCILIATION.md (OB-H-02; fails on a finding)
  defaults047.py                     H/DEFAULTS_AUDIT.md (OB-H-01: every [DEFAULT] by chapter and kind)
  stylua src tests

and lists every file whose content changed (line endings ignored: the CSV
writers emit CRLF on Windows). Exit 0 = clean (the committed state is
reproducible), 1 = drift (inspect with git diff), 2 = a generator failed.
Scratch dumps go to a temporary folder, never into the repo.
evidence047.py (Chapter A gate bundle) is not re-run: it stamps a build hash.
The bible archive is untrusted data: the generators read it as JSON/CSV only.
"""
import argparse
import hashlib
import subprocess
import sys
import tempfile
from pathlib import Path


def tracked(repo):
    out = subprocess.run(['git', 'ls-files', '-z'], cwd=repo, check=True, capture_output=True).stdout
    return [p for p in out.decode('utf-8').split('\0') if p]


def digest(path):
    try:
        data = path.read_bytes()
    except FileNotFoundError:
        return None
    return hashlib.sha256(data.replace(b'\r\n', b'\n')).hexdigest()


def snapshot(repo):
    return {p: digest(repo / p) for p in tracked(repo)}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--bible', required=True)
    ap.add_argument('--toolchain', required=True, help='folder with lune(.exe) and stylua(.exe)')
    ap.add_argument('--repo', default='.')
    args = ap.parse_args()
    repo = Path(args.repo).resolve()
    tc = Path(args.toolchain)
    exe = '.exe' if sys.platform == 'win32' else ''
    lune, stylua = str(tc / f'lune{exe}'), str(tc / f'stylua{exe}')
    py = [sys.executable, '-I', '-X', 'utf8']
    audit = 'tools/audit/'
    before = snapshot(repo)

    with tempfile.TemporaryDirectory() as scratch:
        obstacles, sockets, items = (str(Path(scratch) / n) for n in ('obstacles.json', 'runtime.json', 'items.json'))
        steps = [
            ['rojo', 'sourcemap', 'default.project.json', '-o', 'sourcemap.json'],
            py + [audit + 'items047.py', 'gen', '--bible', args.bible, '--repo', '.'],
            py + [audit + 'bosses047.py', '--bible', args.bible, '--repo', '.'],
            py + [audit + 'events047.py', '--bible', args.bible, '--repo', '.'],
            py + [audit + 'wildlife047.py', '--bible', args.bible, '--repo', '.'],
            py + [audit + 'enemies047.py', args.bible, '.'],
            py + [audit + 'quests047.py', args.bible, '.'],
            py + [audit + 'npcs047.py', args.bible, '.'],
            py + [audit + 'deep047.py', args.bible, '.'],
            [lune, 'run', audit + 'explore047', obstacles],
            py + [audit + 'explore047.py', '--bible', args.bible, '--obstacles', obstacles, '--repo', '.'],
            py + [audit + 'items047.py', 'gen', '--bible', args.bible, '--repo', '.'],
            py + [audit + 'sites047_reconcile.py', '--bible', args.bible, '--repo', '.'],
            ['rojo', 'sourcemap', 'default.project.json', '-o', 'sourcemap.json'],
            [lune, 'run', audit + 'sockets047', sockets],
            py + [audit + 'sockets047.py', '--bible', args.bible, '--runtime', sockets, '--repo', '.'],
            [lune, 'run', audit + 'items047', items],
            py + [audit + 'items047.py', 'audit', '--bible', args.bible, '--runtime', items, '--repo', '.'],
            py + [audit + 'e047_catalogue.py', '--bible', args.bible, '--lune', lune, '--repo', '.'],
            py + [audit + 'f047_catalogue.py', '--bible', args.bible, '--lune', lune, '--repo', '.'],
            py + [audit + 'collections047.py', '--bible', args.bible, '--repo', '.'],
            py + [audit + 'mastery047.py', '--bible', args.bible, '--repo', '.'],
            py + [audit + 'identity047.py', '--bible', args.bible, '--repo', '.'],

            py + [audit + 'g047_catalogue.py', '--bible', args.bible, '--lune', lune, '--repo', '.'],

            py + [audit + 'h047_acceptance.py', '--bible', args.bible, '--lune', lune, '--repo', '.'],
            ['rojo', 'sourcemap', 'default.project.json', '-o', 'sourcemap.json'],
            [lune, 'run', audit + 'h047', 'bosses'],
            py + [audit + 'defaults047.py', '--repo', '.'],
            [stylua, 'src', 'tests'],
        ]
        for step in steps:
            name = ' '.join(Path(s).name if i == 0 else s for i, s in enumerate(step[:3]))
            result = subprocess.run(step, cwd=repo, capture_output=True, text=True, encoding='utf-8',
                                    errors='replace')
            if result.returncode != 0:
                print(f'FAILED: {name}\n{result.stdout[-2000:]}{result.stderr[-2000:]}')
                return 2
            print(f'ok  {name}')

    after = snapshot(repo)
    drift = sorted(p for p in after if after[p] != before.get(p))
    if drift:
        print(f'\nDRIFT in {len(drift)} file(s) (the committed state is not what the generators produce):')
        for p in drift:
            print(f'  {p}')
        return 1
    print('\nclean: every 0.47 generator reproduces the committed files')
    return 0


if __name__ == '__main__':
    sys.exit(main())
