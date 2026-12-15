"""Separate stock-only allocation call counts and CPU samples for applications.py."""
import argparse
from collections import Counter
import csv
from itertools import product
import json
import os
from pathlib import Path
import random
import re
import subprocess
import sys
from tempfile import TemporaryDirectory

import applications as apps

HERE = Path(__file__).resolve().parent
DATA = HERE.parent / 'results/evaluation'
CPUS = (2, 14)
CELLS = tuple(product(CPUS, apps.PANELS, apps.COMMANDS))
REPEATS = 31
HEADER = 'cpu panel program repeat malloc free calloc realloc inside total'.split()
SUMMARY = 'cpu panel program repeats malloc free calloc realloc inside total sample_pct'.split()


def schedule():
    rng = random.Random(239)
    for i in range(REPEATS):
        for cell in rng.sample(CELLS, len(CELLS)):
            yield (*cell, i)


def layout(obj, linked):
    """Check every text symbol's extent and relocation against linked libc."""
    def symbols(text):
        return {(int(pos, 16), int(size, 16), name)
                for pos, size, name in re.findall(r'^([a-f0-9]+) ([a-f0-9]+) [Tt] (\S+)$', text, re.M)}

    def anchor(items):
        offset, = (p for p, _, name in items if name == '__libc_malloc')
        return offset

    private, libc = symbols(obj), symbols(linked)
    base = anchor(libc) - anchor(private)
    if min(p for p, _, _ in private) != 0 or any(
            (p + base, n, name) not in libc for p, n, name in private):
        raise ValueError('malloc.os and libc text layouts differ')
    return anchor(private), max(p + n for p, n, _ in private)


def calls(text):
    """Count named entry edges in one uncompressed Callgrind profile."""
    if not re.search(r'^totals: \d+\s*$', text, re.M):
        raise ValueError('incomplete Callgrind profile')
    counts = Counter()
    for entry in re.finditer(r'^cfn=(malloc|free|calloc|realloc)\n([^\n]*)', text, re.M):
        edge = re.match(r'calls=(\d+) ', entry[2])
        if not edge:
            raise ValueError('invalid call count')
        counts[entry[1]] += int(edge[1])
    return tuple(counts[name] for name in ('malloc', 'free', 'calloc', 'realloc'))


def prepare(work, cwd, manifests):
    lib = work / 'base'
    hashes = {path: h for h, path in (row.split() for row in
              (manifests / 'builds.sha256').read_text().splitlines())}
    for filename in ('malloc.os', 'ld.so', 'libc.so.6'):
        if apps.digest((lib / filename).read_bytes()) != hashes[f'base/{filename}']:
            raise ValueError(f'unexpected private binary {filename}')
    baseline = apps.preflight(work, ('base',), cwd)
    for cpu in CPUS:
        manifest = json.loads((manifests / f'app-{cpu}.json').read_text())
        if manifest['panels'] != apps.PANELS:
            raise ValueError('application settings changed')
        if manifest['applications'] != json.loads(json.dumps(baseline)):
            raise ValueError('inputs, output, app binaries or dependencies changed')
    offset, length = layout(*(subprocess.check_output(
        ['nm', '-Sn', '--defined-only', lib / name], text=True)
        for name in ('malloc.os', 'libc.so.6')))
    subprocess.run(['gcc-13', '-O2', '-Wall', '-Wextra', '-Werror', '-fPIC', '-shared',
                    f'-DALLOC_OFFSET={offset}', f'-DALLOC_BYTES={length}',
                    HERE / 'app_share.c', '-o', cwd / 'sample.so'], check=True)
    return baseline


def invoke(work, cwd, panel, name, expected, counting):
    lib = work / 'base'
    profile = cwd / 'callgrind'
    command = [lib / 'ld.so', '--library-path', lib]
    if counting:
        command = ['/usr/bin/valgrind', '--quiet', '--tool=callgrind', '--soname-synonyms=somalloc=NONE',
                   '--compress-strings=no', '--compress-pos=no', f'--callgrind-out-file={profile}',
                   *command]
    else:
        command.extend(['--preload', cwd / 'sample.so'])
    result = subprocess.run([*command, *apps.COMMANDS[name]], env=apps.PANELS[panel],
                            input=apps.inputs()[name], capture_output=True, cwd=cwd,
                            check=True, timeout=45)
    if apps.digest(result.stdout) != expected:
        raise ValueError(f'{name} output mismatch')
    if counting and not result.stderr:
        text = profile.read_text()
        profile.unlink()
        if f'ob={lib}/libc.so.6' not in text:
            raise ValueError('unexpected Callgrind libc')
        return calls(text)
    if counting or not re.fullmatch(rb'\d+,\d+\n', result.stderr):
        raise ValueError(f'unexpected profiler output {result.stderr[:160]!r}')
    return tuple(map(int, result.stderr.split(b',')))


def collect(work, manifests):
    original = os.sched_getaffinity(0)
    try:
        with TemporaryDirectory() as tmp:
            cwd = Path(tmp)
            metadata = prepare(work, cwd, manifests)
            counts = {}
            for cpu, panel, name, i in schedule():
                os.sched_setaffinity(0, {cpu})
                expected = metadata[name]['output_sha256']
                args = (work, cwd, panel, name, expected)
                if i == 0:
                    counts[cpu, panel, name] = invoke(*args, True)
                samples = invoke(*args, False)
                yield (cpu, panel, name, i, *counts[cpu, panel, name], *samples)
    finally:
        os.sched_setaffinity(0, original)


def summarize(source):
    raw = csv.reader(source)
    if next(raw, None) != HEADER:
        raise ValueError('invalid raw header')
    data, counts = {}, {}
    for *cell, i in schedule():
        row = next(raw, [])
        if len(row) != len(HEADER) or row[:4] != list(map(str, (*cell, i))):
            raise ValueError('invalid or missing profiling record')
        *calls_per_run, inside, total = map(int, row[4:])
        key = tuple(cell)
        if min(calls_per_run) < 0 or total <= 0 or not 0 <= inside <= total:
            raise ValueError('invalid counts or samples')
        if calls_per_run != counts.setdefault(key, calls_per_run):
            raise ValueError('inconsistent profile counts')
        hits, samples = data.get(key, (0, 0))
        data[key] = hits + inside, samples + total
    if next(raw, None) is not None:
        raise ValueError('trailing records')
    for key in CELLS:
        hits, samples = data[key]
        yield (*key, REPEATS, *counts[key], hits, samples, 100 * hits / samples)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument('--work', type=Path)
    mode.add_argument('--replay', type=Path)
    parser.add_argument('--manifests', type=Path, help="build and application manifests for --work")
    args = parser.parse_args()
    if args.manifests and not args.work:
        parser.error('--manifests requires --work')
    writer = csv.writer(sys.stdout, lineterminator="\n")
    if args.work:
        writer.writerow(HEADER)
        writer.writerows(collect(args.work.resolve(), args.manifests or DATA))
    else:
        with args.replay.open(newline='') as f:
            rows = list(summarize(f))
        writer.writerow(SUMMARY)
        writer.writerows(rows)
