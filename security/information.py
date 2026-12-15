"""Exact finite experiments on abstract normal stores. No process data or decoding."""
from collections import Counter, defaultdict
import csv
from functools import lru_cache
from math import fsum, log2
from pathlib import Path
import sys

RESULTS = Path(__file__).resolve().parents[1] / "results"
VALIDATION = Path(__file__).resolve().parent / "validation"
CASES = ("terminal", "independent", "coupled", "same_stride")
TARGETS = ("page", "successor")
VARIANTS = ("base", "terminal", "variable", "combined")


def entropy(masses):
    total = sum(masses)
    return fsum((n / total) * log2(total / n) for n in masses)


def score(events):
    """Compute aggregate metrics for a finite distribution with integer masses."""
    by_label = Counter()
    columns = defaultdict(Counter)
    for label, output, weight in events:
        if type(weight) is not int or weight <= 0:
            raise ValueError("positive integer mass required")
        by_label[label] += weight
        columns[output][label] += weight
    total = sum(by_label.values())
    if not total:
        raise ValueError("empty model")
    h = entropy(by_label.values())
    residual = fsum(sum(c.values()) * entropy(c.values()) for c in columns.values()) / total
    guess = sum(max(c.values()) for c in columns.values()) / total
    return dict(h_prior=h, h_after=residual, mutual=h-residual,
                min_prior=log2(total/max(by_label.values())),
                min_after=log2(1/guess), guess=guess)


def batch(path, field):
    with path.open(newline="") as fp:
        rows = list(csv.DictReader(fp))
    if [int(row["shift"]) for row in rows] != list(range(12, 28)):
        raise ValueError(f"incomplete or unordered selector data in {path}")
    weights = tuple(int(row[field]) for row in rows)
    expected = 640 if field == "verified_singletons" else 128
    if min(weights) < 0 or sum(weights) != expected:
        raise ValueError(f"invalid selector counts in {path}")
    return weights


def priors():
    """Separate the historical pilot from the eight fresh validation batches."""
    yield "uniform", (1,)*16
    for build in ("combined", "plaincombined"):
        for dataset, field in (("singletons", "verified_singletons"),
                               ("inspect", "main_arenas"), ("inspect", "worker_arenas")):
            stem = f"{dataset}-{build}"
            yield f"pilot-{build}-{field}", batch(RESULTS / f"{stem}.csv", field)
            fresh = [batch(VALIDATION / f"{stem}-{i}.csv", field) for i in range(1, 9)]
            yield f"validation-{build}-{field}", tuple(map(sum, zip(*fresh, strict=True)))


def model(case, weights, disclose, target="page"):
    """Emit synthetic labels and observations only for the fixed finite fixtures."""
    for x in range(256):
        field = ((1 << 20) + x) << 12
        if case == "terminal":
            successors = (0,)
        elif case == "independent":
            successors = range(1 << 24, (1 << 24) + 16*64, 16)
        elif case == "coupled":
            successors = ((1 << 24) + 16*x,)
        else:
            successors = (field + 80,)
        for k, mass in enumerate(weights):
            if mass:
                for j, successor in enumerate(successors):
                    word = (field >> (12 + k)) ^ successor
                    # In both deterministic layouts the successor label equals x.
                    label = j if target == "successor" and case == "independent" else x
                    yield label, (word, k) if disclose else word, mass


@lru_cache(maxsize=256)
def distribution(case, weights, disclose, target):
    return score(model(case, weights, disclose, target))


def evaluate(case, variant, weights, disclose=False, target="page"):
    if case not in CASES or variant not in VARIANTS or len(weights) != 16:
        raise ValueError("unknown fixture")
    if target not in TARGETS or (case == "terminal" and target != "page"):
        raise ValueError("target undefined for fixture")
    if any(type(w) is not int or w < 0 for w in weights) or not sum(weights):
        raise ValueError("invalid selector weights")
    if case == "terminal" and variant in ("terminal", "combined"):
        return score((x, 0, 1) for x in range(256))
    prior = weights if variant in ("variable", "combined") else (1,)
    return distribution(case, prior, disclose, target)


def report():
    for sample, weights in priors():
        for case in CASES:
            targets = ("page",) if case == "terminal" else TARGETS
            for target in targets:
                yield from comparisons(sample, weights, case, target)


def comparisons(sample, weights, case, target):
    base = evaluate(case, "base", weights, target=target)
    for variant in VARIANTS:
        r = evaluate(case, variant, weights, target=target)
        known = evaluate(case, variant, weights, disclose=True, target=target)
        yield dict(sample=sample, case=case, target=target, variant=variant, **r,
                   disclosed_guess=known["guess"],
                   hidden_gain=r["min_after"]-known["min_after"],
                   other_gain=known["min_after"]-base["min_after"],
                   delta_min=r["min_after"]-base["min_after"],
                   saved_info=base["mutual"]-r["mutual"],
                   ratio=base["guess"]/r["guess"])


if __name__ == "__main__":
    data = list(report())
    out = csv.DictWriter(sys.stdout, fieldnames=list(data[0]), lineterminator="\n")
    out.writeheader()
    out.writerows(data)
