"""Verify one fastbin in the main and worker arenas on private x86-64 builds."""
import collections
import csv
import gdb
import os

DEPTHS = (0, 1, 2, 3, 2, 1, 0, 3, 0)
BIN = 3  # malloc(64) on the x86-64 build


def check(ok, message):
    if not ok:
        raise ValueError(message)


def number(expr):
    return int(gdb.parse_and_eval(expr))


def inspect(worker, totals):
    arena = gdb.parse_and_eval('thread_arena')
    check(bool(number('thread_arena != &main_arena')) == worker, 'unexpected arena')
    layout = arena.type.strip_typedefs().target().strip_typedefs()
    fields = {field.name: field.bitpos // 8 for field in layout.fields()}
    check('fastbin_shift' in fields, 'missing arena shift')
    shift = int(arena['fastbin_shift'])
    check(12 <= shift <= 27, 'arena shift outside 12..27')
    expected_shift = 12 + ((int(arena) >> 26) & 15)
    check(shift == expected_shift, 'wrong shift for arena')
    tail = 'fastbin_tail' in fields
    totals[shift, worker] += 1
    nodes = [number(f'(unsigned long)live[{i}]') - 16 for i in range(3)]
    check(len(set(nodes)) == 3 and all(n > 0 and n % 16 == 0 for n in nodes),
          'expected three aligned live chunks')
    tag = int(os.environ.get('TERMINAL_TAG', '-1'))
    check(tag in (-1, 1, 15), 'unknown head tag')
    for phase, depth in enumerate(DEPTHS):
        check(number('stage') == phase, 'incorrect checkpoint')
        check(number('thread_arena') == int(arena), 'arena changed')
        check(number('thread_arena->fastbin_shift') == shift, 'shift changed')
        head = number(f'thread_arena->fastbinsY[{BIN}]')
        expected = nodes[depth - 1] if depth else 0
        check(head == (expected + tag * int(not tail and depth == 1)), 'unexpected head')
        if tail:
            actual = number(f'thread_arena->fastbin_tail[{BIN}]')
            check(actual == (nodes[0] if depth else 0), 'unexpected tail')
        if 4 <= phase <= 6:
            check(number(f'(unsigned long)live[{depth}]') == nodes[depth] + 16,
                  'allocation did not return the expected head')
        for index in range(depth):
            fd = nodes[index] + 16
            stored = number(f'*(unsigned long *){fd}')
            if index == 0:
                check(stored == 0, 'nonzero terminal field')
            else:
                successor = nodes[index - 1] + tag * int(not tail and index == 1)
                check(stored == ((fd >> shift) ^ successor), 'encoded link mismatch')
        if phase + 1 < len(DEPTHS):
            gdb.execute('continue', to_string=True)
    return fields


def run():
    for option in ('debuginfod enabled off', 'disable-randomization off',
                   'pagination off', 'print thread-events off', 'confirm off'):
        gdb.execute('set ' + option)
    gdb.execute('set environment GLIBC_TUNABLES glibc.malloc.tcache_count=0:glibc.malloc.arena_max=2')
    gdb.Breakpoint('checkpoint', internal=True)
    totals = collections.Counter()
    runs = int(os.environ['RUNS'])
    for _ in range(runs):
        gdb.execute('run', to_string=True)
        for worker in (False, True):
            fields = inspect(worker, totals)
            gdb.execute('continue', to_string=True)
        check(number('$_exitcode') == 0, 'fixture did not exit successfully')
    with open(os.environ['REPORT'], 'w', newline='') as fp:
        out = csv.writer(fp, lineterminator='\n')
        out.writerow(('shift', 'main_arenas', 'worker_arenas', 'checkpoints',
                      'null_checks', 'encoded_checks', 'shift_offset', 'heads_offset', 'tail_offset'))
        for shift in range(12, 28):
            a, b = totals[shift, False], totals[shift, True]
            out.writerow((shift, a, b, (a + b) * len(DEPTHS), (a + b) * sum(d > 0 for d in DEPTHS),
                          (a + b) * sum(max(0, d - 1) for d in DEPTHS),
                          fields['fastbin_shift'], fields['fastbinsY'], fields.get('fastbin_tail', '')))


try:
    run()
except ValueError as exc:
    print('verification failed:', exc)
    gdb.execute('quit 1')
except Exception as exc:
    print('verification failed:', type(exc).__name__)
    gdb.execute('quit 1')
