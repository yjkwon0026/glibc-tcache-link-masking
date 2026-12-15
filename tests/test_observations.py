"""Recheck the finite example, paired role histograms and request counts."""
from collections import Counter
import csv
from itertools import product
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
REPORT = ROOT / 'results/observations.md'


class Observations(unittest.TestCase):
    def test_equal_marginals(self):
        # Each cell is one equally likely (label, independent draw) pair.
        for question, support in (('independent draw', (16, 16)), ('label', (1, 15))):
            counts = {True: Counter(), False: Counter()}
            for label, draw in product(range(16), repeat=2):
                flag = (label if question == 'label' else draw) == 0
                counts[flag][label] += 1
            yes, no = counts[True], counts[False]
            self.assertEqual(yes + no, Counter({k: 16 for k in range(16)}))
            self.assertEqual((yes.total(), no.total()), (16, 240))
            self.assertEqual((len(yes), len(no)), support)
            self.assertEqual(len(set(yes.values())), 1)
            self.assertEqual(len(set(no.values())), 1)
            self.assertIn(f'| Is the {question} zero? | {yes.total()} | {no.total()} | '
                          f'{len(yes)} | {len(no)} |', REPORT.read_text())

    def test_role_distances(self):
        with (ROOT / 'security/role-counts.csv').open(newline='') as stream:
            rows = list(csv.DictReader(stream))
        self.assertEqual(len(rows), 64)
        lines = []
        for guard, build in product(('default', '64 KiB'), ('plaincombined', 'combined')):
            group = [r for r in rows if (r['guard'], r['build']) == (guard, build)]
            self.assertEqual(sorted(int(r['pooled_rank']) for r in group), list(range(1, 17)))
            main = [int(r['main']) for r in group]
            workers = [int(r['workers']) for r in group]
            self.assertEqual((sum(main), sum(workers)), (1024, 4096))
            distance = sum(abs(4 * m - w) for m, w in zip(main, workers, strict=True)) / 8192
            lines.append(f'| {guard} | `{build}` | {distance:.2%} |')
        report = REPORT.read_text()
        for line in lines:
            self.assertIn(line, report)

    def test_mixed_trace(self):
        # Count requests, weighting each of the repeated trace slots by batch depth.
        state = 1234567
        small = total = 0
        loops, remainder = divmod(4_000_000 // 4, 4096)
        for slot in range(4096):
            state = (1664525 * state + 1013904223) % (1 << 32)
            size = 16 * (1 + ((state >> 8) % 64))
            requests = (1 + state % 7) * (loops + (slot < remainder))
            total += requests
            if size <= 120:
                small += requests
        self.assertEqual((small, total - small, total), (461391, 3541785, 4003176))
        self.assertIn(f'{total - small:,} larger requests', REPORT.read_text())
        with (ROOT / 'results/raw.csv').open(newline='') as stream:
            runs = [r for r in csv.DictReader(stream) if r['mode'] == 'mixed']
        self.assertEqual(len(runs), 1488)
        for run in runs:
            self.assertEqual(int(run['pairs']), total * int(run['threads']))
        self.assertIn(f'{small:,} of {total:,} requests per worker ({small / total:.2%})',
                      (ROOT / 'README.md').read_text())


if __name__ == '__main__':
    unittest.main()
