import math
import unittest
from security import information as info


class InformationTests(unittest.TestCase):
    def test_known_joint_distribution(self):
        # 4 equally-weighted outcomes, 2 labels; one mixed observation.
        r = info.score([(0, 1, 1), (1, 1, 1), (1, 2, 2)])
        self.assertAlmostEqual(r['h_after'], .5)
        self.assertAlmostEqual(r['mutual'], r['h_prior'] - .5)
        self.assertEqual(r['guess'], .75)
        self.assertAlmostEqual(r['min_after'], -math.log2(.75))
        self.assertAlmostEqual(r['min_prior'], -math.log2(.75))

    def test_repeated_pairs_are_merged(self):
        r = info.score([(1, 0, 2), (0, 0, 3), (1, 0, 2)])
        self.assertAlmostEqual(r['guess'], 4/7)
        self.assertEqual(r['mutual'], 0)

    def test_invalid_counts(self):
        for data in ([], [(1, 2, 0)], [(1, 0, -1)], [(1, 1, 1.2)]):
            with self.assertRaises(ValueError):
                info.score(data)

    def test_terminal_and_reduction(self):
        for name, weights in info.priors():
            self.assertEqual(len(weights), 16)
            self.assertEqual(info.evaluate('terminal', 'base', weights)['guess'], 1)
            for variant in ('terminal', 'combined'):
                r = info.evaluate('terminal', variant, weights)
                self.assertEqual(r['guess'], 1/256)
                self.assertEqual(r['min_after'], 8)
                self.assertEqual(r['mutual'], 0)

    def test_nonterminal_does_not_use_null_rule(self):
        for fixture in ('independent', 'coupled', 'same_stride'):
            for a, b in [('base','terminal'), ('variable','combined')]:
                self.assertEqual(info.evaluate(fixture, a, (1,)*16),
                                 info.evaluate(fixture, b, (1,)*16))

    def test_fixed_selector_matches_stock(self):
        for fixture in info.CASES:
            weights = (1,) + (0,)*15
            self.assertEqual(info.evaluate(fixture, 'base', weights),
                             info.evaluate(fixture, 'variable', weights))

    def test_complete(self):
        rows = list(info.report())
        self.assertEqual(len(rows), 28 * len(list(info.priors())))
        for row in rows:
            self.assertLessEqual(row['min_after'], row['min_prior'] + 1e-9)
            self.assertAlmostEqual(row['delta_min'], math.log2(row['ratio']))

    def test_disclosure_is_a_refinement(self):
        for row in info.report():
            self.assertGreaterEqual(row["hidden_gain"], -1e-12)
            self.assertLessEqual(row["hidden_gain"], 4+1e-12)
            self.assertAlmostEqual(row["delta_min"], row["hidden_gain"] + row["other_gain"])
            if row["variant"] in ("base", "terminal") or (
                    row["variant"] == "combined" and row["case"] == "terminal"):
                self.assertEqual(row["hidden_gain"], 0)

    def test_page_units_and_nominal_first_shift(self):
        for k in (0, 1, 15):
            masses = tuple(int(i == k) for i in range(16))
            _, word, mass = next(info.model('terminal', masses, False))
            self.assertEqual(word, 2**32 // 2**(12+k))
            self.assertEqual(mass, 1)

    def test_invalid_fixture(self):
        for weights in [(), (-1,)*16, (0,)*16, (1.5,)*16]:
            with self.assertRaises(ValueError):
                info.evaluate("terminal", "base", weights)

    def test_distinct_cohorts(self):
        samples = dict(info.priors())
        self.assertEqual(len(samples), 13)
        for cohort, batches in [('pilot', 1), ('validation', 8)]:
            for build in ('combined', 'plaincombined'):
                for field, n in [('verified_singletons', 640), ('main_arenas', 128),
                                 ('worker_arenas', 128)]:
                    counts = samples[f'{cohort}-{build}-{field}']
                    self.assertEqual(sum(counts), batches*n)
        self.assertEqual(max(samples['validation-combined-verified_singletons']), 519)

    def test_independent_targets_move_in_opposite_directions(self):
        w = dict(info.priors())['pilot-combined-verified_singletons']
        for target in ('page', 'successor'):
            base = info.evaluate('independent', 'base', w, target=target)
            self.assertEqual(base['guess'], 1/16)
        r = info.evaluate('independent', 'combined', w, target='successor')
        self.assertAlmostEqual(r['guess'], .6021, places=4)
        self.assertAlmostEqual(r['min_after'], .732, places=3)
        self.assertLess(info.evaluate('independent', 'combined', w)['guess'], 1/16)
        uniform = info.evaluate('independent', 'combined', (1,)*16, target='successor')
        self.assertAlmostEqual(uniform['guess'], .5586, places=4)
        fresh = dict(info.priors())['validation-combined-verified_singletons']
        result = info.evaluate('independent', 'combined', fresh, target='successor')
        self.assertAlmostEqual(result['guess'], .57134, places=5)
        self.assertAlmostEqual(result['min_after'] - 4, -3.192, places=3)
        self.assertEqual(info.evaluate('independent', 'combined', w)['guess'],
                         info.evaluate('independent', 'combined', w, disclose=True)['guess'])

    def test_no_successor_at_terminal(self):
        with self.assertRaises(ValueError):
            info.evaluate('terminal', 'combined', (1,)*16, target='successor')

    def test_equal_stride_sensitivity(self):
        w = dict(info.priors())['pilot-combined-verified_singletons']
        p = info.evaluate('same_stride', 'combined', w)
        self.assertAlmostEqual(p['guess'], .92246, places=5)
        self.assertEqual(p, info.evaluate('same_stride', 'combined', w, target='successor'))

    def test_uniform_page_truncation(self):
        for k in range(4, 16):
            weights = tuple(int(i == k) for i in range(16))
            r = info.evaluate('independent', 'variable', weights)
            self.assertEqual(r['mutual'] == 0, k >= 8)
            self.assertEqual(info.evaluate('independent', 'variable', weights,
                                           target='successor')['guess'], 1)
