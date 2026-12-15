"""Paired end-to-end runs of three applications with private glibc builds.

python3 applications.py collect --work DIR --cpu 2 --manifest meta.json >raw.csv
python3 applications.py summarize raw.csv >summary.csv

The subprocess interval includes startup, input and output. No host environment
is inherited. A separate untimed execution per cell verifies the output. The
same output check is repeated after every timed execution.
"""
import argparse
import csv
from functools import lru_cache
import hashlib
from itertools import chain, product
import json
import os
from pathlib import Path
import platform
import random
from statistics import median
import subprocess
import sys
from tempfile import TemporaryDirectory
from time import perf_counter_ns

from measure import paired, ranks

VARIANTS = ('base', 'reset', 'plaincombined', 'combined', 'terminal', 'variable')
PANELS = {'default': {}, 'fastbin': {'GLIBC_TUNABLES': 'glibc.malloc.tcache_count=0'}}
COMMANDS = {
    'gzip': ('/usr/bin/gzip', '-n', '-6', '-c'),
    'sed': ('/usr/bin/sed', '-E', r's/^id=([0-9]+) route=([^ ]+) code=([0-9]+).*$/\3,\2,\1/'),
    'make': ('/usr/bin/make', '-rR', '-j1', '-n', '-f', '-', 'all'),
}
HEADER = 'blocks seed cpu variants block panel application order variant ns'.split()


@lru_cache(maxsize=1)
def inputs():
    logs = ''.join(f'id={n} route=/items/{n % 521} code={200+n % 7} duration={n*13 % 4001}\n'
                   for n in range(100000)).encode()
    targets = [f'item{n}' for n in range(8500)]
    graph = 'all: ' + ' '.join(targets) + '\ncommon:\n\t@echo shared\n'
    graph += ''.join(f'{name}: common\n\t@echo build $@ from $<\n' for name in targets)
    return {'gzip': logs, 'sed': b''.join(logs.splitlines(True)[:24000]), 'make': graph.encode()}


def schedule(blocks, seed, cpu, variants):
    ranks(blocks)
    if min(cpu, seed) < 0 or len(variants) < 3 or variants[:2] != VARIANTS[:2]:
        raise ValueError('expected nonnegative seed and CPU, base, reset and candidates')
    if len(set(variants)) != len(variants) or not set(variants) <= set(VARIANTS):
        raise ValueError('unknown or repeated builds')
    rng = random.Random(seed)
    cases = list(product(PANELS, COMMANDS))
    for block in range(blocks):
        for panel, name in rng.sample(cases, len(cases)):
            for order, variant in enumerate(rng.sample(variants, len(variants))):
                yield (blocks, seed, cpu, ' '.join(variants), block, panel, name, order, variant)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def libraries(root, variants):
    return {v: {f: digest((root / v / f).read_bytes()) for f in ('libc.so.6', 'ld.so')}
            for v in variants}


def invoke(directory, panel, name, cwd, listing=False):
    command = [directory / 'ld.so', '--library-path', directory]
    if listing:
        command.append('--list')
    request = None if listing else inputs()[name]
    command.extend(COMMANDS[name][:1] if listing else COMMANDS[name])
    start = perf_counter_ns()
    result = subprocess.run(command, env=PANELS[panel], cwd=cwd, check=True, input=request,
                            capture_output=True, timeout=30)
    elapsed = perf_counter_ns() - start
    if result.stderr or not result.stdout:
        raise ValueError(f'{directory.name} {name} unexpected output {result.stderr[:300]!r}')
    return elapsed, result.stdout


def dependencies(directory, panel, name, cwd):
    _, data = invoke(directory, panel, name, cwd, listing=True)
    paths = dict(line.strip().split(' => ', 1) for line in data.decode().splitlines() if ' => ' in line)
    resolved = {key: Path(rest.rsplit(' (', 1)[0]) for key, rest in paths.items()}
    if resolved.get('libc.so.6') != directory / 'libc.so.6':
        raise ValueError(f'{name} did not resolve {directory.name} private libc')
    return {str(path): digest(path.read_bytes()) for soname, path in resolved.items()
            if soname != 'libc.so.6' and not soname.startswith('/')}


