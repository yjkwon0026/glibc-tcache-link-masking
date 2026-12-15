"""Replay saved tcache measurements without invoking the benchmark."""
import csv
from io import StringIO
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest


HERE = Path(__file__).resolve().parent
RESULTS = HERE.parent / 'results'
COMMAND = [sys.executable, '-I', '-B', HERE / 'tcache.py', '--summarize']


class TcacheReplay(unittest.TestCase):
    def test_exact(self):
        for variant in ('tcache', 'refill'):
            with self.subTest(variant=variant):
                raw = RESULTS / f'{variant}-raw.csv'
                output = subprocess.check_output([*COMMAND, raw])
                summary = RESULTS / f'{variant}-summary.csv'
                self.assertEqual(output, summary.read_bytes())

    def test_reject_corruption(self):
        rows = list(csv.reader(StringIO((RESULTS / 'tcache-raw.csv').read_text())))
        with TemporaryDirectory() as directory:
            raw = Path(directory) / 'bad.csv'
            for field in rows[0]:
                changed = [row.copy() for row in rows]
                changed[2][rows[0].index(field)] = '-1'
                with raw.open('w', newline='') as fp:
                    csv.writer(fp).writerows(changed)
                with self.subTest(field=field):
                    p = subprocess.run([*COMMAND, raw], capture_output=True)
                    self.assertNotEqual(p.returncode, 0)
                    self.assertEqual(p.stdout, b'')


if __name__ == '__main__':
    unittest.main()
