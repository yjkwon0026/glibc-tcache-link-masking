"""Exact finite experiments on abstract normal stores. No process data or decoding."""
from collections import Counter, defaultdict
import csv
from functools import lru_cache
from math import fsum, log2
from pathlib import Path
import sys

RESULTS = Path(__file__).resolve().parents[1] / "results"
CASES = ("terminal", "independent", "coupled")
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


def priors():
    yield "uniform", (1,)*16
    for build in ("combined", "plaincombined"):
        for dataset, field in (("singletons", "verified_singletons"),
                               ("inspect", "main_arenas"), ("inspect", "worker_arenas")):
            with (RESULTS / f"{dataset}-{build}.csv").open(newline="") as fp:
                rows = list(csv.DictReader(fp))
            if [int(row["shift"]) for row in rows] != list(range(12, 28)):
                raise ValueError("incomplete or unordered selector data")
            weights = tuple(int(row[field]) for row in rows)
            if min(weights) < 0 or not sum(weights):
                raise ValueError("invalid selector counts")
            yield f"{build}-{field}", weights


def model(case, weights, disclose):
    # Synthetic block labels. No link is followed or inferred.
    for x in range(256):
        field = ((1 << 20) + x) << 12  # One synthetic field per page.
        if case == "terminal":
            successors = (0,)
        elif case == "independent":
            successors = range(1 << 24, (1 << 24) + 16*64, 16)
        else:
            successors = ((1 << 24) + 16*x,)
        for k, mass in enumerate(weights):
            if mass:
                for successor in successors:
                    word = (field >> (12 + k)) ^ successor
                    yield x, (word, k) if disclose else word, mass


@lru_cache(maxsize=256)
def evaluate(case, variant, weights, disclose=False):
    if case not in CASES or variant not in VARIANTS or len(weights) != 16:
        raise ValueError("unknown fixture")
    if any(type(w) is not int or w < 0 for w in weights) or not sum(weights):
        raise ValueError("invalid selector weights")
    if case == "terminal" and variant in ("terminal", "combined"):
        return score((x, 0, 1) for x in range(256))
    prior = weights if variant in ("variable", "combined") else (1,)
    return score(model(case, prior, disclose))


def report():
    for sample, weights in priors():
        for case in CASES:
            base = evaluate(case, "base", weights)
            for variant in VARIANTS:
                r = evaluate(case, variant, weights)
                known = evaluate(case, variant, weights, True)
                yield dict(sample=sample, case=case, variant=variant, **r,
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
