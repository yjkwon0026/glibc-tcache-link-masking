"""Exercise the measurement protocol using mock times only."""
import csv
import io
import itertools
import os
import subprocess
import sys
from contextlib import redirect_stdout
from pathlib import Path
from statistics import median
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'benchmarks'))
import measure as m


def run_cli(*args):
    out = io.StringIO(newline='')
    with redirect_stdout(out):
        m.main([str(a) for a in args])
    return out.getvalue()


def fake_run(args, *, env, text, timeout):
    assert text and timeout > 0
    assert Path(args[0]).name == 'ld.so'
    assert args[1] == '--library-path'
    assert Path(args[0]).parent == Path(args[2])
    assert Path(args[3]).name == 'bench'
    pairs = m.PAIRS[args[4]] * len(args[5:])
    ns = {'base': 100, 'reset': 105, 'candidate': 106, 'slower': 107}[Path(args[2]).name]
    return f'{pairs},{ns * pairs},{ns * pairs * 3}\n'


class TestMeasure(unittest.TestCase):
    def setUp(self):
        t = TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.root = Path(t.name)
        for name in ('bench', 'offset/bench', *(f'{v}/{f}' for v in
                     ('base', 'reset', 'candidate', 'slower') for f in ('ld.so', 'libc.so.6'))):
            path = self.root / name
            path.parent.mkdir(exist_ok=True)
            path.touch(mode=0o755)
        self.raw = self.root / 'raw.csv'
        self.summary = self.root / 'summary.csv'
        p = patch.object(os, 'sched_getaffinity', return_value={2, 4, 6, 8})
        p.start()
        self.addCleanup(p.stop)
        p = patch.object(m.subprocess, 'check_output', side_effect=fake_run)
        self.mock = p.start()
        self.addCleanup(p.stop)

    def collect(self, *extra):
        return run_cli('collect', self.root, 'candidate', 'slower', '--blocks', 3, *extra)

    def test_protocol(self):
        rows = self.collect()
        data = list(csv.DictReader(io.StringIO(rows)))
        self.assertEqual(len(data), 4 * 3 * 2 * 2 * 2 * 10)
        self.assertEqual(len({row['seed'] for row in data}), 8)
        for row, call in zip(data, self.mock.call_args_list, strict=True):
            cmd = call.args[0]
            self.assertEqual(Path(cmd[2]).name, row['variant'])
            self.assertEqual(cmd[5:], ['2','4','6','8'][:int(row['threads'])])
            self.assertEqual(Path(cmd[3]).parent.name == 'offset', row['layout'] == '16')
            tunable = call.kwargs['env'].get('GLIBC_TUNABLES')
            self.assertEqual(tunable, 'glibc.malloc.tcache_count=0' if row['panel'] == 'fastbin' else None)
        self.raw.write_text(rows)
        summary = run_cli('summarize', self.raw)
        records = list(csv.DictReader(io.StringIO(summary)))
        self.assertEqual(len(records), 80 * 5)
        self.assertEqual({(r['variant'],r['reference']) for r in records},
                         {('reset','base'), ('candidate','base'), ('candidate','reset'),
                          ('slower','base'), ('slower','reset')})
        for row in records:
            if row['reference'] == 'base':
                pct = {'candidate':6, 'reset':5, 'slower':7}[row['variant']]
                for col in ('delta_pct', 'lo95', 'hi95', 'tsc_delta_pct'):
                    self.assertEqual(float(row[col]), pct)
        self.summary.write_text(summary)
        report = run_cli('report', self.summary)
        self.assertIn('# glibc 2.39 allocation and deallocation times', report)
        self.assertIn('| Arena limit | Setting | Comparison |', report)
        self.assertIn('| Caller offset (B) | Workload | Threads | Median [95% CI] |', report)
        self.assertIn('80/80', report)
        self.assertIn('0/80', report)
        self.assertIn('**+7.000', report)
        self.assertNotIn('**+6.000', report)

    def test_subset_and_join(self):
        args = ('--rounds', 1, '--layouts', 16, '--modes', 'burst', '--threads', 4)
        self.raw.write_text(self.collect(*args, '--panels', 'default'))
        other = self.root / 'direct.csv'
        other.write_text(self.collect(*args, '--panels', 'fastbin'))
        joined = run_cli('summarize', self.raw, other)
        self.assertEqual(len(joined.splitlines()), 11)
        self.assertIn('15999984', self.raw.read_text())
        with self.assertRaises(ValueError):
            run_cli('summarize', self.raw, self.raw)

    def test_shared_arena_separate_totals(self):
        args = ('--rounds', 1, '--layouts', 0, '--modes', 'overflow', '--threads', 4)
        self.raw.write_text(self.collect(*args, '--arena-max', 1))
        self.assertEqual({call.kwargs['env']['GLIBC_TUNABLES'] for call in self.mock.call_args_list},
                         {'glibc.malloc.arena_max=1',
                          'glibc.malloc.tcache_count=0:glibc.malloc.arena_max=1'})
        other = self.root / 'default.csv'
        other.write_text(self.collect(*args))
        self.summary.write_text(run_cli('summarize', self.raw, other))
        report = run_cli('report', self.summary)
        for arena in ('0', '1'):
            self.assertIn(f'| {arena} | Overall | candidate/base | 2/2 | 0/2 |', report)
        other.write_text(self.collect(*args, '--blocks', 5))
        with self.assertRaisesRegex(ValueError, 'incompatible'):
            run_cli('summarize', self.raw, other)

    def test_report_rejects_invalid_intervals_and_missing_comparisons(self):
        self.raw.write_text(self.collect('--rounds', 1, '--layouts', 0, '--modes', 'one',
                                         '--panels', 'fastbin'))
        data = list(csv.reader(io.StringIO(run_cli('summarize', self.raw))))
        def changed(field, value):
            modified = [row.copy() for row in data]
            modified[-1][data[0].index(field)] = value
            return modified
        for rows in ([], data[:1], data[:-1], data + [data[1]], changed('hi95', 'nan'),
                     changed('panel', 'unknown'), changed('threads', '3'),
                     changed('blocks', '2'), changed('tsc_hi95', 'nan')):
            with self.summary.open('w', newline='') as fp:
                csv.writer(fp).writerows(rows)
            with self.assertRaises(ValueError):
                run_cli('report', self.summary)

    def test_invalid_collection(self):
        for args in [('--cpus', 2, 2, 6, 8), ('--cpus', 2, 4, 6, 18),
                     ('--modes', 'one', 'one'), ('--blocks', 0), ('--rounds', 0),
                     ('--cpus', 0, 4, 6, 1024), ('--seed', -1), ('--arena-max', -1),
                     ('--blocks', 2), ('base',), ('../bad',)]:
            with self.subTest(args=args), self.assertRaises(ValueError):
                run_cli('collect', self.root, 'candidate', *args)
        self.mock.side_effect = lambda *a, **kw: '1,1,1'
        with self.assertRaises(ValueError):
            self.collect()
        (self.root / 'candidate/libc.so.6').unlink()
        with self.assertRaises(FileNotFoundError):
            self.collect()

    def test_corrupt_raw(self):
        data = list(csv.reader(io.StringIO(self.collect('--rounds', 1, '--panels', 'fastbin',
                                                       '--modes', 'mixed', '--threads', 1))))
        self.assertEqual(data[1][data[0].index('pairs')], '4003176')
        for rows in (data[:-1], data + [data[-1]], [data[0], data[2], data[1], *data[3:]],
                     [], data[:1], [data[0], data[1][1:]]):
            with self.raw.open('w',newline='') as fp:
                csv.writer(fp).writerows(rows)
            with self.assertRaises(ValueError):
                run_cli('summarize',self.raw)
        for field in ('seed', 'pairs', 'ns', 'tsc', 'block', 'order', 'variant', 'cpus'):
            changed = [r.copy() for r in data]
            changed[2][data[0].index(field)] = '-1'
            with self.raw.open('w',newline='') as fp:
                csv.writer(fp).writerows(changed)
            with self.subTest(field=field), self.assertRaises(ValueError):
                run_cli('summarize',self.raw)

    def test_paired_interval(self):
        x = (20, 40, 80, 160, 320)
        ref = (100, 80, 40, 160, 160)
        values = [100 * (a - b) / b for a, b in zip(x,ref,strict=True)]
        dist = sorted(median(sample) for sample in itertools.product(values, repeat=5))
        expected = (median(values), dist[len(dist) * 25 // 1000], dist[len(dist) * 975 // 1000])
        self.assertEqual(m.paired(x,ref), expected)
        self.assertEqual(m.ranks(9), (1,7))
        self.assertEqual(m.ranks(31), (10,20))
        with self.assertRaises(ValueError):
            m.ranks(2)
        self.assertGreater(m.paired((1060001,)*3, (1000000,)*3)[0], 6)


class TestScript(unittest.TestCase):
    def test_pipeline_with_fake_loader(self):
        cpus = sorted(os.sched_getaffinity(0))[:4]
        if len(cpus) != 4:
            self.skipTest('four logical CPUs required by the CLI')
        with TemporaryDirectory() as temp:
            root = Path(temp)
            (root / 'bench').touch()
            for name, ns in [('base', 100), ('reset', 105), ('candidate', 106)]:
                folder = root / name
                folder.mkdir()
                (folder / 'libc.so.6').touch()
                loader = folder / 'ld.so'
                loader.write_text('#!/bin/sh\n'
                                  'test "$GLIBC_TUNABLES" = glibc.malloc.tcache_count=0 || exit 1\n'
                                  f'echo 4000000,{ns * 4000000},{ns * 12000000}\n')
                loader.chmod(0o700)
            cmd = [sys.executable, '-B', m.__file__]
            raw = root / 'raw.csv'
            summary = root / 'summary.csv'
            raw.write_bytes(subprocess.check_output([
                *cmd, 'collect', root, 'candidate', '--blocks', '1', '--rounds', '1',
                '--modes', 'one', '--layouts', '0', '--threads', '1', '--panels', 'fastbin',
                '--cpus', *map(str, cpus)]))
            summary.write_bytes(subprocess.check_output([*cmd, 'summarize', raw]))
            report = subprocess.check_output([*cmd, 'report', summary], text=True)
            self.assertIn('candidate/base | 1/1 | 0/1 | +6.000%', report)


if __name__ == '__main__':
    unittest.main()
