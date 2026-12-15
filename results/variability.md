# Why individual runs vary

The [main benchmark](../README.md#performance-against-stock-glibc-239) summarizes condition medians. This separate experiment measures how much individual pairs of runs can vary, even when both runs use the same stock glibc binary.

## Four-thread `burst` with default settings

Each of the 124 blocks (2 rounds × 2 caller layouts × 31 blocks) ran stock glibc twice, the tcache-only build once and the combined build once in random order. We paired each build with the stock baseline in the same block. The A/A comparison pairs the second stock measurement (`control`) with the baseline (`base`).

The table reports the median, nearest-rank p95 and maximum (p100) of the percentage differences across [individual pairs](control-runs.csv).

| Build compared with stock | Pairs | Median | p95 | p100 |
|---|---:|---:|---:|---:|
| Stock (A/A) | 124 | +0.173% | +12.043% | +22.539% |
| Tcache patch only | 124 | +4.751% | +15.796% | +50.087% |
| Combined | 124 | +5.267% | +15.648% | +40.701% |

The stock A/A median was close to zero, yet its p95 reached +12.043%. The combined patch had a median overhead of +5.267% on the same workload. Subtracting the two p95 values would compare different runs and would not isolate the cost of the patch.

## How scheduling affects elapsed time

The benchmark times four workers from the earliest start to the latest finish. In [block 8 of a separate instrumented `burst` test](worker-times.csv#L502-L513), three workers running the combined patch finished in 21.13–21.40 ms. The fourth took **34.62 ms** but used only **21.86 ms of CPU time**. It spent about **12.77 ms off the CPU** and recorded 646 involuntary context switches. That one worker determined the elapsed time for the entire run.

Scheduling explains only some of the variation. In [block 3 of the single-threaded `one` test](worker-times.csv#L215-L217), the combined build took about 2.32 ms longer than stock in both elapsed time and CPU time. The measurements do not establish why that worker needed more CPU time.

## Differences between builds

The A/A comparison holds the libc binary fixed. The [main benchmark](conditions.md) also compares different binaries. With tcache disabled, the tcache-only build (`reset`) ranged from −1.437% to +2.876% relative to stock. With tcache enabled, a seven-object `burst` fits in the thread cache after warm-up. Yet for one worker at caller offset 0, the combined build took 4.236% and 3.446% longer than `reset` in the two rounds.

The [disassembly](instructions.log) shows that the position of `_int_malloc` differs across binaries and that `_int_free` saves a different set of registers in stock and `reset`. The two caller offsets vary code placement in the benchmark executable. They leave placement inside each libc binary fixed. Consequently, repeated runs can give a narrow interval for a difference between builds without identifying its cause.

For example, with tcache disabled, one worker running `burst` at offset 0 measured −5.327% [−7.239%, −4.157%] for `combined` against stock in round 2. The same row against `reset` measured −7.305% [−8.691%, −5.231%]. In contrast, the [isolated fastbin pairs](operations-summary.csv) cost more than stock at every tested depth. The end-to-end differences cannot be credited to the link operations alone or used to estimate a fixed correction for code layout.
