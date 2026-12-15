import csv
import io
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'benchmarks'))
import app_share as share


class TestApplicationShare(unittest.TestCase):
    def test_calls(self):
        data = """events: Ir
summary: 92
cfn=__minimal_malloc
calls=7 250
cfn=malloc
calls=15 90
cfn=_int_malloc
calls=23 8
cfn=free
calls=9 80
cfn=malloc
calls=3 89
totals: 92
"""
        self.assertEqual(share.calls(data), (18, 9, 0, 0))
        for bad in ('', data.replace('calls=15', 'calls=X'), data.replace('totals:', 'end:')):
            with self.assertRaises(ValueError):
                share.calls(bad)

    def test_layout(self):
        def symbols(offset):
            return '\n'.join(f'{base+offset:016x} 000000000000000a t {name}'
                             for base, name in [(0, '_int_malloc'), (16, '__libc_malloc'),
                                                (32, '__libc_free')])
        self.assertEqual(share.layout(symbols(0), symbols(4096)), (16, 42))
        for bad in ('', symbols(4096).replace('__libc_free', 'wrong')):
            with self.assertRaises(ValueError):
                share.layout(symbols(0), bad)

    def test_replay(self):
        out = io.StringIO()
        writer = csv.writer(out)
        writer.writerow(share.HEADER)
        for cpu, panel, name, i in share.schedule():
            writer.writerow((cpu, panel, name, i, 8, 6, 2, 1, 1, 20))
        raw = out.getvalue()
        summary = list(share.summarize(io.StringIO(raw)))
        self.assertEqual(len(summary), 12)
        self.assertEqual(summary[0][-1], 5)
        for bad in ('', raw[:-35], raw+raw, raw.replace(',1,20', ',21,20', 1),
                    raw.replace(',1,20', ',0,0', 1)):
            with self.assertRaises(ValueError):
                list(share.summarize(io.StringIO(bad)))

    def test_collection(self):
        import json
        from unittest.mock import patch
        from types import SimpleNamespace

        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        lib = root / 'base'
        lib.mkdir()
        names = ['malloc.os', 'ld.so', 'libc.so.6']
        digest = share.apps.digest(b'fake')
        for name in names:
            (lib / name).write_bytes(b'fake')
        (root / 'builds.sha256').write_text(''.join(f'{digest}  base/{n}\n' for n in names))
        meta = {name: {'output_sha256': digest} for name in share.apps.COMMANDS}
        manifest = json.dumps({'applications': meta, 'panels': share.apps.PANELS})
        for cpu in share.CPUS:
            (root / f'app-{cpu}.json').write_text(manifest)

        def run(cmd, **kwargs):
            if cmd[0] == 'gcc-13':
                return None
            if cmd[0] == '/usr/bin/valgrind':
                (kwargs['cwd'] / 'callgrind').write_text(
                    f'ob={lib}/libc.so.6\ncfn=free\ncalls=3 13\ntotals: 20\n')
                return SimpleNamespace(stdout=b'fake', stderr=b'')
            return SimpleNamespace(stdout=b'fake', stderr=b'2,40\n')

        with patch.object(share, 'REPEATS', 2), \
             patch.object(share.apps, 'preflight', return_value=meta), \
             patch.object(share.subprocess, 'run', side_effect=run), \
             patch.object(share.subprocess, 'check_output', return_value='0000 000a T __libc_malloc'), \
             patch.object(share.os, 'sched_setaffinity') as affinity:
            rows = list(share.collect(root, root))
            self.assertEqual(len(rows), 24)
            self.assertTrue(all(row[-6:] == (0, 3, 0, 0, 2, 40) for row in rows))
            affinity.assert_called_with(0, share.os.sched_getaffinity(0))
            (lib / 'malloc.os').write_bytes(b'unexpected')
            with self.assertRaises(ValueError):
                list(share.collect(root, root))
