"""0.47 Chapter G (lane G-mastery, G02): spell mastery choices as runtime data.

    python -I -X utf8 tools/audit/mastery047.py --bible <bible root> [--repo .]

Reads the bible as JSON only (untrusted data):
  Chapters/0.47G_Collections_Mastery_and_Long_Term_Progression/Data/
    Spell_Mastery_256_Choices.json   (128 records x 2 choices)
Writes (then run StyLua on src):
  src/shared/Config/Mastery047.luau   every record + choice, verbatim numbers
  tests/fixtures/Mastery047G.json     bible facts the Lune spec pins
  docs/audits/0.47/G/MASTERY.md       the per-choice accounting table (between markers)
Rules:
  * Ids, names, modifiers, superseded_modifiers, behavioral variants, trials,
    sites and regions are copied as authored. Nothing is invented here: what a
    modifier means for a real spell, and which choices are blocked, is decided
    at runtime by Shared/Util/MasteryRules against the real Config/Spells.
  * The two records with an empty school (Bind, SirenLight) are the Watch-issued
    Police spells (`source = "Issued"`): kept with `watch = true` and never
    counted as ordinary (126 ordinary records x 2 = 252 ordinary choices).
  * Trial counts: the number word in the trial text ("three", "two"), else 1.
  * FA-0.47-13 (founder): the 53 ordinary choices whose bible modifiers had no
    counterpart on the real spell (OB-G-11..14) and the Watch choice Bind.A
    (OB-G-16) are re-designed against each spell's implemented behaviour.
    ADAPT below is the whole adaptation table: each entry keeps the bible id and
    name, records the bible modifiers as `adapted.from`, and gives the new
    modifiers, the reason and the trade-off (`adapted.cost`). RECORD_ADAPT
    re-gates the single-event spells (OB-G-15 / OB-G-16): a lower rank gate and
    a use weight (one meaningful save / recall / arrest counts as `useWeight`
    uses, still inside the 0.46 rolling caps). Every value here is
    [DEFAULT] (0.47 autonomous design, FA-0.47-13); docs/audits/0.47/G/MASTERY.md
    has the per-choice table.
"""
import argparse
import json
from pathlib import Path

G_DATA = 'Chapters/0.47G_Collections_Mastery_and_Long_Term_Progression/Data'
WATCH = {'Bind', 'SirenLight'}  # Watch-issued (Config/Spells kind Police)
NUMBERS = {'two': 2, 'three': 3, 'four': 4}

