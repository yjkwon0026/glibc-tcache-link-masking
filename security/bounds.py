"""Simultaneous top-m confidence limits and a separate test of uniform shifts."""
from math import ceil, floor, log, log2, log1p
from pathlib import Path

if __package__:
    from . import marginals as hist
else:
    import marginals as hist

ROOT = Path(__file__).resolve().parent / 'validation'
BATCHES = 8
N = hist.RUNS * BATCHES
SIZES = (1, 2, 4, 8)
BUILDS = ('plaincombined', 'combined')
FAMILY = len(BUILDS) * 3 * len(SIZES)
ALPHA = .05 / FAMILY
GRID = 10000


def kl(r, u):
    """Binary relative entropy, in nats, for 0 <= r <= u < 1."""
    if r == 0:
        return -log1p(-u)
    return r * log(r / u) + (1 - r) * (log1p(-r) - log1p(-u))


def upper(r, n):
    if not (0 <= r <= 1 and n > 0):
        raise ValueError('invalid empirical share or sample size')
    lo, hi = r, 1.0
    for _ in range(60):
        mid = (lo + hi) / 2
        if mid in (lo, hi):
            break
        if n * kl(r, mid) < -log(ALPHA):
            lo = mid
        else:
            hi = mid
    return hi


def top(counts, k):
    if k < 1 or not counts or min(counts) < 0 or not sum(counts):
        raise ValueError('expected positive k and nonnegative counts with positive total')
    return sum(sorted(counts, reverse=True)[:k]) / sum(counts)


def certified(counts, k):
    """Round up and verify exp(-n D(r||u)) <= 1/(20 FAMILY) using integers."""
    d = sum(counts)
    if d not in (N, N * hist.THREADS):
        raise ValueError('wrong cohort size')
    u = ceil(upper(top(counts, k), N) * GRID)
    if u == GRID:
        return u
    a = sum(sorted(counts, reverse=True)[:k])
    b = d - a
    # Raise both sides to d/N (1 or 5), clearing all fractional powers.
    left = (20 * FAMILY) ** (d // N) * (u * d) ** a * ((GRID - u) * d) ** b
    right = (a * GRID) ** a * (b * GRID) ** b
    if u * d < a * GRID or left > right:
        raise ArithmeticError('invalid confidence ceiling')
    return u


def uniform_p_upper(counts):
    """Round the adjusted upper-tail bound up to 1e-6 using integer powers."""
    d = sum(counts)
    if (len(counts) != 16 or d not in (N, N * hist.THREADS)
            or any(type(c) is not int or c < 0 for c in counts)):
        raise ValueError('expected 16 nonnegative validation frequencies')
    a = max(counts)
    b = d - a
    scale = 1_000_000
    multiplicity = 16 * len(BUILDS) * 3
    # Invert u >= 96 exp(-N D(a/d || 1/16)) on a fixed grid.
    # The exponent d/N clears the fractional powers for clustered samples.
    power = d // N
    numerator = (scale * multiplicity) ** power * d ** a * (15 * d) ** b
    denominator = (16 * a) ** a * (16 * b) ** b
    lo, hi = 0, scale
    while hi - lo > 1:
        mid = (lo + hi) // 2
        if mid ** power * denominator >= numerator:
            hi = mid
        else:
            lo = mid
    return hi / scale


def batch(build, i, root):
    with (root / f'singletons-{build}-{i}.csv').open(newline='') as stream:
        tcache = hist.singleton_counts(stream)
    with (root / f'inspect-{build}-{i}.csv').open(newline='') as stream:
        main, worker, _ = hist.arena_counts(stream)
    return tcache, main, worker


def cohort(root=ROOT):
    for build in BUILDS:
        rows = tuple(batch(build, i, root) for i in range(1, BATCHES + 1))
        for group, samples in zip(('tcache', 'main', 'worker'), zip(*rows), strict=True):
            yield build, group, tuple(map(sum, zip(*samples, strict=True)))


def report(root=ROOT):
    lines = ['| Build | Group | Peak | U(1) | U(2) | U(4) | U(8) | H∞ floor |',
             '|---|---|---:|---:|---:|---:|---:|---:|']
    for build, group, counts in cohort(root):
        limits = tuple(certified(counts, k) for k in SIZES)
        cells = ' | '.join(f'{u / GRID:.4f}' for u in limits)
        bits = floor(-1000 * log2(limits[0] / GRID))
        if (2 ** bits) * (limits[0] ** 1000) > GRID ** 1000:
            raise ArithmeticError('invalid entropy floor')
        lines.append(f'| `{build}` | {group} | {max(counts)}/{sum(counts)} | '
                     f'{cells} | {bits / 1000:.3f} |')
    lines.extend(('', '| Build | Group | Adjusted p-value upper bound |', '|---|---|---:|'))
    for build, group, counts in cohort(root):
        lines.append(f'| `{build}` | {group} | {uniform_p_upper(counts):.6f} |')
    return '\n'.join(lines)


if __name__ == '__main__':
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path, nargs='?', default=ROOT)
    print(report(parser.parse_args().directory))
