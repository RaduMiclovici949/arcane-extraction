"""0.47 Chapter G (lane G-identity, G01): reconcile the 49 lineages and the 12
Paths with the bible candidates, and generate their lore and art cues.

    python -I tools/audit/identity047.py --bible <bible root> [--repo .]

Reads the bible chapter G candidate data as JSON only (untrusted data):
  * Lineages.json (49)  -> name, family, rarity, numeric attributes, lore, art cue
  * Paths.json (12)     -> primary / secondary attributes, lore, use notes
and compares every numeric attribute with the canonical runtime configs
(src/shared/Config/Lineages.luau, Paths.luau). The runtime ids and values are
kept: a mismatch stops the generator instead of silently changing a number.

Writes:
  * src/shared/Config/IdentityLore047.luau (text only: lore, art cue, the
    bible family label); run StyLua on src afterwards;
  * docs/audits/0.47/G/IDENTITY_RECONCILIATION.csv (one row per bible record).
"""
import argparse
import csv
import json
import re
from pathlib import Path

G_DATA = 'Chapters/0.47G_Collections_Mastery_and_Long_Term_Progression/Data'
ID_RE = re.compile(r'^[A-Za-z][A-Za-z ]*$')

# bible secondary attribute label -> runtime stat id (Config/StatCaps)
LINEAGE_SECONDARY = {
    'Burn damage resistance': 'burnResist',
    'Slow duration resistance': 'slowDurationResist',
    'Ground movement speed': 'groundSpeed',
    'Maximum mana': 'maxManaPct',
    'Movement noise reduction': 'noiseReduction',
    'Maximum health': 'maxHealthPct',
    'Outgoing healing': 'healBonus',
}
# bible family label -> runtime family id (Config/Lineages.Families)
FAMILY = {'Earth/Nature': 'Earth'}
PATH_PRIMARY = {
    'Fire damage': ('element', 'Fire'),
    'Frost damage': ('element', 'Frost'),
    'Storm damage': ('element', 'Storm'),
    'Arcane damage': ('element', 'Arcane'),
    'Shadow damage': ('element', 'Shadow'),
    'Earth/Nature damage': ('element', 'Earth'),
    'Light damage': ('element', 'Light'),
    'Outgoing healing': ('stat', 'healBonus'),
    'Whitelisted trick effect magnitude': ('stat', 'trickMagnitude'),
    'Ground speed': ('stat', 'groundSpeed'),
    'Shield effectiveness': ('stat', 'shieldBonus'),
    'Offensive damage': ('stat', 'damageBonus'),
}
PATH_SECONDARY = {
    'Burn damage': 'burnDamage',
    'Slow effectiveness': 'slowBonus',
    'Ground speed': 'groundSpeed',
    'Arcane mana discount': 'arcaneManaDiscount',
    'Movement noise reduction': 'noiseReduction',
    'Armor restoration': 'armorRestore',
    'Healing mana discount': 'healManaDiscount',
    'Shield effectiveness': 'shieldBonus',
    'Trick cooldown reduction': 'trickCooldown',
    'Mobility mana discount': 'mobilityManaDiscount',
    'Defensive mana discount': 'defensiveManaDiscount',
    'Critical chance percentage points': 'critChance',
}

LINEAGE_RE = re.compile(
    r'\{\s*id = "(\w+)",\s*displayName = "([^"]+)",\s*family = "(\w+)",\s*rarity = "(\w+)",'
    r'\s*elementBonus = ([\d.]+),\s*secondary = "(\w+)",\s*secondaryValue = ([\d.]+),'
    r'\s*gameplayOdds = ([\d.]+),\s*premiumOdds = ([\d.]+)'
)
PATH_RE = re.compile(
    r'\{\s*id = "(\w+)",\s*primary = \{ (element|stat) = "(\w+)", level1 = ([\d.]+), level50 = ([\d.]+) \},'
    r'\s*secondary = \{ stat = "(\w+)", level50 = ([\d.]+) \}'
)


def q(text: str) -> str:
    return json.dumps(text, ensure_ascii=False)


def pct(value: str) -> float:
    return round(float(value) / 100, 6)


