"""GDB assertions on allocator-owned state after a one-entry warm-up."""
import collections
import csv
import gdb
import os


def inspect():
    main = gdb.selected_thread()
    threads = gdb.selected_inferior().threads()
    if len(threads) != 5:
        raise RuntimeError("expected main plus four workers")
    shifts = []
    paired = os.environ.get('TCACHE_SLOT') == '1'
    cache = 'tcache_slot.cache' if paired else 'tcache'
    for thread in threads:
        thread.switch()
        slot = int(gdb.parse_and_eval(f'(unsigned long)&{cache}'))
        expected = 12 + (slot.to_bytes(8, 'little')[1] >> 4)
        actual = int(gdb.parse_and_eval(f'{cache}->shift'))
        if actual != expected:
            raise RuntimeError('cached shift mismatch')
        if paired and (slot != int(gdb.parse_and_eval('(unsigned long)&tcache_slot'))
                       or int(gdb.parse_and_eval('tcache_slot.shift')) != expected):
            raise RuntimeError('TLS pointer offset or mirror mismatch')
        # A 64-byte request on this x86-64 glibc build uses bin 3.
        if not gdb.parse_and_eval(f'{cache}->counts[3] == 1 && {cache}->entries[3] != 0'):
            raise RuntimeError('expected exactly one cached entry')
        if not gdb.parse_and_eval(f'{cache}->entries[3]->next == 0'):
            raise RuntimeError('terminal link must be NULL')
        shifts.append(actual)
    main.switch()
    return shifts


def run():
    for option in ('debuginfod enabled off', 'disable-randomization off',
                   'pagination off', 'print thread-events off', 'confirm off'):
        gdb.execute('set ' + option)
    gdb.execute('set environment GLIBC_TUNABLES glibc.malloc.tcache_count=1')
    gdb.execute('set args default')
    gdb.Breakpoint('sample_ready', internal=True)
    counts = collections.Counter()
    for _ in range(128):
        gdb.execute('run', to_string=True)
        counts.update(inspect())
        gdb.execute('continue', to_string=True)
        if int(gdb.parse_and_eval('$_exitcode')) != 0:
            raise RuntimeError('thread cleanup failed')
    with open(os.environ['REPORT'], 'w', newline='') as f:
        out = csv.writer(f, lineterminator='\n')
        out.writerow(('shift', 'verified_singletons'))
        out.writerows((i,counts[i]) for i in range(12,28))


try:
    run()
except Exception as exc:
    print('verification failed:', exc)
    gdb.execute('quit 1')