# FA-0.47-13 adaptation table: choice id -> (new modifiers, reason, cost).
# [DEFAULT] (0.47 autonomous design, FA-0.47-13). Keys are MasteryRules.Modifiers.
NO_WINDUP = 'no live wind-up (instant kind or tier 1-2): '
ADAPT = {
    # ---- Fire ----
    'SP.Mastery.CinderGuard.A': ({'shield_pct': -20, 'break_damage_pct': 25},
        NO_WINDUP + 'its release is the cinder burst when a hit breaks it; a thinner guard breaks sooner and bursts hotter',
        'absorbs 20 % less'),
    'SP.Mastery.CinderStep.A': ({'wake_dps_pct': 25, 'wake_duration_pct': -25, 'mana_cost_pct': 15},
        NO_WINDUP + 'the ember trail flares faster (same per-target cap), so its damage lands earlier',
        'trail burns out 25 % sooner; mana +15 %'),
    'SP.Mastery.Coalbrand.A': ({'radius_pct': 20, 'brand_duration_pct': -25},
        NO_WINDUP + 'a hastily thrown brand: wider hit radius for snap shots',
        'the Coalbrand mark lasts 25 % less'),
    'SP.Mastery.ScorchingRay.A': ({'damage_per_second_pct': 20, 'channel_duration_pct': -25, 'mana_per_second_pct': 15},
        NO_WINDUP + 'a flash ray: the damage arrives sooner in a shorter channel (per-target cap unchanged)',
        'channel 25 % shorter (total damage about -10 %); mana per second +15 %'),
    'SP.Mastery.FurnaceBreath.A': ({'caster_speed_pct': 20, 'mana_per_second_pct': 15},
        NO_WINDUP + 'you stride while breathing: less Focus slow while channeling',
        'mana per second +15 %'),
    'SP.Mastery.SearingHalo.A': ({'retaliate_cooldown_pct': -25, 'duration_pct': -20},
        NO_WINDUP + 'the halo answers hits faster (shorter internal cooldown, same pulse count)',
        'the Halo window lasts 20 % less'),
    'GDE.Mastery.FireBomb.B': ({'blast_radius_pct': 25, 'hit_damage_pct': -10, 'projectile_speed_pct': -10, 'gravity_pct': -19},
        'Fire Bomb has no warning delay; its warning is its visible lob. A slower, floatier throw on the same arc '
        '(speed^2 / gravity unchanged) stays in the air about 11 % longer',
        'damage -10 %; the bomb lands later'),
    'GDE.Mastery.Ignite.B': ({'duration_pct': -20, 'healing_reduction_pp': 5},
        'built: Burn\'s healing reduction becomes a per-application value (StatusService healTaken), so this Burn '
        'cuts healing 5 pp more',
        'Burn lasts 20 % less (less burn damage)'),
    'GDE.Mastery.PhoenixRebirth.A': ({'revive_hp_flat': -5, 'rebirth_hidden_seconds_add': 2},
        'Phoenix Rebirth costs no mana (passive, single use). Quiet Ash: you rise hidden (Invisible: breaks on cast '
        'or hit) for 2 s',
        'revive at 5 HP less'),
    'GDE.Mastery.PhoenixRebirth.B': ({'revive_hp_flat': 5, 'rebirth_revealed_seconds_add': 4},
        'Phoenix Rebirth costs no mana (passive, single use). Bright Return: more health back',
        'you glow through walls (Revealed) for 4 s after rising'),
    # ---- Frost ----
    'SP.Mastery.HoarfrostMantle.A': ({'break_slow_duration_pct': 25, 'duration_pct': -25},
        NO_WINDUP + 'a quick rime: the slow on whoever breaks it lasts longer',
        'the mantle lasts 25 % less (must be broken sooner)'),
    'SP.Mastery.IceBridge.A': ({'cooldown_pct': -20, 'duration_pct': -25},
        NO_WINDUP + 'a thin bridge frozen in a hurry: back sooner (its only parameters are reach, time and cooldown; reach is choice B)',
        'the bridge melts 25 % sooner'),
    'SP.Mastery.RimeDisk.A': ({'radius_pct': 20, 'mana_cost_pct': 15},
        NO_WINDUP + 'a broader disk thrown in haste: wider hit radius',
        'mana +15 %'),
    # ---- Storm ----
    'SP.Mastery.Slipstream.A': ({'haste_pp': 3, 'duration_pct': -25},
        NO_WINDUP + 'a sharper current: +3 pp speed',
        'lasts 25 % less'),
    'SP.Mastery.Thunderclap.A': ({'projectile_speed_pct': 20, 'mana_cost_pct': 15},
        NO_WINDUP + 'the clap arrives sooner (faster flight; choice B is the cooldown)',
        'mana +15 %'),
    'SP.Mastery.WindShear.A': ({'radius_pct': 20, 'knockback_pct': -20},
        NO_WINDUP + 'a broad, hasty gust: wider hit radius',
        'knockback -20 %'),
    'SP.Mastery.CycloneWard.A': ({'shield_pct': -15, 'absorb_haste_duration_pct': 25},
        NO_WINDUP + 'the ward\'s haste (first projectile soaked) lasts longer',
        'absorbs 15 % less'),
    'SP.Mastery.CelestialConductor.A': ({'turn_rate_pct': 25, 'mana_per_second_pct': 15},
        NO_WINDUP + 'the conducted bolt swings onto your aim faster',
        'mana per second +15 %'),
    'SP.Mastery.EyeOfTheTempest.B': ({'entry_push_pct': 20, 'mana_cost_pct': 15},
        'self-centred (no cast range): its reach is the gale that throws intruders out',
        'mana +15 %'),
    'GDE.Mastery.Overcharge.A': ({'regen_pause_pct': -25, 'cooldown_pct': 20},
        'Overcharge grants free casts, not a discount, and has no duration. Patient Charge: a gentler aftermath '
        '(shorter mana-regen pause)',
        'cooldown +20 %'),
    'GDE.Mastery.Overcharge.B': ({'cooldown_pct': -15, 'regen_pause_pct': 25, 'max_mana_saved_unchanged': 1},
        'Overcharge grants free casts, not a discount, and has no duration. Quick Charge: back sooner, same number '
        'of free casts (max mana saved unchanged)',
        'the mana-regen pause after the last free cast is 25 % longer'),
    # ---- Arcane ----
    'SP.Mastery.AetherDart.A': ({'cooldown_pct': -15, 'mana_cost_pct': 15},
        NO_WINDUP + 'a rapid-fire tier-1 dart: its cadence is its identity',
        'mana +15 % per dart'),
    'SP.Mastery.PrismSeal.A': ({'ward_share_pp': 5, 'duration_pct': -25},
        NO_WINDUP + 'a sharper seal: the ward blunts 5 pp more',
        'the seal lasts 25 % less'),
    'SP.Mastery.PrismSeal.B': ({'duration_pct': 20, 'mana_cost_pct': 15},
        'self ward (no cast range): its reach is how long it stands',
        'mana +15 %'),
    'GDE.Mastery.Rewind.B': ({'history_seconds_add': 0.5, 'heal_cap_flat': -5},
        'built: Rewind\'s heal back gets a cap (the health you return to, minus 5)',
        'returns 5 HP less'),
    'GDE.Mastery.RecallSigil.A': ({'channel_seconds_add': 0.5, 'channel_grace_hits_add': 1},
        'Recall Sigil costs no mana (single use). Quiet Circle: the circle holds through one heavy hit (hard '
        'control still breaks it)',
        'channel +0.5 s'),
    'GDE.Mastery.RecallSigil.B': ({'channel_seconds_add': -1.5, 'channel_reveal_flag': 1},
        'Recall Sigil costs no mana (single use). Swift Circle: a shorter channel (the bible -0.25 s is too small to '
        'matter against a 10 s channel)',
        'you glow through walls (Revealed) while channeling'),
    # ---- Shadow ----
    'SP.Mastery.UmbralScreen.A': ({'shield_pct': -15, 'break_decoy_duration_pct': 25},
        NO_WINDUP + 'the screen leaves a longer-lived decoy when a hit breaks it',
        'absorbs 15 % less'),
    'SP.Mastery.DuskNeedle.A': ({'mark_bonus_pct': 25, 'mana_cost_pct': 15},
        NO_WINDUP + 'a quicker finish: cashing a mark hits harder',
        'mana +15 %'),
    'SP.Mastery.FalseFootsteps.A': ({'cooldown_pct': -20, 'duration_pct': -25},
        NO_WINDUP + 'quicker footsteps (the second footfall comes 25 % sooner) and a quicker recast; reach is choice B',
        'the lure ends 25 % sooner'),
    'SP.Mastery.GraspingShade.A': ({'radius_pct': 20, 'hit_damage_pct': -15},
        NO_WINDUP + 'a hastier, looser grasp: wider strike (its 0.5 s warning is never shortened)',
        'damage -15 %'),
    'SP.Mastery.SpectralExchange.A': ({'restore_pct': 25, 'duration_pct': -20},
        NO_WINDUP + 'the exchange gives back more of the hit',
        'the Exchange window lasts 20 % less'),
    'GDE.Mastery.NightEyes.A': ({'duration_pct': -20, 'cooldown_pct': -20},
        'Night Eyes has no scan radius (containers glow at any range). Wide Scan: more frequent sweeps',
        'each sweep lasts 20 % less'),
    'GDE.Mastery.NightEyes.B': ({'duration_pct': 25, 'glow_range_studs': 100},
        'Night Eyes has no scan radius (containers glow at any range). Long Scan: a longer sweep',
        'containers glow only within 100 studs'),
    # ---- Earth ----
    'SP.Mastery.BarkWard.A': ({'shield_pct': 15, 'duration_pct': -25},
        NO_WINDUP + 'a snap guard: harder bark that sets fast (the Braced slow ends sooner too)',
        'lasts 25 % less'),
    'SP.Mastery.StoneShard.A': ({'cooldown_pct': -15, 'hit_damage_pct': -10},
        NO_WINDUP + 'lighter, faster shards: a rapid-fire tier-1 spell',
        'damage -10 % per shard'),
    'SP.Mastery.MountainHeart.A': ({'brace_slow_pct': -25, 'shield_pct': -15},
        NO_WINDUP + 'you move more freely under the heart (Braced slow 25 % smaller)',
        'absorbs 15 % less'),
    'SP.Mastery.SeismicFault.B': ({'radius_pct': 10, 'mana_cost_pct': 15},
        'self-centred (no cast range): its reach is the length of the fault lines',
        'mana +15 %'),
    # ---- Light ----
    'SP.Mastery.LanternWard.A': ({'shield_pct': 15, 'duration_pct': -25},
        NO_WINDUP + 'a snap guard: a brighter lantern that burns out fast',
        'lasts 25 % less'),
    'SP.Mastery.MercyTouch.A': ({'cast_range_pct': 20, 'total_heal_pct': -10},
        NO_WINDUP + 'the touch reaches a squadmate farther away',
        'heals 10 % less'),
    'SP.Mastery.Sunlance.A': ({'radius_pct': 20, 'range_pct': -15},
        NO_WINDUP + 'a broad lance for snap shots: wider hit radius',
        'range -15 %'),
    'SP.Mastery.BeaconGlyph.A': ({'radius_pct': 20, 'duration_pct': -25},
        NO_WINDUP + 'a quick glyph that lights hidden glyphs in a wider ring around your aim',
        'glyphs stay lit 25 % less'),
    'SP.Mastery.DawnCircle.A': ({'total_heal_pct': 20, 'duration_pct': -25},
        NO_WINDUP + 'a swift dawn: more healing per second, sooner (per-target cap unchanged)',
        'lasts 25 % less (total healing about -10 %)'),
    'SP.Mastery.DawnCircle.B': ({'radius_pct': 10, 'mana_cost_pct': 15},
        'self-centred (no cast range): its reach is the circle\'s radius',
        'mana +15 %'),
    'SP.Mastery.GuidingStar.A': ({'brand_duration_pct': 25, 'hit_damage_pct': -15},
        NO_WINDUP + 'a quick-sketched star whose Radiance lingers, so your Light follow-up lands in time',
        'damage -15 %'),
    'SP.Mastery.PrismaticRay.A': ({'caster_speed_pct': 20, 'mana_per_second_pct': 15},
        NO_WINDUP + 'you move more freely while channeling (less Focus slow)',
        'mana per second +15 %'),
    'SP.Mastery.PurityWave.A': ({'range_pct': 20, 'mana_cost_pct': 15},
        NO_WINDUP + 'the wave reaches squadmates farther away',
        'mana +15 %'),
    'SP.Mastery.RestoringThread.A': ({'total_heal_pct': 20, 'channel_duration_pct': -25},
        NO_WINDUP + 'a swift thread: more healing per second in a shorter channel (cap unchanged)',
        'channel 25 % shorter (total healing about -10 %)'),
    'SP.Mastery.SolarAegis.A': ({'cast_range_pct': 20, 'mana_cost_pct': 15},
        NO_WINDUP + 'the aegis reaches a squadmate farther away',
        'mana +15 %'),
    'SP.Mastery.AuroraCovenant.B': ({'ally_count_add': 1, 'radius_pct': -10, 'mana_cost_pct': 15},
        'self-centred (no cast range): its reach is how many squadmates the covenant binds',
        'radius -10 %; mana +15 %'),
    'SP.Mastery.ConstellationWard.A': ({'ward_interval_pct': -25, 'duration_pct': -25},
        NO_WINDUP + 'the stars answer faster (shorter interval between blunted projectiles)',
        'the ward lasts 25 % less'),
    'SP.Mastery.ConstellationWard.B': ({'ward_count_add': 1, 'ward_share_pp': -5, 'mana_cost_pct': 15},
        'self ward (no cast range): its reach is one more star',
        'each star blunts 5 pp less; mana +15 %'),
    'SP.Mastery.SeraphicVerdict.A': ({'beam_width_pct': 25, 'mana_per_second_pct': 15},
        NO_WINDUP + 'a broader verdict that is easier to keep on target',
        'mana per second +15 %'),
    # ---- Watch (OB-G-16) ----
    'GDE.Mastery.Bind.A': ({'range_pct': -15, 'channel_seconds_add': -0.3},
        'Bind costs no mana. Patient Bind: a close, practised hold completes sooner',
        'range -15 %'),
}

