"""Matched glibc 2.39 timings using the unchanged benchmarks/bench.c driver.

collect WORK NAME [NAME ...] >raw.csv
summarize raw.csv [other-panel.csv ...] >summary.csv
report summary.csv >conditions.md

WORK must contain bench, offset/bench and {base,reset,NAME}/{ld.so,libc.so.6}.
The fastbin panel disables tcache. Mixed also includes sizes above max_fast.
Collect default and fastbin together or use --panels for separate runs.
For pilots use --blocks 5 --rounds 1. --arena-max 1 forces a shared arena.

Each block shuffles the workload and thread combinations, then the builds
within each combination. The seed is recorded for each panel, round and
layout. Summaries compare matched elapsed times and total TSC ticks, giving
the median percent change and exact percentile bootstrap limits per cell.
One pair means one allocation and one free. For four workers, ns_pair is
wall time divided by the combined number of pairs across all workers.
"""
import argparse
import csv
from dataclasses import dataclass
from functools import lru_cache
from itertools import chain, product
from math import comb, isfinite
import os
from pathlib import Path
import random
import re
from statistics import median
import subprocess
import sys

PAIRS = dict(one=4000000, resident=4000000, burst=3999996, mixed=4003176, overflow=4000000)
PANELS = ('default', 'fastbin')
LAYOUTS = (0, 16)
THREADS = (1, 4)
REFS = ('base', 'reset')
BUILD_NAME = re.compile(r'[a-zA-Z0-9][a-zA-Z0-9_-]*')
PLAN = 'rounds blocks root_seed arena_max panels layouts modes thread_set cpus variants'.split()
RUN = 'panel round layout seed block mode threads order variant'.split()
RAW = PLAN + RUN + ['pairs', 'ns', 'tsc']
SUMMARY = ('panel round layout seed blocks arena_max mode threads variant reference '
           'ns_pair ref_ns_pair delta_pct lo95 hi95 tsc_delta_pct tsc_lo95 tsc_hi95').split()


@dataclass(frozen=True)
class Plan:
    rounds: int
    blocks: int
    root_seed: int
    arena_max: int
    panels: tuple
    layouts: tuple
    modes: tuple
    thread_set: tuple
    cpus: tuple
    variants: tuple

    def __post_init__(self):
        if self.rounds < 1 or not (1 <= self.blocks <= 999 and self.blocks % 2):
            raise ValueError('need positive rounds and an odd number of blocks in 1..999')
        if self.arena_max < 0 or self.root_seed < 0:
            raise ValueError('seed and arena-max must be nonnegative')
        if len(self.cpus) != 4 or not all(0 <= c < 1024 for c in self.cpus):
            raise ValueError('expected four CPU IDs in 0..1023')
        if any(not seq or len(seq) != len(set(seq)) for seq in self.sequences()):
            raise ValueError('each selection must be nonempty and distinct')
        for values, allowed in zip(self.sequences()[:4], (PANELS, LAYOUTS, PAIRS, THREADS)):
            if not set(values) <= set(allowed):
                raise ValueError(f'unsupported selection {values}')
        if self.variants[:2] != REFS or len(self.variants) < 3 or any(
                not BUILD_NAME.fullmatch(n) for n in self.variants):
            raise ValueError('expected base, reset and distinct candidate names')

    def sequences(self):
        return self.panels, self.layouts, self.modes, self.thread_set, self.cpus, self.variants

    def fields(self):
        return (self.rounds, self.blocks, self.root_seed, self.arena_max,
                *(' '.join(map(str, seq)) for seq in self.sequences()))

    @classmethod
    def from_row(cls, row):
        if len(row) != len(RAW):
            raise ValueError('malformed row')
        types = (str, int, str, int, int, str)
        return cls(*map(int, row[:4]),
                   *(tuple(map(t, cell.split())) for t, cell in zip(types, row[4:len(PLAN)])))

    def groups(self):
        for r in range(1, self.rounds + 1):
            for panel, layout in product(self.panels, self.layouts):
                seed = self.root_seed + 4 * (r - 1) + 2 * PANELS.index(panel) + LAYOUTS.index(layout)
                yield panel, r, layout, seed

    def schedule(self, group):
        rng = random.Random(group[-1])
        cases = list(product(self.modes, self.thread_set))
        for block in range(self.blocks):
            for mode, n in rng.sample(cases, len(cases)):
                for order, v in enumerate(rng.sample(self.variants, len(self.variants))):
                    yield (*group, block, mode, n, order, v)


