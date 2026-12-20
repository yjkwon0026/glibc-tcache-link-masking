#!/usr/bin/env python3
"""Matched glibc 2.44 paired-block benchmark runner with exact bootstrap CIs.

Workloads (glibc 2.44 default TCACHE_FILL_COUNT = 16):
  one      : depth 1 (always terminal: 100% terminal puts & pops)
  resident : depth 7..8 (never terminal: 0% terminal)
  burst7   : batch depth 7 (1/7 = 14.3% terminal)
  burst16  : batch depth 16 (full 2.44 tcache fill/drain, 1/16 = 6.25% terminal)
  mixed    : random depth 1..7 across sizes 16..1024 B (unpredictable terminal)
  overflow : batch depth 32 (exceeds 16-entry tcache, exercises arena + refill)
"""
import argparse
import csv
from functools import lru_cache
from itertools import product
from math import comb
from pathlib import Path
import random
from statistics import median
import subprocess

PAIRS = {
    'one': 4000000,
    'resident': 4000000,
    'burst7': (4000000 // 7) * 7,
    'burst16': (4000000 // 16) * 16,
    'mixed': 4003176,
    'overflow': (4000000 // 32) * 32,
}
MODES = tuple(PAIRS.keys())
LAYOUTS = (0, 16)
THREADS = (1, 4)


@lru_cache(maxsize=32)
def ranks(n):
    """Exact 95% percentile bootstrap index bounds for odd sample size n."""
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
    return low - 1, n - low


def paired_pct(cand, ref):
    ratios = sorted(100.0 * (a - b) / b for a, b in zip(cand, ref, strict=True))
    lo, hi = ranks(len(ratios))
    return median(ratios), ratios[lo], ratios[hi]


def compile_drivers(bench_src: Path, out_dir: Path):
    out_dir.mkdir(parents=True, exist_ok=True)
    off_dir = out_dir / 'offset'
    off_dir.mkdir(parents=True, exist_ok=True)
    has_gcc13 = subprocess.run(['which', 'gcc-13'], capture_output=True).returncode == 0
    compiler = 'gcc-13' if has_gcc13 else 'gcc'
    flags = ['-std=c11', '-O2', '-Wall', '-Wextra', '-Werror', '-pthread', '-fno-builtin']
    b0 = out_dir / 'bench244'
    b16 = off_dir / 'bench244'
    subprocess.run([compiler, *flags, str(bench_src), '-o', str(b0)], check=True)
    subprocess.run([compiler, *flags, '-Wl,--section-start=.text=0x1210', str(bench_src), '-o', str(b16)], check=True)
    return {0: b0, 16: b16}


def run_benchmark(builds_dir: Path, drivers: dict, variants: list, *,
                  blocks: int, rounds: int, seed: int, cpus: tuple,
                  modes: tuple, threads: tuple, layouts: tuple,
                  tunables: str, raw_csv: Path):
    all_variants = ['stock', *variants]
    for v in all_variants:
        for fname in ('ld.so', 'libc.so.6'):
            path = builds_dir / v / fname
            if not path.is_file():
                raise FileNotFoundError(path)

    env = {'PATH': '/usr/bin:/bin'}
    if tunables:
        env['GLIBC_TUNABLES'] = tunables

    rows = []
    with raw_csv.open('w', newline='') as fp:
        w = csv.writer(fp)
        w.writerow(['round', 'layout', 'seed', 'block', 'mode', 'threads',
                    'order', 'variant', 'pairs', 'ns', 'tsc'])
        for r in range(1, rounds + 1):
            for layout in layouts:
                gseed = seed + 2 * (r - 1) + LAYOUTS.index(layout)
                rng = random.Random(gseed)
                cases = list(product(modes, threads))
                for block in range(blocks):
                    for mode, n in rng.sample(cases, len(cases)):
                        for order, v in enumerate(rng.sample(all_variants, len(all_variants))):
                            d = builds_dir / v
                            cmd = [str(d / 'ld.so'), '--library-path', str(d),
                                   str(drivers[layout]), mode, *map(str, cpus[:n])]
                            out = subprocess.check_output(cmd, text=True, env=env, timeout=60).strip()
                            pairs, ns, tsc = map(int, out.split(','))
                            if pairs != PAIRS[mode] * n or min(ns, tsc) <= 0:
                                raise ValueError(f'bad output {out} for {v} {mode} {n}t')
                            row = (r, layout, gseed, block, mode, n, order, v, pairs, ns, tsc)
                            w.writerow(row)
                            rows.append(row)
                    fp.flush()
    return rows


def summarize_rows(rows, variants, summary_csv: Path):
    grouped = {}
    for r, layout, gseed, block, mode, n, order, v, pairs, ns, tsc in rows:
        grouped.setdefault((r, layout, mode, n, v), []).append((ns, tsc, pairs))

    keys = sorted({(r, layout, mode, n) for (r, layout, mode, n, _) in grouped})
    summary = []
    with summary_csv.open('w', newline='') as fp:
        w = csv.writer(fp)
        w.writerow(['round', 'layout', 'mode', 'threads', 'variant',
                    'ns_pair', 'stock_ns_pair', 'delta_pct', 'lo95', 'hi95',
                    'tsc_delta_pct', 'tsc_lo95', 'tsc_hi95'])
        for v in variants:
            for r, layout, mode, n in keys:
                cand_ns, cand_tsc, pairs_l = zip(*grouped[r, layout, mode, n, v])
                base_ns, base_tsc, _ = zip(*grouped[r, layout, mode, n, 'stock'])
                pairs = pairs_l[0]
                d, lo, hi = paired_pct(cand_ns, base_ns)
                td, tlo, thi = paired_pct(cand_tsc, base_tsc)
                rec = (r, layout, mode, n, v, median(cand_ns) / pairs, median(base_ns) / pairs,
                       d, lo, hi, td, tlo, thi)
                w.writerow(rec)
                summary.append(rec)
    return summary


def print_report(summary, variants):
    print('\n=== Overall summary vs stock glibc 2.44 ===')
    print(f'{"Variant":22s} | {"Med":>7s} | {"Max":>7s} | {"<=3%":>6s} | {"<=4%":>6s} | {"TSC med":>7s} | {"TSC max":>7s}')
    print('-' * 78)
    for v in variants:
        vs = [s for s in summary if s[4] == v]
        ds = [s[7] for s in vs]
        tds = [s[10] for s in vs]
        print(f'{v:22s} | {median(ds):+6.2f}% | {max(ds):+6.2f}% | '
              f'{sum(x <= 3.0 for x in ds):2d}/{len(ds):2d}  | {sum(x <= 4.0 for x in ds):2d}/{len(ds):2d}  | '
              f'{median(tds):+6.2f}% | {max(tds):+6.2f}%')

    for v in variants:
        print(f'\n--- Detailed: {v} vs stock ---')
        print(f'{"R":>1s} {"Off":>3s} {"Mode":9s} {"T":>1s} | {"ns/p":>6s} {"stk":>6s} | {"Wall % [95% CI]":>25s} | {"TSC % [95% CI]":>25s}')
        for s in [x for x in summary if x[4] == v]:
            r, layout, mode, n, _, nsp, bnsp, d, lo, hi, td, tlo, thi = s
            print(f'{r:1d} {layout:3d} {mode:9s} {n:1d} | {nsp:6.2f} {bnsp:6.2f} | '
                  f'{d:+6.2f}% [{lo:+6.2f}, {hi:+6.2f}] | {td:+6.2f}% [{tlo:+6.2f}, {thi:+6.2f}]')


def main():
    repo_root = Path(__file__).resolve().parent.parent
    p = argparse.ArgumentParser(description='Run matched glibc 2.44 tcache benchmarks.')
    p.add_argument('variants', nargs='+')
    p.add_argument('--builds-dir', type=Path, default=repo_root / 'build/variants',
                   help='Directory containing <variant>/{ld.so,libc.so.6} (including stock).')
    p.add_argument('--bin-dir', type=Path, default=repo_root / 'build/bench-bin',
                   help='Directory for compiled bench244 drivers.')
    p.add_argument('--results-dir', type=Path, default=repo_root / 'results',
                   help='Output directory for CSV results.')
    p.add_argument('--blocks', type=int, default=31)
    p.add_argument('--rounds', type=int, default=2)
    p.add_argument('--seed', type=int, default=261220)
    p.add_argument('--cpus', type=int, nargs=4, default=(2, 4, 6, 8))
    p.add_argument('--modes', nargs='+', choices=MODES, default=MODES)
    p.add_argument('--threads', type=int, nargs='+', choices=THREADS, default=THREADS)
    p.add_argument('--layouts', type=int, nargs='+', choices=LAYOUTS, default=LAYOUTS)
    p.add_argument('--tunables', default='')
    p.add_argument('--tag', default='run')
    args = p.parse_args()

    bench_src = repo_root / 'benchmarks/bench244.c'
    drivers = compile_drivers(bench_src, args.bin_dir)
    args.results_dir.mkdir(parents=True, exist_ok=True)
    raw_csv = args.results_dir / f'{args.tag}_raw.csv'
    sum_csv = args.results_dir / f'{args.tag}_summary.csv'
    rows = run_benchmark(
        args.builds_dir, drivers, args.variants,
        blocks=args.blocks, rounds=args.rounds, seed=args.seed,
        cpus=tuple(args.cpus), modes=tuple(args.modes),
        threads=tuple(args.threads), layouts=tuple(args.layouts),
        tunables=args.tunables, raw_csv=raw_csv,
    )
    summary = summarize_rows(rows, args.variants, sum_csv)
    print_report(summary, args.variants)


if __name__ == '__main__':
    main()
