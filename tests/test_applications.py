"""Exercise the offline application harness with synthetic times."""
import csv
import io
import json
from contextlib import redirect_stdout
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'benchmarks'))
import applications as a


def cli(*args):
    result = io.StringIO()
    with redirect_stdout(result):
        a.main(list(map(str, args)))
    return result.getvalue()


class Applications(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for v in a.VARIANTS:
            (self.root / v).mkdir()
            for name in ('ld.so', 'libc.so.6'):
                (self.root / v / name).touch()
        self.raw = self.root / 'raw.csv'
        self.meta = self.root / 'meta.json'
        self.args = ('collect', '--work', self.root, '--cpu', '3', '--blocks', '3',
                     '--manifest', self.meta, '--variants', *a.VARIANTS)
        self.time = 0
        self.output_change = False
        self.bad_libc = False
        mocks = [
            patch.object(os, 'sched_getaffinity', return_value={3, 7}),
            patch.object(os, 'sched_setaffinity'),
            patch.object(a, 'perf_counter_ns', side_effect=lambda: self.time),
            patch.object(a.subprocess, 'run', side_effect=self.fake),
            patch.object(a, "COMMANDS", {k: (str(self.root / "base/ld.so"), *cmd[1:])
                                          for k, cmd in a.COMMANDS.items()}),
        ]
        self.attrs = [mock.start() for mock in mocks]
        for mock in mocks:
            self.addCleanup(mock.stop)

    def fake(self, cmd, *, env, **kwargs):
        directory = Path(cmd[0]).parent
        self.assertEqual(cmd[1:3], ['--library-path', directory])
        self.assertIn(env, [{}, {'GLIBC_TUNABLES': 'glibc.malloc.tcache_count=0'}])
        if '--list' in cmd:
            self.assertEqual(len(cmd), 5)
            path = (self.root if self.bad_libc else directory) / 'libc.so.6'
            data = f'\tlibc.so.6 => {path} (0x0101)\n'.encode()
        else:
            self.time += 1000 + 10 * a.VARIANTS.index(directory.name)
            data = b'changed' if self.output_change and directory.name != 'base' else b'ok'
        return subprocess.CompletedProcess(cmd, 0, data, b'')

    def test_matched_summary(self):
        data = cli(*self.args)
        self.raw.write_text(data)
        self.assertEqual(len(data.splitlines()), 1 + 2 * 3 * 3 * len(a.VARIANTS))
        rows = list(csv.DictReader(io.StringIO(cli('summarize', self.raw))))
        expected = 6 * (len(a.VARIANTS) * 2 - 3)
        self.assertEqual(len(rows), expected)
        for row in rows:
            if row['reference'] == 'base':
                for key in ('delta_pct', 'lo95', 'hi95'):
                    self.assertEqual(float(row[key]), a.VARIANTS.index(row['variant']))
        meta = json.loads(self.meta.read_text())
        self.assertEqual(set(meta['applications']), {'gzip', 'sed', 'make'})
        self.assertEqual(set(meta['libraries']), set(a.VARIANTS))
        self.attrs[1].assert_any_call(0, {3})
        self.attrs[1].assert_called_with(0, {3, 7})

    def test_corruption(self):
        rows = list(csv.reader(io.StringIO(cli(*self.args))))
        for changed in (rows[:-1], rows + rows[-1:], rows[:1] + rows[2:4] + rows[1:2] + rows[4:],
                        [rows[0], [*rows[1][:-1], 0], *rows[2:]], [], rows[:1]):
            with self.raw.open('w', newline='') as out:
                csv.writer(out).writerows(changed)
            with self.assertRaises(ValueError):
                cli('summarize', self.raw)

    def test_bad_preflight(self):
        self.bad_libc = True
        with self.assertRaisesRegex(ValueError, 'libc'):
            cli(*self.args)
        self.bad_libc = False
        self.output_change = True
        with self.assertRaisesRegex(ValueError, 'output'):
            cli(*self.args)
        self.assertFalse(self.meta.exists())
        self.attrs[1].assert_called_with(0, {3, 7})

    def test_invalid_config(self):
        for extra in (('--blocks', 2), ('--cpu', 5), ('--variants', 'base', 'reset', '../x'),
                      ('--variants', 'base', 'reset', 'reset'), ('--seed', -1)):
            with self.assertRaises(ValueError):
                cli(*self.args, *extra)
