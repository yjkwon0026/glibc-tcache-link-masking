"""Check all forward stores in the synthetic disclosure experiment."""
import hashlib
from pathlib import Path
import os
import subprocess
import tempfile
import unittest

from security import information

SOURCE = Path(__file__).with_name("fixture_store.c")


def reference(variant):
    h = hashlib.sha256()
    for case in information.CASES:
        weights = (1,)*16 if variant in ('combined', 'variable') else (1,)
        for _, word, _ in information.model(case, weights, False):
            value = 0 if case == 'terminal' and variant in ('combined', 'terminal') else word
            h.update(value.to_bytes(8, 'little'))
    return h.digest()


@unittest.skipUnless(os.getenv("ESL_HEADERS"), "requires the prepared control headers")
class Fixture(unittest.TestCase):
    def test_forward_store(self):
        with tempfile.TemporaryDirectory() as tmp:
            for variant in information.VARIANTS:
                with self.subTest(variant=variant):
                    binary = Path(tmp) / variant
                    headers = Path(os.environ["ESL_HEADERS"]) / variant
                    flags = []
                    if variant in ('variable', 'combined'):
                        flags.append('-DVARIABLE')
                    if variant in ('terminal', 'combined'):
                        flags.append('-DNULL_STORE')
                    subprocess.run(['gcc', '-std=gnu11', '-Wall', '-Wextra', '-Werror', '-O2',
                                    *flags, '-I', headers, SOURCE, '-o', binary], check=True)
                    self.assertEqual(hashlib.sha256(subprocess.check_output([binary])).digest(),
                                     reference(variant))
