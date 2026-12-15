"""Collect paired tcache measurements or replay a saved raw CSV."""
import argparse
import csv
from itertools import product
import os
from pathlib import Path
import random
from statistics import median
import subprocess
import sys

here = Path(__file__).resolve().parent
sys.path.insert(0, str(here.parent / 'benchmarks'))
from measure import REFS, paired


VARIANTS = (*REFS, 'combined')
BLOCKS, SEED = 61, 1264
DEPTHS = ('1', '7', 'mixed')
PHASES = ('put', 'get', 'pair')
RAW = 'cpu seed block depth order variant pairs put_ns get_ns'.split()
# driver.c sweeps 64 bins and 12,000 measured rounds at each depth.
PAIRS = {'1': 64 * 12000, '7': 64 * 7 * 12000,
         'mixed': sum(1 + (i * 11) % 7 for i in range(64)) * 12000}


def schedule():
    rng = random.Random(SEED)
    for block in range(BLOCKS):
        for depth in rng.sample(DEPTHS, len(DEPTHS)):
            for order, name in enumerate(rng.sample(VARIANTS, len(VARIANTS))):
                yield block, depth, order, name


def collect(cpu):
    if cpu not in os.sched_getaffinity(0):
        raise ValueError('choose an available CPU')
    os.sched_setaffinity(0, {cpu})
    data = {}
    with open('raw.csv', 'w', newline='') as fp:
        writer = csv.writer(fp)
        writer.writerow(RAW)
        for block, depth, order, name in schedule():
            cmd = [f'model/{name}/run', '0' if depth == 'mixed' else depth]
            line = subprocess.check_output(cmd, text=True, timeout=30, env={})
            pairs, put, get = map(int, line.split(','))
            if pairs != PAIRS[depth] or min(put, get) <= 0:
                raise ValueError(f'invalid sample at {block} {depth} {name}')
            writer.writerow((cpu, SEED, block, depth, order, name, pairs, put, get))
            data[depth, name, block] = put, get, put + get
            if order == len(VARIANTS) - 1:
                fp.flush()
    return data


def load(path):
    data = {}
    cpu = None
    with path.open(newline='') as fp:
        rows = csv.reader(fp)
        if next(rows, None) != RAW:
            raise ValueError('invalid tcache CSV header')
        for block, depth, order, name in schedule():
            row = next(rows, [])
            if len(row) != len(RAW):
                raise ValueError(f'missing or malformed sample in block {block}')
            if cpu is None:
                cpu = int(row[0])
                if cpu < 0:
                    raise ValueError('invalid CPU')
            meta = (cpu, SEED, block, depth, order, name, PAIRS[depth])
            if row[:-2] != list(map(str, meta)):
                raise ValueError(f'unexpected metadata or execution order at {meta}')
            put, get = map(int, row[-2:])
            if min(put, get) <= 0:
                raise ValueError(f'invalid duration at {meta}')
            data[depth, name, block] = put, get, put + get
        if next(rows, None) is not None:
            raise ValueError('unexpected trailing rows')
    return cpu, data


def summarize(cpu, data):
    out = csv.writer(sys.stdout)
    out.writerow(('cpu seed blocks depth pairs phase variant reference '
                  'ns_op ref_ns_op delta_ns delta_pct lo95 hi95').split())
    comparisons = [(v, r) for i, v in enumerate(VARIANTS) for r in REFS[:i]]
    for depth, (i, phase) in product(DEPTHS, enumerate(PHASES)):
        pairs = PAIRS[depth]
        times = {v: [data[depth, v, b][i] for b in range(BLOCKS)] for v in VARIANTS}
        for v, ref in comparisons:
            a, b = times[v], times[ref]
            diff = median(x - y for x, y in zip(a, b, strict=True))
            out.writerow((cpu, SEED, BLOCKS, depth, pairs, phase, v, ref,
                          median(a) / pairs, median(b) / pairs, diff / pairs, *paired(a, b)))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument('cpu', type=int, nargs='?', help='logical CPU for collection')
    mode.add_argument('--summarize', type=Path, metavar='FILE', help='validate and replay raw CSV')
    args = parser.parse_args()
    try:
        if args.summarize:
            summarize(*load(args.summarize))
        else:
            summarize(args.cpu, collect(args.cpu))
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        raise SystemExit(str(error)) from error
