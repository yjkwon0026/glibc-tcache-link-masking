"""Measure the isolated push/pop kernels built with operation.sh.

    operation.sh WORK candidate [candidate ...]
    python3 -B operation.py WORK >operations.csv
    python3 -B operation.py --summarize operations.csv >summary.csv

One process keeps all live entry addresses identical across builds. Each
batch covers all 16 cached shifts and nine bins per shift. The mixed depth
cycles through 1, 7 and 64 three times per arena. Use --blocks 3 --pairs 1
for a smoke test. Intervals use the paired exact bootstrap from measure.py.
"""
import argparse
import csv
from itertools import chain, product
import os
from pathlib import Path
import random
from statistics import median
import subprocess
import sys

here = Path(__file__).resolve().parent
sys.path.insert(0, str(here.parent / 'benchmarks'))
from measure import BUILD_NAME, REFS, paired, ranks


DEPTHS = ('1', '7', '64', 'mixed')
PHASES = ('put', 'get', 'pair')
RAW = 'cpu seed blocks target variants block depth order variant pairs put_ns get_ns'.split()
SUMMARY = ('cpu seed blocks depth pairs phase variant reference '
           'ns_op ref_ns_op delta_ns delta_pct lo95 hi95').split()


def schedule(cpu, seed, blocks, target, variants):
    if not (0 <= cpu < 1024 and seed >= 0 and 1 <= target <= 144000000):
        raise ValueError('invalid CPU, seed or target pair count')
    if (len(variants) < 3 or variants[:2] != REFS or len(set(variants)) != len(variants)
            or not all(BUILD_NAME.fullmatch(name) for name in variants)):
        raise ValueError('expected base, reset and distinct candidate builds')
    ranks(blocks)
    rng = random.Random(seed)
    for block in range(blocks):
        for depth in rng.sample(DEPTHS, len(DEPTHS)):
            size = 16 * 9 * (24 if depth == 'mixed' else int(depth))
            batches = (target + size - 1) // size
            for order, name in enumerate(rng.sample(variants, len(variants))):
                row = (cpu, seed, blocks, target, ' '.join(variants),
                       block, depth, order, name, batches * size)
                yield row, batches


def collect(args):
    if args.cpu not in os.sched_getaffinity(0):
        raise ValueError('CPU unavailable')
    cmd = ['taskset', '--cpu-list', str(args.cpu), args.work / 'operation/run', '--run']
    with subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True,
                          env={'PATH': '/usr/bin:/bin'}) as process:
        variants = tuple(process.stdout.readline().strip().split(','))
        writer = csv.writer(sys.stdout)
        writer.writerow(RAW)
        for row, batches in schedule(args.cpu, args.seed, args.blocks, args.pairs, variants):
            depth, _, name, pairs = row[-4:]
            code = '0' if depth == 'mixed' else depth
            print(variants.index(name), code, batches, file=process.stdin, flush=True)
            result = process.stdout.readline().strip().split(',')
            if (len(result) != 5 or result[:3] != [name, code, str(pairs)]
                    or min(map(int, result[3:])) <= 0):
                raise ValueError(f'invalid isolated result at {row}')
            writer.writerow((*row, *result[3:]))
            sys.stdout.flush()
        process.stdin.close()
        if process.stdout.read() or process.wait():
            raise ValueError('unexpected driver output or failure')


def load(path):
    with path.open(newline='') as fp:
        reader = csv.reader(fp)
        if next(reader, None) != RAW:
            raise ValueError('unexpected header')
        initial = next(reader, [])
        if len(initial) != len(RAW):
            raise ValueError('missing data')
        cpu, seed, blocks, target = map(int, initial[:4])
        variants = tuple(initial[4].split())
        rows = chain([initial], reader)
        data = {}
        for expected, _ in schedule(cpu, seed, blocks, target, variants):
            row = next(rows, [])
            if len(row) != len(RAW) or row[:-2] != list(map(str, expected)):
                raise ValueError(f'unexpected sample or order at {expected}')
            put, get = map(int, row[-2:])
            if min(put, get) <= 0:
                raise ValueError('invalid duration')
            depth, _, name, pairs = expected[-4:]
            for phase, ns in zip(PHASES, (put, get, put + get), strict=True):
                data.setdefault((depth, phase, name), []).append(ns)
            data[depth] = pairs
        if next(rows, None) is not None:
            raise ValueError('unexpected trailing data')
    return (cpu, seed, blocks), variants, data


def summarize(path):
    meta, variants, data = load(path)
    writer = csv.writer(sys.stdout)
    writer.writerow(SUMMARY)
    for depth, phase in product(DEPTHS, PHASES):
        pairs = data[depth]
        for i, name in enumerate(variants):
            for ref in REFS[:i]:
                elapsed = data[depth, phase, name]
                base = data[depth, phase, ref]
                delta = median(a - b for a, b in zip(elapsed, base, strict=True))
                writer.writerow((*meta, depth, pairs, phase, name, ref,
                                 median(elapsed) / pairs, median(base) / pairs, delta / pairs,
                                 *paired(elapsed, base)))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('work', type=Path, nargs='?')
    parser.add_argument('--cpu', type=int, default=2, help='logical CPU, default 2')
    parser.add_argument('--seed', type=int, default=239, help='shuffle seed, default 239')
    parser.add_argument('--blocks', type=int, default=31, help='odd block count, default 31')
    parser.add_argument('--pairs', type=int, default=4000000, help='minimum pairs/sample, default 4000000')
    parser.add_argument('--summarize', type=Path, help='validate raw CSV and compare paired samples')
    args = parser.parse_args()
    if args.summarize:
        summarize(args.summarize)
    elif args.work:
        collect(args)
    else:
        parser.error('supply WORK or --summarize FILE')


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        raise SystemExit(str(error)) from error