# Single-event spells (OB-G-15 / OB-G-16): record id -> (minRank, count, useWeight, reason).
RECORD_ADAPT = {
    'GDE.Mastery.PhoenixRebirth': (2, 1, 12,
        'passive single-use: one meaningful use = a rebirth that saved you from a hostile lethal hit in a run; '
        'it counts as 12 uses (= the 120 XP per-spell window cap), so 3 real saves reach rank 2'),
    'GDE.Mastery.RecallSigil': (2, 1, 12,
        'single-use: one meaningful use = a recall started under threat and completed; counts as 12 uses, '
        'so 3 such escapes reach rank 2'),
    'GDE.Mastery.Bind': (3, 1, 12,
        'Watch-issued: one meaningful use = a completed arrest of a real Red player; counts as 12 uses, so about '
        '9 arrests reach rank 3; one arrest at the site completes the trial'),
}


def lua_str(s):
    return json.dumps(s, ensure_ascii=False)


def key(k):
    return k if k.isidentifier() else f'[{lua_str(k)}]'


def lua_value(v):
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, (int, float)):
        return repr(v)
    if isinstance(v, str):
        return lua_str(v)
    if isinstance(v, dict):
        if not v:
            return '{}'
        return '{ ' + ', '.join(f'{key(k)} = {lua_value(x)}' for k, x in sorted(v.items())) + ' }'
    raise TypeError(v)


