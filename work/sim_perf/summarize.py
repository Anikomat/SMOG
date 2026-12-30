"""Summarise sim_profile.gd CSV timings, checking replay columns before comparing."""
import argparse
import csv
import json
from pathlib import Path
from statistics import mean

TIMINGS = ('total', 'orders', 'motion', 'front', 'combat', 'recovery', 'snapshot')
EVENTS = ('tick', 'live', 'tested', 'shots', 'state')


def read(path):
    with path.open(encoding='utf-8-sig', newline='') as f:
        table = csv.DictReader(f)
        if not table.fieldnames or not set(TIMINGS + EVENTS).issubset(table.fieldnames):
            raise ValueError(f'Expected sim_profile columns in {path}')
        rows = [{key: int(row[key]) for key in TIMINGS + EVENTS} for row in table]
    if not rows or any(r['tick'] != i for i, r in enumerate(rows, 1)):
        raise ValueError(f'Incomplete or unordered ticks in {path}')
    return rows


def compare(rows, other):
    if len(rows) != len(other):
        raise ValueError(f'Unequal tick counts {len(rows)} and {len(other)}')
    for a, b in zip(rows, other):
        for key in EVENTS:
            if a[key] != b[key]:
                raise ValueError(f'First mismatch at tick {a["tick"]}, column {key}')
    # The simulation records a digest every 25 ticks, not on every tick.
    return {'ticks': len(rows), 'sampled_digests': sum(r['state'] != 0 for r in rows)}


def stats(rows):
    times = sorted(r['total'] for r in rows)
    return dict(start=rows[0]['tick'], end=rows[-1]['tick'], final_live=rows[-1]['live'],
                peak_live=max(r['live'] for r in rows), shots=rows[-1]['shots'],
                mean_ms={k: round(mean(r[k] for r in rows)/1000, 3) for k in TIMINGS},
                quantiles_ms={f'p{p}': times[len(times)*p//100]/1000 for p in [50, 95, 99]},
                over_budget={f'{rate}x': sum(t*rate > 200000 for t in times) for rate in [1, 2, 5]})


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('csv', type=Path)
    parser.add_argument('--compare', type=Path, help='Second run of exactly the same match')
    parser.add_argument('--interval', type=int, default=1000)
    parser.add_argument('--json', type=Path)
    args = parser.parse_args()
    if args.interval < 1:
        parser.error('interval must be positive')
    rows = read(args.csv)
    result = {}
    for key in ('run', 'comparison'):
        if key == 'comparison':
            if not args.compare:
                break
            second = read(args.compare)
            result['matched'] = compare(rows, second)
            rows = second
        sections = [stats(rows[i:i+args.interval]) for i in range(0, len(rows), args.interval)]
        result[key] = {'overall': stats(rows), 'sections': sections}
        print(key, 'first last live mean_ms move_ms combat_ms snapshot_ms p95_ms over_1x')
        for r in [*sections, result[key]['overall']]:
            print(r['start'], r['end'], r['final_live'],
                  *(r['mean_ms'][k] for k in ('total', 'motion', 'combat', 'snapshot')),
                  r['quantiles_ms']['p95'], r['over_budget']['1x'])
    if args.json:
        if args.json.resolve() in {p.resolve() for p in (args.csv, args.compare) if p}:
            parser.error('output cannot replace an input file')
        args.json.write_text(json.dumps(result, indent=2) + '\n', encoding='utf8')


if __name__ == '__main__':
    main()
