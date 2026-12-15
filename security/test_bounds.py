"""Regression checks for confidence ceilings and the validation cohort."""
import csv
import math
import unittest
from pathlib import Path

if __package__:
    from . import bounds as b
else:
    import bounds as b


class Bounds(unittest.TestCase):
    def test_upper(self):
        self.assertEqual(b.upper(1, 128), 1)
        self.assertAlmostEqual(b.upper(0, 128), 1 - b.ALPHA ** (1 / 128))
        for r in (1 / 16, .2, .46, .91):
            u = b.upper(r, 1024)
            self.assertGreater(u, r)
            self.assertLess(u, b.upper(r, 128))
            self.assertAlmostEqual(1024 * b.kl(r, u), -math.log(b.ALPHA))
        for r, n in ((-0.1, 128), (1.1, 128), (0, 0)):
            with self.assertRaises(ValueError):
                b.upper(r, n)

    def test_top(self):
        self.assertEqual(b.top((1, 3, 2), 2), 5 / 6)
        self.assertEqual(b.top((4, 5, 1), 5), 1)
        for counts, k in (((0, 0), 1), ((1, -1), 1), ((1, 2), 0)):
            with self.assertRaises(ValueError):
                b.top(counts, k)

    def test_uniformity(self):
        self.assertEqual(b.uniform_p_upper((64,) * 16), 1)
        self.assertEqual(b.uniform_p_upper((1024,) + (0,) * 15), 0.000001)
        for invalid in ((64,) * 15, (0,) * 16, (-1, 1025) + (0,) * 14):
            with self.assertRaises(ValueError):
                b.uniform_p_upper(invalid)
        for build, group, counts in b.cohort():
            expected = {'plaincombined': .000541, 'combined': .001271}
            self.assertEqual(b.uniform_p_upper(counts),
                             expected[build] if group == 'tcache' else 1)

    def test_validation(self):
        groups = tuple(b.cohort())
        self.assertEqual(len(groups), 6)
        for _, group, counts in groups:
            self.assertEqual(len(counts), 16)
            self.assertEqual(sum(counts), 1024 * (5 if group == 'tcache' else 1))
        self.assertEqual(b.ALPHA, .05 / 24)
        self.assertIn('| `combined` | tcache |', b.report())

    def test_tcache_by_role(self):
        here = Path(__file__).parent
        with (here / 'role-counts.csv').open(newline='') as stream:
            rows = list(csv.DictReader(stream))
        self.assertEqual(len(rows), 64)
        report = (here / 'README.md').read_text()
        for guard in ('default', '64 KiB'):
            for build in b.BUILDS:
                sample = [row for row in rows
                          if row['guard'] == guard and row['build'] == build]
                self.assertEqual([int(row['pooled_rank']) for row in sample],
                                 list(range(1, 17)))
                main = [int(row['main']) for row in sample]
                workers = [int(row['workers']) for row in sample]
                pooled = [x + y for x, y in zip(main, workers, strict=True)]
                self.assertEqual(pooled, sorted(pooled, reverse=True))
                cells = []
                for counts, size, ceiling in ((main, 1, 1), (workers, 4, 1e-6),
                                               (pooled, 5, 0.00012)):
                    self.assertGreater(min(counts), 0)
                    self.assertEqual(sum(counts), size * b.N)
                    r = max(counts) / sum(counts)
                    divergence = r * math.log(16 * r) + (1 - r) * math.log(16 * (1 - r) / 15)
                    bound = min(1, 192 * math.exp(-b.N * divergence))
                    if size == 1:
                        self.assertEqual(bound, 1)
                    else:
                        self.assertLess(bound, ceiling)
                    cells.append(f'{max(counts)} ({r:.2%})')
                self.assertIn(f'| {guard} | `{build}` | ' + ' | '.join(cells) + ' |', report)


if __name__ == '__main__':
    unittest.main()
