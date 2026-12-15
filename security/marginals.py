"""Describe recorded shift histograms. No conditioning or independence assumptions."""
import csv
from math import fsum, log2
from pathlib import Path

RESULTS = Path(__file__).resolve().parents[1] / 'results'
RUNS = 128
THREADS = 5
NONEMPTY_CHECKPOINTS = 6  # tests/inspect_gdb.py DEPTHS


def statistics(counts):
    n = sum(counts)
    if n <= 0 or min(counts) < 0:
        raise ValueError('expected nonnegative frequencies with a positive total')
    probabilities = tuple(c / n for c in counts if c)
    shannon = fsum(p * log2(1 / p) for p in probabilities)
    return n, len(probabilities), max(counts), shannon, log2(n / max(counts))


def read_counts(stream, columns):
    reader = csv.DictReader(stream, strict=True)
    fields = reader.fieldnames or ()
    keys = ('shift', *columns)
    if len(set(fields)) != len(fields) or not set(keys).issubset(fields):
        raise ValueError('missing or duplicate histogram column')
    rows = tuple(reader)
    for row in rows:
        if None in row or None in row.values() or not all(row[k].isdecimal() for k in keys):
            raise ValueError(f'invalid histogram row {row}')
    if tuple(int(row['shift']) for row in rows) != tuple(range(12, 28)):
        raise ValueError('expected shifts 12 through 27 once each in order')
    return tuple(tuple(int(row[k]) for row in rows) for k in columns)


def singleton_counts(stream):
    counts, = read_counts(stream, ('verified_singletons',))
    if sum(counts) != RUNS * THREADS:
        raise ValueError('unexpected number of tcache checks')
    return counts


def arena_counts(stream):
    main, worker, checks = read_counts(stream, ('main_arenas', 'worker_arenas', 'null_checks'))
    if sum(main) != RUNS or sum(worker) != RUNS:
        raise ValueError('unexpected number of arenas')
    if any(z != NONEMPTY_CHECKPOINTS * (a + b) for a, b, z in zip(main, worker, checks)):
        raise ValueError('fastbin NULL check counts do not match the fixture')
    return main, worker, sum(checks)


def report():
    table = ['| Build | Group | Samples | Distinct | Peak | H(S) | H∞(S) |',
             '|---|---|---:|---:|---:|---:|---:|']
    checks = ['| Build | tcache NULL checks | fastbin NULL checks |',
              '|---|---:|---:|']
    for build in ('plaincombined', 'combined'):
        with (RESULTS / f'singletons-{build}.csv').open(newline='') as stream:
            tcache = singleton_counts(stream)
        with (RESULTS / f'inspect-{build}.csv').open(newline='') as stream:
            main, worker, nulls = arena_counts(stream)
        for group, counts in (('tcache', tcache), ('main', main), ('worker', worker)):
            n, support, peak, h, hmin = statistics(counts)
            table.append(f'| `{build}` | {group} | {n} | {support} | {peak}/{n} | '
                         f'{h:.3f} | {hmin:.3f} |')
        checks.append(f'| `{build}` | {sum(tcache)} | {nulls} |')
    return '\n'.join((*table, '', *checks))


if __name__ == '__main__':
    print(report())
