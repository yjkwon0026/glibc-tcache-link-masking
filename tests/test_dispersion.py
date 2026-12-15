import unittest
from security.dispersion import upper, summarize


class Dispersion(unittest.TestCase):
    def test_one_sided(self):
        self.assertAlmostEqual(upper(0, 10), 1 - .05**.1)
        self.assertEqual(upper(10, 10), 1)
        self.assertAlmostEqual(upper(1, 2), .95**.5)

    def test_uniform(self):
        r = summarize([32]*256)
        self.assertEqual(r["h"], 8)
        self.assertEqual(r["hmin"], 8)
        self.assertGreater(r["min_lower95"], 6)
        self.assertLess(r["min_lower95"], 8)

    def test_constant(self):
        r = summarize([8192]+[0]*255)
        self.assertEqual(r["h"], 0)
        self.assertEqual(r["min_lower95"], 0)

    def test_invalid(self):
        for counts in ([], [0]*256, [32.0]*256, [32]*254+[-1,65]):
            with self.assertRaises(ValueError):
                summarize(counts)

    def test_histogram_discards_order(self):
        from pathlib import Path
        from unittest.mock import patch
        from security import dispersion
        with patch.object(Path, 'read_text', return_value='2'), \
             patch.object(dispersion.subprocess, 'run'), \
             patch.object(dispersion.subprocess, 'check_output',
                          side_effect=[b'\x07', b'\x02', b'\x02', b'\x07']*2048):
            self.assertEqual(dispersion.collect(Path('.')), [4096,4096] + [0]*254)

    def test_randomization_required(self):
        from pathlib import Path
        from unittest.mock import patch
        from security import dispersion
        with patch.object(Path, 'read_text', return_value='0'), self.assertRaises(RuntimeError):
            dispersion.collect(Path('.'))