def same(a: float, b: float) -> bool:
    return abs(a - b) < 1e-9


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument('--bible', required=True)
    parser.add_argument('--repo', default='.')
    args = parser.parse_args()
    repo = Path(args.repo)
    data = Path(args.bible) / G_DATA
    lineages = json.loads((data / 'Lineages.json').read_text(encoding='utf-8'))
    paths = json.loads((data / 'Paths.json').read_text(encoding='utf-8'))
    runtime_l = {
        m.group(1): m.groups()
        for m in LINEAGE_RE.finditer((repo / 'src/shared/Config/Lineages.luau').read_text(encoding='utf-8'))
    }
    runtime_p = {
        m.group(1): m.groups()
        for m in PATH_RE.finditer((repo / 'src/shared/Config/Paths.luau').read_text(encoding='utf-8'))
    }
    if len(lineages) != 49 or len(runtime_l) != 49 or len(paths) != 12 or len(runtime_p) != 12:
        raise SystemExit('expected 49 lineages and 12 Paths on both sides')

    rows: list[list[str]] = []
    problems: list[str] = []
    lineage_out: list[str] = []
    for entry in lineages:
        name = entry['name']
        if not ID_RE.match(name):
            raise SystemExit(f'unexpected lineage name {name!r}')
        runtime_id = name.replace(' ', '')
        rt = runtime_l.get(runtime_id)
        if not rt:
            problems.append(f'{name}: no runtime lineage {runtime_id}')
            continue
        attrs = entry['source_numeric_attributes']
        family = FAMILY.get(entry['family'], entry['family'])
        checks = [
            ('displayName', rt[1] == name),
            ('family', rt[2] == family),
            ('rarity', rt[3] == entry['rarity']),
            ('elementBonus', same(float(rt[4]), pct(attrs['Elemental damage bonus %']))),
            ('secondary', rt[5] == LINEAGE_SECONDARY.get(attrs['Secondary attribute'])),
            ('secondaryValue', same(float(rt[6]), pct(attrs['Secondary %']))),
            ('gameplayOdds', same(float(rt[7]), float(attrs['Gameplay rarity odds %']))),
            ('premiumOdds', same(float(rt[8]), float(attrs['Premium rarity odds %']))),
        ]
        bad = [field for field, ok in checks if not ok]
        if bad:
            problems.append(f'{name}: {", ".join(bad)} differ')
        rows.append([
            'lineage', name, runtime_id, entry['family'], family, entry['rarity'],
            f"element {attrs['Elemental damage bonus %']}% + {attrs['Secondary attribute']} {attrs['Secondary %']}%;"
            f" odds {attrs['Gameplay rarity odds %']}/{attrs['Premium rarity odds %']}",
            'MATCH (runtime kept)' if not bad else 'DIFF',
            'lore + art cue as text (Config/IdentityLore047)',
        ])
        lineage_out.append(
            f'\t[{q(runtime_id)}] = {{ family = {q(entry["family"])}, lore = {q(entry["lore_candidate"])},'
            f' art = {q(entry["art_cue_candidate"])} }},'
        )

    path_out: list[str] = []
    for entry in paths:
        name = entry['name']
        if not ID_RE.match(name):
            raise SystemExit(f'unexpected Path name {name!r}')
        rt = runtime_p.get(name)
        if not rt:
            problems.append(f'{name}: no runtime Path')
            continue
        attrs = entry['source_attributes']
        kind, target = PATH_PRIMARY.get(attrs['Primary attribute'], ('?', '?'))
        checks = [
            ('primary', rt[1] == kind and rt[2] == target),
            ('level1', same(float(rt[3]), pct(attrs['Level 1 %']))),
            ('level50', same(float(rt[4]), pct(attrs['Level 50 %']))),
            ('secondary', rt[5] == PATH_SECONDARY.get(attrs['Secondary attribute'])),
            ('secondary50', same(float(rt[6]), pct(attrs['Level 50 secondary %']))),
        ]
        bad = [field for field, ok in checks if not ok]
        if bad:
            problems.append(f'{name}: {", ".join(bad)} differ')
        rows.append([
            'path', name, name, '', '', '',
            f"{attrs['Primary attribute']} {attrs['Level 1 %']}->{attrs['Level 50 %']}% +"
            f" {attrs['Secondary attribute']} {attrs['Level 50 secondary %']}% at 50",
            'MATCH (runtime kept)' if not bad else 'DIFF',
            'lore + use notes as text (Config/IdentityLore047); journey PathJourney.' + name,
        ])
        path_out.append(
            f'\t[{q(name)}] = {{ lore = {q(entry["lore_candidate"])}, use = {q(entry["use_and_acceptance"])} }},'
        )
    if problems:
        raise SystemExit('runtime differs from the bible (decide, mark [DEFAULT], then rerun):\n' + '\n'.join(problems))

    out: list[str] = []
    w = out.append
    w('--!strict')
    w('-- 0.47 G01 (lane G-identity): lore and art cues of the 49 lineages and the')
    w('-- 12 Paths (bible chapter G Lineages.json / Paths.json). GENERATED by')
    w('-- tools/audit/identity047.py: edit the generator. TEXT ONLY: the bible lore')
    w('-- is cultural motif, never a mechanic (Depth contracts D02-D06). Every')
    w('-- numeric attribute was checked against Config/Lineages and Config/Paths')
    w('-- and matches; the runtime ids and values stay canonical.')
    w('--   family : the bible family label ("Earth/Nature" is runtime family Earth)')
    w('--   art    : the art cue for the 0.5 visual update (FA-0.47-08)')
    w('')
    w('export type LineageLore = { family: string, lore: string, art: string }')
    w('export type PathLore = { lore: string, use: string }')
    w('')
    w('local lineages: { [string]: LineageLore } = {')
    out.extend(lineage_out)
    w('}')
    w('')
    w('local paths: { [string]: PathLore } = {')
    out.extend(path_out)
    w('}')
    w('')
    w('for _, def in lineages do')
    w('\ttable.freeze(def)')
    w('end')
    w('for _, def in paths do')
    w('\ttable.freeze(def)')
    w('end')
    w('')
    w('return table.freeze({')
    w('\tLineages = table.freeze(lineages),')
    w('\tPaths = table.freeze(paths),')
    w('})')
    target = repo / 'src/shared/Config/IdentityLore047.luau'
    target.write_text('\n'.join(out) + '\n', encoding='utf-8', newline='\n')

    report = repo / 'docs/audits/0.47/G/IDENTITY_RECONCILIATION.csv'
    with report.open('w', encoding='utf-8', newline='') as handle:
        writer = csv.writer(handle, lineterminator='\n')
        writer.writerow([
            'kind', 'bible_name', 'runtime_id', 'bible_family', 'runtime_family', 'rarity',
            'bible_numbers', 'numbers', 'text',
        ])
        writer.writerows(rows)
    print(f'wrote {target} and {report}: {len(lineage_out)} lineages, {len(path_out)} Paths, 0 differences')


if __name__ == '__main__':
    main()