def preflight(root, variants, cwd):
    apps = {}
    for name, cmd in COMMANDS.items():
        for panel, v in product(PANELS, variants):
            deps = dependencies(root / v, panel, name, cwd)
            _, output = invoke(root / v, panel, name, cwd)
            info = dict(command=cmd, binary_sha256=digest(Path(cmd[0]).read_bytes()),
                        input_sha256=digest(inputs()[name]), output_sha256=digest(output),
                        input_bytes=len(inputs()[name]), output_bytes=len(output), dependencies=deps)
            if info != apps.setdefault(name, info):
                raise ValueError(f'{panel} {name} {v} output or dependencies differ from base')
    return apps


def collect(args):
    root = args.work.resolve()
    variants = tuple(args.variants)
    plan = schedule(args.blocks, args.seed, args.cpu, variants)
    first = next(plan)
    original = os.sched_getaffinity(0)
    if args.cpu not in original:
        raise ValueError('CPU unavailable')
    libs = libraries(root, variants)
    try:
        os.sched_setaffinity(0, {args.cpu})
        with TemporaryDirectory() as cwd:
            apps = preflight(root, variants, cwd)
            meta = dict(blocks=args.blocks, seed=args.seed, cpu=args.cpu, variants=variants,
                        kernel=platform.release(), machine=platform.machine(), panels=PANELS,
                        libraries=libs, applications=apps, python=platform.python_version())
            args.manifest.write_text(json.dumps(meta, indent=2, sort_keys=True) + '\n')
            out = csv.writer(sys.stdout)
            out.writerow(HEADER)
            for row in chain((first,), plan):
                panel, name, _, variant = row[-4:]
                ns, output = invoke(root / variant, panel, name, cwd)
                if ns <= 0 or digest(output) != apps[name]['output_sha256']:
                    raise ValueError(f'bad time or output for {row}')
                out.writerow((*row, ns))
                if row[-2] == len(variants) - 1:
                    sys.stdout.flush()
            if libraries(root, variants) != libs:
                raise ValueError('private libraries changed during collection')
    finally:
        os.sched_setaffinity(0, original)


def summarize(path):
    data = {}
    with path.open(newline='') as src:
        rows = csv.reader(src)
        if next(rows, None) != HEADER:
            raise ValueError('invalid raw header')
        first = next(rows, [])
        if len(first) != len(HEADER):
            raise ValueError('missing first sample')
        variants = tuple(first[3].split())
        plan = schedule(*map(int, first[:3]), variants)
        samples = chain((first,), rows)
        for case in plan:
            row = next(samples, [])
            if row[:-1] != list(map(str, case)) or int(row[-1]) <= 0:
                raise ValueError(f'invalid or missing sample for {case}')
            data.setdefault((case[5], case[6], case[8]), []).append(int(row[-1]))
        if next(samples, None) is not None:
            raise ValueError('trailing samples')
    writer = csv.writer(sys.stdout)
    writer.writerow('panel application variant reference blocks ms ref_ms delta_pct lo95 hi95'.split())
    for panel, name in product(PANELS, COMMANDS):
        for index, v in enumerate(variants):
            for ref in variants[:min(index, 2)]:
                x, y = data[panel, name, v], data[panel, name, ref]
                writer.writerow((panel, name, v, ref, len(x), median(x)/1e6, median(y)/1e6,
                                 *paired(x, y)))


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='action', required=True)
    run = sub.add_parser('collect')
    run.add_argument('--work', type=Path, required=True)
    run.add_argument('--cpu', type=int, required=True)
    run.add_argument('--manifest', type=Path, required=True)
    run.add_argument('--seed', type=int, default=423019)
    run.add_argument('--blocks', type=int, default=31)
    run.add_argument('--variants', nargs='+', default=VARIANTS[:4])
    sub.add_parser('summarize').add_argument('raw', type=Path)
    args = parser.parse_args(argv)
    if args.action == 'collect':
        collect(args)
    else:
        summarize(args.raw)


if __name__ == '__main__':
    main()
