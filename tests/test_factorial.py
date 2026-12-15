import csv
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'benchmarks'))
import factorial
import measure


class Factorial(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.file = Path(temp.name) / "test.csv"
        plan = measure.Plan(1, 3, 123, 0, ("default",), (16,), ("burst",), (4,),
                            (2, 4, 6, 8), ("base", "reset", "terminal", "variable", "combined"))
        ns = dict(base=100, reset=102, terminal=110, variable=120, combined=132)
        with self.file.open("w", newline="") as f:
            writer = csv.writer(f)
            writer.writerow(measure.RAW)
            for case in plan.schedule(next(plan.groups())):
                # Large block-wide changes must cancel in every contrast.
                value = ns[case[-1]] * (1, 100, 3)[case[4]]
                writer.writerow([*plan.fields(), *case, 4*measure.PAIRS['burst'], value, 2*value])

    def test_paired_interaction(self):
        out = list(factorial.rows(self.file))
        self.assertEqual(len(out), 5)
        self.assertEqual([row[-3:] for row in out], [(10.,)*3, (20.,)*3, (10.,)*3,
                                                     (20.,)*3, (0.,)*3])
        self.assertEqual(out[0][:5], ("default", 1, 16, "burst", 4))

    def test_trailing_and_short(self):
        good = self.file.read_text()
        for invalid in ("", "not raw", good+"extra", good[:good.rindex("\n", 0, -1)]):
            self.file.write_text(invalid)
            with self.assertRaises(ValueError):
                list(factorial.rows(self.file))
