#!/usr/bin/env python3
"""Validate measured work, retain all five pairs and recompute the comparison off-device."""
import csv
import json
import math
from pathlib import Path
from statistics import median
import sys

CASES = ('tabs', 'slide', 'stepper', 'toggle', 'zoom')
IMPLEMENTATIONS = ('original', 'extracted')
ZOOM_PHASES = ('present', 'replace', 'zoomIn', 'zoomOut', 'dismiss')


def p95(values):
    return sorted(values)[math.ceil(len(values) * .95) - 1]


def exceeds(old, new):
    # Integer/float comparisons work for a zero baseline too, without an invented percentage.
    return new > old * 1.10


def read_round(out, case, impl, r, sim):
    d = json.loads((out / 'rounds' / f'{case}-{impl}-{r}.json').read_text())
    count = 20 if case == 'zoom' else 1000
    phases = ZOOM_PHASES if case == 'zoom' else ('update',)
    identity = (d['implementation'], d['scenario'], d['round'], d['simulator'])
    if identity != (impl, case, r, sim) or d['verifiedOperations'] != count or d['inactiveFrames']:
        raise ValueError(f'Incomplete or inactive round {identity}')
    if case == 'zoom' and (d['width'], d['height']) != (4000, 3000):
        raise ValueError('Unexpected replacement image dimensions')
    times = d['timesNS']
    if set(times) != set(phases) or any(len(times[k]) != count or min(times[k]) <= 0 for k in phases):
        raise ValueError(f'Unexpected main-thread samples in {identity}')
    delta, budget = d['frameIntervalsUS'], d['frameBudgetsUS']
    if len(delta) != len(budget) or len(delta) < 100 or min(delta + budget) <= 0:
        raise ValueError(f'Missing display link data in {identity}')
    row = {k + '_p95_us': p95(times[k]) / 1000 for k in phases}
    # proc peak can be unsupported. Do not substitute a frame sample as the kernel high-water mark.
    row['process_peak_MiB'] = d['processPeakFootprint'] / 1048576 if d['processPeakFootprint'] else None
    row['sampled_peak_MiB'] = d['sampledPeakFootprint'] / 1048576 if d['sampledPeakFootprint'] else None
    row['display_gaps'] = sum(gap > period * 1.5 for gap, period in zip(delta, budget))
    return row


def write_csv(path, rows):
    keys = list(dict.fromkeys(k for row in rows for k in row))
    with path.open('w', newline='') as f:
        writer = csv.DictWriter(f, fieldnames=keys)
        writer.writeheader()
        writer.writerows(rows)


def summarize(out):
    meta = json.loads((out / 'environment.json').read_text())
    sim = meta['destination'] == 'simulator'
    round_rows, comparisons, flags = [], [], []
    prof = out / 'instruments.json'
    profile = json.loads(prof.read_text()) if prof.exists() else {}
    for case in CASES:
        pairs = {k: [] for k in IMPLEMENTATIONS}
        for r in range(6):
            for impl in IMPLEMENTATIONS:
                metrics = read_round(out, case, impl, r, sim)
                if r:
                    metrics['CA_hitches'] = profile.get('counts', {}).get(f'{case}-{impl}-{r}')
                round_rows.append(dict(scenario=case, implementation=impl, round=r, warmup=(r == 0), **metrics))
                if r:
                    pairs[impl].append(metrics)
        for metric in pairs['original'][0]:
            a, b = ([v[metric] for v in pairs[k]] for k in IMPLEMENTATIONS)
            op = sum if metric in ('display_gaps', 'CA_hitches') else max if metric == 'process_peak_MiB' else median
            is_proxy = metric == 'display_gaps'
            if any(x is None for x in a + b):
                comparisons.append(dict(scenario=case, metric=metric, aggregation=op.__name__, status='unavailable'))
                continue
            old, new = op(a), op(b)
            pct = ((new-old) * 100/old if old else (0 if not new else None))
            flag = exceeds(old, new)
            status = ('proxy flag' if is_proxy else 'flag') if flag else ('proxy' if is_proxy else 'within gate')
            comparisons.append(dict(scenario=case, metric=metric, aggregation=op.__name__, original=old,
                                    extracted=new, delta_percent=pct, pairs_over_gate=(None if metric == 'process_peak_MiB' else sum(exceeds(i,j) for i,j in zip(a,b))), status=status))
            if flag:
                flags.append(f'{case} {metric}' + (' (display-link proxy)' if is_proxy else ''))
    write_csv(out / 'per-round.csv', round_rows)
    write_csv(out / 'comparison.csv', comparisons)
    text = [f"# Release comparison on {meta['device']} ({meta['destination']})", '',
            f"{meta['runtime']}. {meta['xcode'].replace(chr(10), ', ')}. Each implementation completed one excluded warmup and five measured rounds for each workload.", '',
            'Latency and sampled memory use the median of five round values. Counts use the sum over five rounds. The kernel high-water mark uses the maximum for the independent workload process. ' +
            'The flag threshold is strictly above +10%. A change from zero to a positive count is flagged with an undefined percentage.', '',
            '| Workload | Metric | Original | Extracted | Change | Pairs over 10% | Result |',
            '|---|---|---:|---:|---:|---:|---|']
    for c in comparisons:
        if c['status'] == 'unavailable':
            text.append(f"| {c['scenario']} | {c['metric']} | — | — | — | — | unavailable |")
            continue
        change = f"{c['delta_percent']:+.1f}%" if c['delta_percent'] is not None else 'from zero'
        pair_count = str(c['pairs_over_gate']) + '/5' if c['pairs_over_gate'] is not None else 'one process per arm'
        text.append(f"| {c['scenario']} | {c['metric']} | {c['original']:.3f} | {c['extracted']:.3f} | {change} | {pair_count} | {c['status']} |")
    text += ['', 'Flagged metrics include ' + (', '.join(flags) if flags else 'none') + '.', '',
             'Animation Hitches profiler status — ' + profile.get('detail', 'unmeasured') + '.', '',
             'Display-link gaps are callback scheduling observations. Process peak includes startup, fixture preparation, the warmup, and all measured rounds in that scenario. ' +
             'Sampled peak is the highest physical footprint sampled during the measured window. Per-frame samples can miss shorter memory peaks.', '']
    (out / 'comparison.md').write_text('\n'.join(text))
    return comparisons


if __name__ == '__main__':
    summarize(Path(sys.argv[1]))
