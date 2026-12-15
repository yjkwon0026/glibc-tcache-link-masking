"""Paired whole-build contrasts for each allocator cell, including interaction."""
import csv
from itertools import chain, product
from pathlib import Path
import sys

import measure

HEADER = 'panel round layout mode threads blocks contrast delta_pct lo95 hi95'.split()


def contrasts(data):
    b, t, v, c = (data[name] for name in ('base', 'terminal', 'variable', 'combined'))
    yield "terminal/base", measure.paired(t, b)
    yield "variable/base", measure.paired(v, b)
    yield "combined/variable", measure.paired(c, v)
    yield "combined/terminal", measure.paired(c, t)
    # Within each block, compare the multiplicative effect of adding one
    # feature in the presence of the other against its standalone effect.
    yield "interaction", measure.paired([x*y for x, y in zip(c, b, strict=True)],
                                        [x*y for x, y in zip(v, t, strict=True)])


def rows(path):
    with path.open(newline='') as fp:
        reader = csv.reader(fp)
        if next(reader, None) != measure.RAW:
            raise ValueError('expected allocator raw CSV')
        initial = next(reader, [])
        plan = measure.Plan.from_row(initial)
        if not {'terminal', 'variable', 'combined'} <= set(plan.variants):
            raise ValueError('missing control build')
        raw = chain((initial,), reader)
        for group in plan.groups():
            data = measure.read_group(raw, plan, group)
            for mode, n in product(plan.modes, plan.thread_set):
                elapsed = {v: [ns for ns, _ in data[mode, n, v]] for v in plan.variants}
                for contrast, interval in contrasts(elapsed):
                    yield (*group[:3], mode, n, plan.blocks, contrast, *interval)
        if next(raw, None) is not None:
            raise ValueError('trailing data')


if __name__ == '__main__':
    result = list(rows(Path(sys.argv[1])))
    writer = csv.writer(sys.stdout)
    writer.writerow(HEADER)
    writer.writerows(result)
