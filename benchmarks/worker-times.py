"""Record per-worker elapsed time, thread CPU time and scheduling counters."""
import argparse
import csv
from pathlib import Path
import subprocess
import sys

import measure


def collect(work, cpus, output):
    plan = measure.Plan(1, 61, 59031, 0, ('default',), (0,),
                        ('one', 'burst', 'overflow'), measure.THREADS,
                        tuple(cpus), ('base', 'reset', 'control', 'combined'))
    output.writerow(measure.RUN + ['ns', 'tsc', 'core', 'skew', 'elapsed', 'cpu',
                                   'switches', 'voluntary', 'faults'])
    for group in plan.groups():
        for case in plan.schedule(group):
            mode, n, order, variant = case[-4:]
            lib = work / ('base' if variant == 'control' else variant)
            cmd = [lib / 'ld.so', '--library-path', lib, work / 'probe', mode,
                   *map(str, cpus[:n])]
            text = subprocess.check_output(cmd, text=True, timeout=30,
                                           env={'PATH': '/usr/bin:/bin'})
            head, *workers = text.splitlines()
            _, ns, tsc = measure.check_sample(head.split(','), mode, n)
            rows = [list(map(int, line.split(','))) for line in workers]
            if (len(rows) != n or any(len(row) != 7 for row in rows)
                    or [row[0] for row in rows] != list(cpus[:n])
                    or min(row[1] for row in rows) != 0
                    or max(row[1] + row[2] for row in rows) != ns):
                raise ValueError(f'invalid worker timings for {case}')
            output.writerows((*case, ns, tsc, *row) for row in rows)
            if order == len(plan.variants) - 1:
                sys.stdout.flush()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('work', type=Path)
    parser.add_argument('cpus', nargs=4, type=int)
    args = parser.parse_args()
    collect(args.work.resolve(), args.cpus, csv.writer(sys.stdout))