def check_sample(values, mode, n):
    pairs, ns, ticks = map(int, values)
    if pairs != PAIRS[mode] * n or min(ns, ticks) <= 0:
        raise ValueError(f'invalid measurement for {mode}, {n} threads')
    return pairs, ns, ticks


def collect(args):
    plan = Plan(args.rounds, args.blocks, args.seed, args.arena_max,
                tuple(args.panels), tuple(args.layouts), tuple(args.modes), tuple(args.threads),
                tuple(args.cpus), REFS + tuple(args.names))
    root = args.work.resolve()
    if not set(plan.cpus) <= os.sched_getaffinity(0):
        raise ValueError('CPUs unavailable')
    benches = {k: root / ('offset/bench' if k else 'bench') for k in plan.layouts}
    inputs = [root / v / f for v in plan.variants for f in ('ld.so', 'libc.so.6')]
    for path in [*benches.values(), *inputs]:
        if not path.is_file():
            raise FileNotFoundError(path)
    out = csv.writer(sys.stdout)
    out.writerow(RAW)
    meta = plan.fields()
    for group in plan.groups():
        panel, _, layout, _ = group
        tunables = ['glibc.malloc.tcache_count=0'] if panel == 'fastbin' else []
        if plan.arena_max:
            tunables.append(f'glibc.malloc.arena_max={plan.arena_max}')
        env = {'PATH': '/usr/bin:/bin'}
        if tunables:
            env['GLIBC_TUNABLES'] = ':'.join(tunables)
        for case in plan.schedule(group):
            mode, n, order, v = case[-4:]
            d = root / v
            cmd = [d / 'ld.so', '--library-path', d, benches[layout], mode, *map(str, plan.cpus[:n])]
            text = subprocess.check_output(cmd, text=True, env=env, timeout=30)
            out.writerow((*meta, *case, *check_sample(text.strip().split(','), mode, n)))
            if order == len(plan.variants) - 1:
                sys.stdout.flush()


