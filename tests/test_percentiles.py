"""Check nearest-rank tails and replay the release's matched wall times."""
import csv
from hashlib import sha256
import io
from pathlib import Path
from statistics import median
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'benchmarks'))
import measure
import percentiles as p


RESULTS = ROOT / 'results'
RAW = RESULTS / 'raw.csv'


def performance_tables():
    readme = (ROOT / 'README.md').read_text()
    section = readme.split('## Performance against stock glibc 2.39\n')[1].split('\n## ')[0]
    return [part.splitlines() for part in section.split('\n\n') if part.startswith('|')]


class Percentiles(unittest.TestCase):
    def test_rank(self):
        self.assertEqual(p.tails(range(20, 0, -1)), (19, 20))
        self.assertEqual(p.tails(range(21)), (19, 20))
        self.assertEqual(p.tails([-2, -3]), (-2, -2))
        with self.assertRaises(ValueError):
            p.tails([])

    def test_pair_before_aggregation(self):
        data = {('one', 1, 'base'): [(200, 7), (100, 1), (10, 4)],
                ('one', 1, 'combined'): [(180, 4), (101, 99), (15, 3)]}
        self.assertEqual(p.ratios(data, 'one', 1), [-10, 1, 50])
        data['one', 1, 'combined'].pop()
        with self.assertRaises(ValueError):
            p.ratios(data, 'one', 1)

    def test_release(self):
        with RAW.open() as stream:
            cells, blocks = p.read(stream)
        self.assertEqual([len(cells[v]) for v in ('default', 'fastbin')], [40, 40])
        self.assertEqual(len(blocks), 10)
        self.assertEqual({len(v) for v in blocks.values()}, {248})
        self.assertAlmostEqual(p.tails(cells['default'])[1], 6.084, places=3)
        self.assertAlmostEqual(p.tails(cells['fastbin'])[1], 5.735, places=3)
        self.assertAlmostEqual(p.tails(blocks['default', 'burst'])[0], 16.521, places=3)
        self.assertAlmostEqual(p.tails(blocks['default', 'burst'])[1], 39.265, places=3)
        tables = p.render(cells, blocks)
        self.assertIn('| Default | 40 |', tables)
        self.assertIn('| `burst` | 248 |', tables)

    def test_measured_patch(self):
        patch = ROOT / 'glibc-2.39-enhanced-safe-linking.patch'
        self.assertEqual(sha256(patch.read_bytes()).hexdigest(),
                         '36a7fcbeb9f7e334817e384783ed489e7e5b8e935e3468e45f6cb62e8df056fa')

    def test_published_table(self):
        readme = (ROOT / 'README.md').read_text()
        with RAW.open() as stream:
            cells, blocks = p.read(stream)
        supplement = RESULTS / 'percentiles.md'
        self.assertEqual(supplement.read_text(), p.render(cells, blocks) + '\n')
        self.assertIn(f']({supplement.relative_to(ROOT)})', readme)

        summary, _ = performance_tables()
        self.assertEqual(summary[0],
                         '| Setting | Medians | Min | Median | Max | Below 0% | ≤ 5% | ≤ 6% |')
        rows = summary[2:]
        self.assertEqual(len(rows), 3)
        default, disabled = cells['default'], cells['fastbin']
        configurations = [('Default', default), ('Tcache disabled', disabled),
                          ('Overall', default + disabled)]
        for row, (label, values) in zip(rows, configurations, strict=True):
            total = len(values)
            within_five = sum(value <= 5 for value in values)
            within_six = sum(value <= 6 for value in values)
            self.assertEqual(row, f'| {label} | {total} | {min(values):+.3f}% | '
                                  f'{median(values):+.3f}% | {max(values):+.3f}% | '
                                  f'{sum(v < 0 for v in values)} | {within_five}/{total} | '
                                  f'{within_six}/{total} |')

    def test_published_intervals(self):
        records, _ = measure.checked_summary(RESULTS / 'summary.csv')
        labels = {'default': 'Default', 'fastbin': 'Tcache disabled'}
        conditions = {}
        for (arena, panel, round_id, offset, mode, threads), comparisons in records.items():
            self.assertEqual(arena, '0')
            key = (labels[panel], mode, threads, offset)
            conditions.setdefault(key, {})[round_id] = comparisons['combined', 'base']
        self.assertEqual(len(conditions), 40)
        self.assertTrue(all(set(pair) == {'1', '2'} for pair in conditions.values()))

        def estimate(m, lo, hi):
            return f'{m:+.3f} [{lo:+.3f}, {hi:+.3f}]'

        expected = [
            f'| {setting} | `{mode}` | {threads} | {offset} | '
            f'{estimate(*pair["1"])} | {estimate(*pair["2"])} |'
            for (setting, mode, threads, offset), pair in conditions.items()
            if any(hi > 6 for _, _, hi in pair.values())
        ]
        self.assertEqual(len(expected), 4)
        _, intervals = performance_tables()
        self.assertCountEqual(intervals[2:], expected)

    def test_variability_table(self):
        analysis = RESULTS / 'variability.md'
        readme = (ROOT / 'README.md').read_text()
        self.assertIn(f']({analysis.resolve().relative_to(ROOT)})', readme)
        rows = [line for line in analysis.read_text().splitlines() if line.startswith('|')][2:]
        with (RESULTS / 'control-runs.csv').open() as stream:
            runs = {}
            for record in csv.DictReader(stream):
                if record['mode'] == 'burst' and record['threads'] == '4':
                    key = record['round'], record['layout'], record['block']
                    runs.setdefault(key, {})[record['variant']] = int(record['ns'])
        self.assertEqual(len(runs), 124)
        builds = [('Stock (A/A)', 'control'), ('Tcache patch only', 'reset'),
                  ('Combined', 'combined')]
        for row, (label, variant) in zip(rows, builds, strict=True):
            values = [100 * (r[variant] - r['base']) / r['base'] for r in runs.values()]
            self.assertEqual(row, f'| {label} | {len(values)} | {median(values):+.3f}% | '
                                  f'{p.format_tails(values)} |')

    def test_reject_incomplete_or_mismatched_data(self):
        raw = RAW.read_text()
        for data in ('', 'garbage\n', raw.splitlines()[0] + '\n',
                     raw + raw.splitlines()[1] + '\n', raw[:800],
                     raw.replace('base reset combined', 'base reset trial')):
            with self.assertRaises(ValueError):
                p.read(io.StringIO(data))


if __name__ == '__main__':
    unittest.main()
