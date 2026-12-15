"""Aggregate dispersion of the first live object in a private stock fixture."""
import argparse
from collections import Counter
import json
from math import exp, fsum, lgamma, log, log1p, log2
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

SAMPLES = 8192
CLASSES = 256


def upper(m, n):
    """One-sided 95% binomial upper limit, by inversion of the lower tail."""
    if m == n:
        return 1.
    terms = [lgamma(n+1) - lgamma(i+1) - lgamma(n-i+1) for i in range(m+1)]
    low, high = m/n, 1.
    for _ in range(48):
        p = (low+high)/2
        a, b = log(p), log1p(-p)
        cdf = fsum(exp(c + i*a + (n-i)*b) for i, c in enumerate(terms))
        if cdf < .05:
            high = p
        else:
            low = p
    return high


def summarize(counts):
    if (len(counts) != CLASSES or any(type(c) is not int or c < 0 for c in counts)
            or sum(counts) != SAMPLES):
        raise ValueError("expected 8192 samples across 256 classes")
    m = max(counts)
    return dict(n=SAMPLES, peak=m, hmin=log2(SAMPLES/m),
                h=fsum(c/SAMPLES*log2(SAMPLES/c) for c in counts if c),
                min_lower95=-log2(upper(m, SAMPLES)))


def collect(work):
    # One fixed, harmless live allocation. The aggregate retains no labels,
    # ordering, pointers or freed bytes. Only the normal stock prior is sampled.
    private = work.resolve() / 'base'
    if Path('/proc/sys/kernel/randomize_va_space').read_text().strip() != '2':
        raise RuntimeError("fixture expects full address randomization")
    with TemporaryDirectory() as folder:
        program = Path(folder) / 'sample'
        subprocess.run(['gcc-13', '-std=c11', '-O2', '-Wall', '-Wextra', '-Werror',
                        '-fno-builtin', '-x', 'c', '-', '-o', program], check=True, text=True,
                       input="""
#include <stdlib.h>
#include <stdint.h>
#include <stdio.h>
int main(void) {
    void *object = malloc(64);
    if (!object) return 1;
    unsigned char group = (uintptr_t)object / 4096u % 256u;
    free(object);
    return putchar(group) == EOF;
}
""")
        command = [private / 'ld.so', '--library-path', private, program]
        histogram = Counter()
        for _ in range(SAMPLES):
            group, = subprocess.check_output(command, env={}, timeout=5)
            histogram[group] += 1
        return sorted((histogram[i] for i in range(CLASSES)), reverse=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument('--work', type=Path)
    source.add_argument('--replay', type=Path)
    args = parser.parse_args()
    counts = collect(args.work) if args.work else json.loads(args.replay.read_text())['counts']
    print(json.dumps(dict(**summarize(counts), counts=counts), indent=2))