@lru_cache(maxsize=32)
def ranks(n):
    """Exact percentile bootstrap for an odd sample median, including ties.

    Of n**n equally likely resamples, count those with at least half
    their draws in the first k ordered observations. No Monte Carlo error.
    """
    if n < 1 or n > 999 or n % 2 == 0:
        raise ValueError('need an odd number of blocks in 1..999')
    threshold = n ** n
    coeff = [(j, comb(n, j)) for j in range(n // 2 + 1, n + 1)]
    low, high = 1, n // 2 + 1
    while low < high:
        k = (low + high) // 2
        count = sum(c * k**j * (n - k)**(n - j) for j, c in coeff)
        if count * 40 >= threshold:
            high = k
        else:
            low = k + 1
    # n is odd, so 1/40 and 39/40 cannot land on a mass boundary.
    return low - 1, n - low


def paired(x, ref):
    ratios = sorted(100 * (a - b) / b for a, b in zip(x, ref, strict=True))
    lo, hi = ranks(len(ratios))
    return median(ratios), ratios[lo], ratios[hi]


def read_group(rows, plan, group):
    data = {}
    meta = plan.fields()
    for case in plan.schedule(group):
        row = next(rows, None)
        if not row or len(row) != len(RAW) or row[:-3] != list(map(str, (*meta, *case))):
            raise ValueError(f'wrong run metadata or execution order at {case}')
        _, mode, n, _, name = case[-5:]
        _, ns, ticks = check_sample(row[-3:], mode, n)
        data.setdefault((mode, n, name), []).append((ns, ticks))
    return data


def estimates(data, plan, group):
    panel, r, layout, seed = group
    for mode, n in product(plan.modes, plan.thread_set):
        for i, name in enumerate(plan.variants):
            for ref in REFS[:i]:
                ns, ticks = zip(*data[mode, n, name])
                base_ns, base_ticks = zip(*data[mode, n, ref])
                pairs = PAIRS[mode] * n
                yield (panel, r, layout, seed, plan.blocks, plan.arena_max, mode, n, name, ref,
                       median(ns) / pairs, median(base_ns) / pairs, *paired(ns, base_ns),
                       *paired(ticks, base_ticks))


def summarize(files):
    results = []
    seen = set()
    config = None
    for file in files:
        with file.open(newline='') as fp:
            rows = csv.reader(fp)
            if next(rows, None) != RAW:
                raise ValueError(f'{file} invalid header')
            initial = next(rows, None)
            if not initial:
                raise ValueError(f'{file} missing data')
            plan = Plan.from_row(initial)
            common = (plan.cpus, plan.blocks, plan.variants, plan.rounds,
                      plan.modes, plan.thread_set, plan.layouts)
            if config and common != config:
                raise ValueError('incompatible run settings')
            config = common
            rows = chain((initial,), rows)
            for group in plan.groups():
                key = (plan.arena_max, *group[:3])
                if key in seen:
                    raise ValueError(f'duplicate panel/round/layout for {key}')
                seen.add(key)
                results.extend(estimates(read_group(rows, plan, group), plan, group))
            if next(rows, None) is not None:
                raise ValueError(f'{file} unexpected trailing rows')
    out = csv.writer(sys.stdout)
    out.writerow(SUMMARY)
    out.writerows(results)


def interval(row, prefix=''):
    d, lo, hi = (float(row[prefix + k]) for k in ('delta_pct', 'lo95', 'hi95'))
    if not all(map(isfinite, (d, lo, hi))) or not lo <= d <= hi:
        raise ValueError('invalid summary interval')
    return d, lo, hi


def validate_estimate(row):
    blocks = int(row['blocks'])
    if (row['panel'] not in PANELS or row['mode'] not in PAIRS or
            int(row['layout']) not in LAYOUTS or int(row['threads']) not in THREADS or
            int(row['round']) < 1 or int(row['arena_max']) < 0 or int(row['seed']) < 0 or
            not (1 <= blocks <= 999 and blocks % 2) or not BUILD_NAME.fullmatch(row['variant']) or
            row['reference'] not in REFS or row['variant'] in ('base', row['reference'])):
        raise ValueError('invalid summary condition')
    for key in ('ns_pair', 'ref_ns_pair'):
        if not 0 < float(row[key]) < float('inf'):
            raise ValueError('invalid ns per pair')
    interval(row, 'tsc_')
    return interval(row)


def checked_summary(path):
    records = {}
    with path.open(newline='') as fp:
        rows = csv.DictReader(fp)
        if rows.fieldnames != SUMMARY:
            raise ValueError('bad summary header')
        for row in rows:
            key = tuple(row[k] for k in ('arena_max', 'panel', 'round', 'layout', 'mode', 'threads'))
            pair = row['variant'], row['reference']
            if None in row or None in row.values() or pair in records.get(key, {}):
                raise ValueError(f'bad summary row {rows.line_num}')
            records.setdefault(key, {})[pair] = validate_estimate(row)
    if not records:
        raise ValueError('empty summary')
    pairs = tuple(next(iter(records.values())))
    if any(tuple(group) != pairs for group in records.values()):
        raise ValueError('missing comparisons')
    return records, pairs


def passing(values, limit):
    return f'{sum(x <= limit for x in values)}/{len(values)}'


def totals(records, pairs):
    print('| Arena limit | Setting | Comparison | Medians ≤ 6% | Medians ≤ 5% | Maximum | '
          '95% upper limits ≤ 6% | 95% upper limits ≤ 5% | CIs entirely above zero |')
    print('|---|---|---|---:|---:|---:|---:|---:|---:|')
    for arena in sorted({key[0] for key in records}):
        for panel in (*PANELS, 'Overall'):
            groups = [v for k, v in records.items() if k[0] == arena and panel in ('Overall', k[1])]
            if not groups:
                continue
            for pair in pairs:
                changes, low, high = zip(*(g[pair] for g in groups))
                print(f'| {arena} | {panel} | {pair[0]}/{pair[1]} | {passing(changes, 6)} | '
                      f'{passing(changes, 5)} | {max(changes):+.3f}% | {passing(high, 6)} | '
                      f'{passing(high, 5)} | {sum(x > 0 for x in low)}/{len(low)} |')


def report(path):
    records, pairs = checked_summary(path)
    print('# glibc 2.39 allocation and deallocation times\n')
    print('The `default` setting uses the standard allocator configuration. The `fastbin` setting '
          'disables tcache. The `mixed` workload includes requests outside the fastbin size range. '
          'An arena limit of 0 uses the default limit. A limit of 1 makes all threads share one arena.\n')
    print('Each detailed row shows the median percentage change in elapsed time across paired blocks '
          'and its 95% percentile bootstrap confidence interval (CI). Positive values mean the first '
          'build took longer than the second. **Bold medians** exceed 6% before rounding. '
          'Each comparison has its own confidence interval.\n')
    totals(records, pairs)
    for pair in pairs:
        print(f'\n## {pair[0]} / {pair[1]}\n')
        print('| Arena limit | Setting | Round | Caller offset (B) | Workload | Threads | Median [95% CI] |')
        print('|---|---|---:|---:|---|---:|---:|')
        for key, group in records.items():
            d, lo, hi = group[pair]
            mark = '**' if d > 6 else ''
            print('| ' + ' | '.join(key) + f' | {mark}{d:+.3f}{mark} [{lo:+.3f}, {hi:+.3f}] |')


def parse():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest='action', required=True)
    c = sub.add_parser('collect', help='write raw CSV to stdout',
                       formatter_class=argparse.ArgumentDefaultsHelpFormatter)
    c.add_argument('work', type=Path, help='directory with private builds')
    c.add_argument('names', nargs='+', help='candidate directories (base and reset included automatically)')
    c.add_argument('--blocks', type=int, default=31, help='odd number of matched blocks')
    c.add_argument('--rounds', type=int, default=2, help='independent repetitions')
    c.add_argument('--seed', type=int, default=1400, help='first schedule seed')
    c.add_argument('--arena-max', type=int, default=0, help='arena limit, 0 leaves default')
    c.add_argument('--cpus', type=int, nargs=4, default=(2, 4, 6, 8), help='CPU IDs for workers')
    for name, choices in [('panels', PANELS), ('layouts', LAYOUTS), ('threads', THREADS),
                          ('modes', tuple(PAIRS))]:
        c.add_argument('--' + name, choices=choices, nargs='+', type=type(choices[0]),
                       default=choices, help='select ' + name)
    sub.add_parser('summarize', help='verify raw schedules and pair times').add_argument(
        'files', type=Path, nargs='+')
    sub.add_parser('report', help='write condition tables from summary CSV').add_argument(
        'summary', type=Path)
    return parser


def main(argv=None):
    args = parse().parse_args(argv)
    if args.action == 'collect':
        collect(args)
    elif args.action == 'summarize':
        summarize(args.files)
    else:
        report(args.summary)


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        raise SystemExit(str(error)) from error
