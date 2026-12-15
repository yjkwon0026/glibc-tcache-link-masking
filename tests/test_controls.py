"""ESL_SOURCES should be a private work directory from benchmarks/reproduce.sh."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / 'benchmarks' / 'controls.sh'
SOURCES = os.environ.get('ESL_SOURCES')


class ControlTests(unittest.TestCase):
    def setUp(self):
        workspace = tempfile.TemporaryDirectory()
        self.addCleanup(workspace.cleanup)
        self.work = Path(workspace.name)

    def generate(self):
        return subprocess.run([SCRIPT, self.work], capture_output=True, text=True)

    def test_refuse_other_sources(self):
        for name in ('base', 'combined', 'plaincombined'):
            (self.work / f'{name}.c').write_text('other source')
        self.assertNotEqual(self.generate().returncode, 0)
        for name in ('terminal', 'variable'):
            self.assertFalse((self.work / f'{name}.c').exists())

    @unittest.skipUnless(SOURCES, 'requires ESL_SOURCES for glibc 2.39')
    def test_factor_separation(self):
        for name in ('base', 'combined', 'plaincombined'):
            shutil.copyfile(Path(SOURCES) / f'{name}.c', self.work / f'{name}.c')
        run = self.generate()
        self.assertEqual(run.returncode, 0, run.stderr)
        terminal = (self.work / 'terminal.c').read_text()
        variable = (self.work / 'variable.c').read_text()
        for key in ('fastbin_link (', 'fastbin_next (', 'tcache_head_link (',
                    'tcache_put_link (', 'MALLOC_ALIGN_MASK);\n    }\n  p->fd'):
            self.assertIn(key, terminal)
            self.assertNotIn(key, variable)
        for key in ('TCACHE_SHIFT', 'fastbin_shift', 'tcache->shift',
                    'tcache_tmp->shift', 'SAFE_LINK_USE_SHRX', 'shrx {'):
            self.assertIn(key, variable)
            self.assertNotIn(key, terminal)
        self.assertIn('((size_t) pos) >> 12', terminal)
        self.assertIn('ar_ptr->fastbin_shift', variable)
        self.assertEqual(variable.count('av->fastbin_shift'), 9)
        self.assertIn('tcache_tmp->entries[i] = REVEAL_PTR (e->next, tcache_tmp->shift)', variable)
        self.assertNotEqual(self.generate().returncode, 0)
        self.assertEqual((self.work / 'variable.c').read_text(), variable)
        self.assertEqual((self.work / 'terminal.c').read_text(), terminal)

    @unittest.skipUnless(SOURCES, 'requires ESL_SOURCES for glibc 2.39')
    def test_isolated_controls(self):
        for name in ('base', 'reset', 'combined', 'plaincombined'):
            shutil.copyfile(Path(SOURCES) / f'{name}.c', self.work / f'{name}.c')
        self.assertEqual(self.generate().returncode, 0)
        command = SCRIPT.with_name('isolated_controls.sh')
        run = subprocess.run([command, 'prepare', self.work], capture_output=True, text=True)
        self.assertEqual(run.returncode, 0, run.stderr)
        headers = self.work / 'isolated-controls' / 'headers'
        for v in ('reset', 'terminal', 'combined', 'base', 'variable'):
            source = (headers / v / 'check.c').read_text()
            self.assertEqual('entries[0].next =' in source, v not in ('base', 'variable'))
        self.assertIn('PASS 5 models', run.stdout)
        self.assertEqual(run.stdout.count('counts through 65535'), 5)
        for scope in ('tcache', 'refill', 'fastbin'):
            raw = self.work / f'{scope}.csv'
            raw.write_text('invalid')
            self.assertNotEqual(subprocess.run([command, 'summarize', scope, raw],
                                               capture_output=True).returncode, 0)

    def test_mock_collection_replay(self):
        # Replace the compiled kernels with deterministic, synthetic timings.
        names = ('base', 'reset', 'terminal', 'variable', 'combined')
        directory = self.work / 'isolated-controls'
        for scope in ('tcache', 'refill'):
            for name in names:
                target = directory / scope / 'model' / name / 'run'
                target.parent.mkdir(parents=True)
                target.write_text("""#!/bin/sh
case "$1" in
    1) echo 768000,100,200 ;;
    7) echo 5376000,100,200 ;;
    0) echo 3036000,100,200 ;;
esac
""")
                target.chmod(0o700)
        fast = directory / 'operation' / 'run'
        fast.parent.mkdir()
        fast.write_text("""#!/usr/bin/python3 -I
import sys
names = ('base', 'reset', 'terminal', 'variable', 'combined')
print(','.join(names), flush=True)
for line in sys.stdin:
    index, depth, batches = map(int, line.split())
    pairs = 16 * 9 * (depth or 24) * batches
    print(names[index], depth, pairs, 100, 200, sep=',', flush=True)
""")
        fast.chmod(0o700)
        command = SCRIPT.with_name('isolated_controls.sh')
        out = self.work / 'out'
        cpu = str(min(os.sched_getaffinity(0)))
        run = subprocess.run([command, 'collect', self.work, cpu, out], capture_output=True, text=True)
        self.assertEqual(run.returncode, 0, run.stderr)
        for scope in ('tcache', 'refill', 'fastbin'):
            raw = out / f'{scope}-raw.csv'
            replay = subprocess.check_output([command, 'summarize', scope, raw])
            self.assertEqual(replay, (out / f'{scope}-summary.csv').read_bytes())
            self.assertEqual(len(replay.splitlines()), 121 if scope == 'fastbin' else 91)
            self.assertIn(b'combined,variable,', replay)
        self.assertNotEqual(subprocess.run([command, 'collect', self.work, cpu, out],
                                           capture_output=True).returncode, 0)
