"""Regression checks for confidence ceilings and the validation cohort."""
import math
import unittest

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

    def test_validation(self):
        groups = tuple(b.cohort())
        self.assertEqual(len(groups), 6)
        for _, group, counts in groups:
            self.assertEqual(len(counts), 16)
            self.assertEqual(sum(counts), 1024 * (5 if group == 'tcache' else 1))
        self.assertEqual(b.ALPHA, .05 / 24)
        self.assertIn('| `combined` | tcache |', b.report())


if __name__ == '__main__':
    unittest.main()
