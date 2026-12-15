# What the recorded counts can tell us

Run `python3 -B tests/test_observations.py` from the repository root to enumerate the example, recompute the role comparisons and replay the request counts. The three checks use different inputs and answer different questions.

## A uniform distribution before observation

Consider a label and a second, independent draw. Both are uniform on the integers 0 through 15. The observer initially knows neither value and sees one yes/no answer. We enumerated all 256 equally likely pairs for each question.

| Question | Yes records | No records | Labels possible after yes | Labels possible after no |
|---|---:|---:|---:|---:|
| Is the independent draw zero? | 16 | 240 | 16 | 16 |
| Is the label zero? | 16 | 240 | 1 | 15 |

Both experiments have the same label frequencies and the same answer frequencies. In the first, each answer leaves all 16 labels equally likely. In the second, a yes identifies the label and a no rules one out. The joint counts distinguish these experiments.

The existence of a record with one possible label follows from the set of possible pairs alone. Its frequency of 16/256 in the second experiment uses the equal weights. The example illustrates a logical distinction. It supplies no measurements of glibc links or allocation outcomes.

## Comparing thread roles

The [saved counts](../security/role-counts.csv) contain 16 rows for each build and worker guard setting. Within a row, the main and worker counts refer to the same shift. Sorting both columns together preserves the pairing. Ranks across different configurations need not refer to the same shift.

We compared the two empirical frequency distributions using total variation distance. For each row, divide the main count by 1,024 and the pooled worker count by 4,096. Sum the absolute differences across the 16 rows and divide by two. A distance of 0% means identical frequency distributions and 100% means disjoint support.

| Worker guard | Build | Empirical total variation distance |
|---|---|---:|
| default | `plaincombined` | 8.89% |
| default | `combined` | 10.47% |
| 64 KiB | `plaincombined` | 9.57% |
| 64 KiB | `combined` | 9.06% |

These are descriptive sample differences. Sampling variation alone can produce a positive distance. Each launch contributes one main thread and four workers, so the 4,096 worker observations do not represent 4,096 independent launches. The [original analysis](../security/README.md#11b-does-aslr-make-the-tcache-shift-uniform) tests marginal uniformity using launches as the sampling units.

Grouping by thread role answers a different question from conditioning on a complete record of reads. The saved histograms contain no such records. They cannot establish the distribution after a link observation.

## Counting mixed requests

We compiled a temporary copy of [bench.c](../benchmarks/bench.c#L29-L79) with GCC 13 and ran it with a private glibc 2.39 loader and library. Each worker counted requests of at most 120 bytes and larger requests separately in `checked`. It reset both counters after warm-up and reported them after the measured loop. We ran one and four workers with default settings and with `glibc.malloc.tcache_count=0`. The counters were for request sizes only. We discarded the timings and left the published benchmark unchanged.

Each of the ten worker traces across these four runs contained **461,391 requests of at most 120 bytes** and **3,541,785 larger requests**. The first group accounts for 11.5256% of the 4,003,176 requests. Only this group meets the default fastbin size requirement.

The [independent replay](../tests/test_observations.py) regenerates the 4,096 trace slots. The measured loop runs 1,000,000 batches, covering 244 complete cycles and the first 576 slots once more. Each occurrence contributes its batch depth to the count. All 1,488 `mixed` rows in [raw.csv](raw.csv) agree with the total after multiplying by the worker count. The archived rows record totals only, so the size split comes from the counters and replay.
