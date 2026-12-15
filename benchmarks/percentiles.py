"""Rebuild the supplementary tables from a complete paired allocator benchmark."""
import argparse
from collections import defaultdict
import csv
from itertools import chain, product
from pathlib import Path
from statistics import median

if __package__:
    from . import measure
else:
    import measure


def tails(values):
    """Nearest-rank p95 and p100, with no interpolation or trimming."""
    ordered = sorted(values)
    if not ordered:
        raise ValueError('no paired measurements')
    return ordered[(95 * len(ordered) - 1) // 100], ordered[-1]


def ratios(data, mode, threads):
    candidate = data[mode, threads, 'combined']
    stock = data[mode, threads, 'base']
    return [100 * (ns - ref) / ref
            for (ns, _), (ref, _) in zip(candidate, stock, strict=True)]


def read(stream):
    rows = csv.reader(stream)
    if next(rows, None) != measure.RAW:
        raise ValueError('expected the measure.py raw header')
    first = next(rows, [])
    plan = measure.Plan.from_row(first)
    if (plan.variants != ('base', 'reset', 'combined') or plan.arena_max != 0
            or set(plan.panels) != set(measure.PANELS)
            or set(plan.modes) != set(measure.PAIRS)
            or set(plan.layouts) != set(measure.LAYOUTS)
            or set(plan.thread_set) != set(measure.THREADS)):
        raise ValueError('expected the full default-arena benchmark matrix')
    rows = chain([first], rows)
    cells, blocks = defaultdict(list), defaultdict(list)
    for group in plan.groups():
        panel = group[0]
        data = measure.read_group(rows, plan, group)
        for mode, threads in product(plan.modes, plan.thread_set):
            changes = ratios(data, mode, threads)
            cells[panel].append(median(changes))
            blocks[panel, mode].extend(changes)
    if next(rows, None) is not None:
        raise ValueError('unexpected trailing rows')
    return cells, blocks


def format_tails(values):
    return ' | '.join(f'{x:+.3f}%' for x in tails(values))


def render(cells, blocks):
    lines = ['| Settings | Medians | p95 | p100 | At most 6% |',
             '|---|---:|---:|---:|---:|']
    default, disabled = cells['default'], cells['fastbin']
    for label, values in [('Default', default), ('Tcache disabled', disabled),
                          ('Both', default + disabled)]:
        passed = sum(v <= 6 for v in values)
        lines.append(f'| {label} | {len(values)} | {format_tails(values)} | {passed} |')
    lines.extend(['', '| Workload | Pairs of runs per setting | Default p95 | Default p100 | Tcache off p95 | Tcache off p100 |',
                  '|---|---:|---:|---:|---:|---:|'])
    for mode in measure.PAIRS:
        a, b = blocks['default', mode], blocks['fastbin', mode]
        lines.append(f'| `{mode}` | {len(a)} | {format_tails(a)} | {format_tails(b)} |')
    return '\n'.join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('raw', type=Path)
    with parser.parse_args().raw.open(newline='') as stream:
        print(render(*read(stream)))


if __name__ == '__main__':
    main()
