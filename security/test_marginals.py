"""Check aggregate statistics, the recorded fixture and the command output."""
import io
import subprocess
import sys
import unittest
from pathlib import Path

if __package__:
    from . import marginals as m
else:
    import marginals as m


class Marginals(unittest.TestCase):
    def test_distribution(self):
        self.assertEqual(m.statistics((1,) * 16), (16, 16, 1, 4.0, 4.0))
        self.assertEqual(m.statistics((0, 7)), (7, 1, 7, 0.0, 0.0))
        n, support, peak, shannon, minimum = m.statistics((1, 3))
        self.assertEqual((n, support, peak), (4, 2, 3))
        self.assertAlmostEqual(shannon, 0.8112781245)
        self.assertAlmostEqual(minimum, 0.4150374993)
        for bad in ((), (0, 0), (2, -1)):
            with self.assertRaises(ValueError):
                m.statistics(bad)

    def test_invalid_histograms(self):
        csv = (m.RESULTS / 'singletons-combined.csv').read_text()
        for bad in ('', csv[:-6], csv.replace('12,35', '13,35'),
                    csv.replace('12,35', '12,-1'), csv.replace('12,35', '12,35,0'),
                    csv.replace('12,35', '12,'), csv.replace('12,35', '12,36')):
            with self.subTest(bad=bad[:45]), self.assertRaises(ValueError):
                m.singleton_counts(io.StringIO(bad))

    def test_invalid_check_count(self):
        csv = (m.RESULTS / 'inspect-combined.csv').read_text()
        with self.assertRaises(ValueError):
            m.arena_counts(io.StringIO(csv.replace('207,138', '207,139')))

    def test_archived_data_and_cli(self):
        report = subprocess.check_output([sys.executable, '-B', str(Path(m.__file__))],
                                         text=True)
        self.assertEqual(report, m.report() + '\n')
        for build, peaks in (('combined', (58, 16, 18)), ('plaincombined', (63, 14, 14))):
            for group, n, peak in zip(('tcache', 'main', 'worker'), (640, 128, 128), peaks):
                self.assertIn(f'| `{build}` | {group} | {n} | 16 | {peak}/{n} |', report)
            self.assertIn(f'| `{build}` | 640 | 1536 |', report)


if __name__ == '__main__':
    unittest.main()