def trial_count(text):
    for word in text.lower().split():
        if word in NUMBERS:
            return NUMBERS[word]
    return 1


def mods_text(mods):
    return ', '.join(f'{k} {v:+g}' for k, v in sorted(mods.items())) or '(none)'


TABLE_START = '<!-- mastery047:choices:start (generated by tools/audit/mastery047.py) -->'
TABLE_END = '<!-- mastery047:choices:end -->'


def write_choice_table(repo, records):
    """The per-choice accounting table in docs/audits/0.47/G/MASTERY.md (between markers)."""
    doc = repo / 'docs/audits/0.47/G/MASTERY.md'
    rows = ['| Choice | School | Name | Ends as | Runs (modifiers / variant) | Bible modifiers if adapted |',
            '|---|---|---|---|---|---|']
    counts = {}
    for r in records:
        watch = r['base_spell'] in WATCH
        for c in r['choices']:
            adapt = ADAPT.get(c['id'])
            status = 'adapted' if adapt else 'live'
            key = ('Watch ' if watch else '') + status
            counts[key] = counts.get(key, 0) + 1
            runs = mods_text(adapt[0] if adapt else (c.get('modifiers') or {}))
            if c.get('behavioral_variant'):
                runs += ' + variant'
            bible = mods_text(c.get('modifiers') or {}) if adapt else ''
            school = r['school'] or 'Watch'
            rows.append(f"| `{c['id']}` | {school} | {c['name']} | {status} | {runs} | {bible} |")
    summary = ', '.join(f'{k}: {v}' for k, v in sorted(counts.items()))
    nl = chr(10)
    block = nl.join([TABLE_START, '', f'Totals: {summary}; blocked: 0.', ''] + rows + ['', TABLE_END])
    text = doc.read_text(encoding='utf-8')
    if TABLE_START in text:
        head = text[:text.index(TABLE_START)]
        tail = text[text.index(TABLE_END) + len(TABLE_END):]
        text = head + block + tail
    else:
        text = text.rstrip(nl) + nl + nl + block + nl
    doc.write_text(text, encoding='utf-8', newline=nl)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--bible', required=True)
    parser.add_argument('--repo', default='.')
    args = parser.parse_args()
    bible = Path(args.bible)
    repo = Path(args.repo)
    records = json.loads((bible / G_DATA / 'Spell_Mastery_256_Choices.json').read_text(encoding='utf-8'))

    out = []
    w = out.append
    w('--!strict')
    w('-- 0.47 G02 spell mastery choices (docs/audits/0.47/G/MASTERY.md).')
    w('-- GENERATED by tools/audit/mastery047.py from the bible Spell_Mastery_256_Choices.json:')
    w('-- edit the generator, not this file. Every id, name and number is the bible\'s.')
    w('-- What a modifier means for the real spell (or why a choice is blocked) is')
    w('-- decided by Shared/Util/MasteryRules against Config/Spells; superseded')
    w('-- modifiers are recorded only, never applied. watch = a Watch-issued Police')
    w('-- spell (not ordinary). count = verified trial repetitions (number word in the')
    w('-- trial text, else 1). Run by ProgressExtrasService (SpellMastery047 flag).')
    w('-- adapted = FA-0.47-13 re-design against the real spell: `from` = the bible')
    w('-- modifiers, `modifiers` = what runs; on a record: the bible gate it replaces,')
    w('-- with useWeight (one meaningful use of a single-event spell counts this many).')
    w('')
    w('export type Choice = {')
    w('\tid: string,')
    w('\tletter: string,')
    w('\tname: string,')
    w('\tmodifiers: { [string]: number },')
    w('\tsuperseded: { [string]: number }?,')
    w('\tvariant: string?,')
    w('\ttradeoff: string?,')
    w('\tadapted: { from: { [string]: number }, reason: string, cost: string }?,')
    w('}')
    w('export type Record = {')
    w('\tid: string,')
    w('\tspell: string,')
    w('\tschool: string,')
    w('\twatch: boolean,')
    w('\tminRank: number,')
    w('\ttrial: string,')
    w('\tsite: string?,')
    w('\tregion: string?,')
    w('\tcount: number,')
    w('\tartName: string,')
    w('\tuseWeight: number?,')
    w('\tadapted: { minRank: number, count: number, reason: string }?,')
    w('\tchoices: { Choice },')
    w('}')
    w('')
    w('local Records: { Record } = {')
    fixture = []
    for r in records:
        spell = r['base_spell']
        unlock = r['unlock']
        w('\t{')
        w(f'\t\tid = {lua_str(r["id"])},')
        w(f'\t\tspell = {lua_str(spell)},')
        w(f'\t\tschool = {lua_str(r["school"])},')
        w(f'\t\twatch = {"true" if spell in WATCH else "false"},')
        rank, count = unlock['minimum_rank'], trial_count(unlock['verified_trial'])
        radapt = RECORD_ADAPT.get(r['id'])
        if radapt:
            w('\t\t-- [DEFAULT] (0.47 autonomous design, FA-0.47-13)')
            w(f'\t\tadapted = {{ minRank = {rank}, count = {count}, reason = {lua_str(radapt[3])} }},')
            rank, count = radapt[0], radapt[1]
            w(f'\t\tuseWeight = {radapt[2]},')
        w(f'\t\tminRank = {rank},')
        w(f'\t\ttrial = {lua_str(unlock["verified_trial"])},')
        if unlock.get('site_id'):
            w(f'\t\tsite = {lua_str(unlock["site_id"])},')
        if unlock.get('eligible_region'):
            w(f'\t\tregion = {lua_str(unlock["eligible_region"])},')
        w(f'\t\tcount = {count},')
        w(f'\t\tartName = {lua_str(r["art_variation"]["name"])},')
        w('\t\tchoices = {')
        for c in r['choices']:
            w('\t\t\t{')
            w(f'\t\t\t\tid = {lua_str(c["id"])},')
            w(f'\t\t\t\tletter = {lua_str(c["id"].rsplit(".", 1)[1])},')
            w(f'\t\t\t\tname = {lua_str(c["name"])},')
            bible = c.get('modifiers') or {}
            adapt = ADAPT.get(c['id'])
            if adapt:
                w('\t\t\t\t-- [DEFAULT] (0.47 autonomous design, FA-0.47-13)')
                w(f'\t\t\t\tmodifiers = {lua_value(adapt[0])},')
                w(f'\t\t\t\tadapted = {{ from = {lua_value(bible)}, reason = {lua_str(adapt[1])}, cost = {lua_str(adapt[2])} }},')
            else:
                w(f'\t\t\t\tmodifiers = {lua_value(bible)},')
            if c.get('superseded_modifiers'):
                w(f'\t\t\t\tsuperseded = {lua_value(c["superseded_modifiers"])},')
            if c.get('behavioral_variant'):
                w(f'\t\t\t\tvariant = {lua_str(c["behavioral_variant"])},')
            if c.get('tradeoff'):
                w(f'\t\t\t\ttradeoff = {lua_str(c["tradeoff"])},')
            w('\t\t\t},')
        w('\t\t},')
        w('\t},')
        fixture.append({
            'id': r['id'],
            'spell': spell,
            'school': r['school'],
            'minRank': unlock['minimum_rank'],
            'site': unlock.get('site_id'),
            'region': unlock.get('eligible_region'),
            'choices': [dict({
                'id': c['id'],
                'modifiers': c.get('modifiers') or {},
                'superseded': c.get('superseded_modifiers') or {},
                'variant': bool(c.get('behavioral_variant')),
            }, **({'adapted': True} if c['id'] in ADAPT else {})) for c in r['choices']],
        })
    used = {c['id'] for r in records for c in r['choices']}
    missing = set(ADAPT) - used
    assert not missing, f'ADAPT ids not in the bible: {missing}'
    assert not (set(RECORD_ADAPT) - {r['id'] for r in records}), 'RECORD_ADAPT id not in the bible'
    w('}')
    w('')
    w('local BySpell: { [string]: Record } = {}')
    w('local ChoiceById: { [string]: Choice } = {}')
    w('local RecordOfChoice: { [string]: Record } = {}')
    w('for _, record in Records do')
    w('\tassert(not BySpell[record.spell], `Mastery047: two records for {record.spell}`)')
    w('\tBySpell[record.spell] = record')
    w('\tfor _, choice in record.choices do')
    w('\t\tassert(not ChoiceById[choice.id], `Mastery047: duplicate choice {choice.id}`)')
    w('\t\tChoiceById[choice.id] = table.freeze(choice)')
    w('\t\tRecordOfChoice[choice.id] = record')
    w('\tend')
    w('\ttable.freeze(record.choices)')
    w('\ttable.freeze(record)')
    w('end')
    w('')
    w('return table.freeze({')
    w('\tRecords = table.freeze(Records),')
    w('\tBySpell = table.freeze(BySpell),')
    w('\tChoiceById = table.freeze(ChoiceById),')
    w('\tRecordOfChoice = table.freeze(RecordOfChoice),')
    w('})')
    write_choice_table(repo, records)
    (repo / 'src/shared/Config/Mastery047.luau').write_text('\n'.join(out) + '\n', encoding='utf-8', newline='\n')
    (repo / 'tests/fixtures/Mastery047G.json').write_text(
        json.dumps(fixture, ensure_ascii=False, indent=1) + '\n', encoding='utf-8', newline='\n')
    print(f'{len(records)} records, {sum(len(r["choices"]) for r in records)} choices')


if __name__ == '__main__':
    main()
