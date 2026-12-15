# Allocator calls and CPU time by application

This separate diagnostic uses the original **stock** glibc 2.39 build. The application timing runs used no profiler. The [driver](../../benchmarks/app_share.py) reuses the commands, input bytes and environment settings from [applications.py](../../benchmarks/applications.py). It checks the stock binary and object hashes against [the build manifest](builds.sha256), verifies the original program, dependency, input and output hashes against [CPU 2](app-2.json) and [CPU 14](app-14.json), and checks every profiled output against stock.

## Call counts and CPU samples

One Callgrind 3.26.0 run per CPU, program and setting recorded incoming call edges named `malloc`, `free`, `calloc` and `realloc`. The option `--soname-synonyms=somalloc=NONE` disabled allocation replacement. Counts agreed between cores. They cover startup through teardown and include calls such as `free(NULL)` if made. They omit edges named `reallocarray`, internal aliases and loader-specific allocators. They do not measure bytes requested. Callgrind executes under instrumentation, so exact counts can differ from a native run. The raw rows repeat each fixed set of counts for convenience.

A separate [native sampler](../../benchmarks/app_share.c) ran 31 times per cell in randomized order. Only these profiling runs used the loader's `--preload` option. A 1 ms process CPU timer sampled the interrupted instruction, counting samples inside the stock `malloc.os` text range. The driver checked the position and extent of each text symbol against the linked libc. The range covers public allocation functions and internal code such as `_int_malloc` and `_int_free`. No addresses were saved.

| Setting | Application | malloc | free | calloc | realloc | CPU 2 samples | CPU 14 samples |
|---|---|---:|---:|---:|---:|---:|---:|
| Default | gzip | 0 | 1 | 0 | 0 | 0/1402 (0.00%) | 0/2294 (0.00%) |
| Default | sed | 120,524 | 168,297 | 92 | 120,315 | 64/1671 (3.83%) | 128/2678 (4.78%) |
| Default | make | 323,191 | 229,595 | 127,572 | 13 | 220/1076 (20.45%) | 411/2308 (17.81%) |
| Tcache disabled | gzip | 0 | 1 | 0 | 0 | 0/1406 (0.00%) | 0/2284 (0.00%) |
| Tcache disabled | sed | 120,524 | 168,297 | 92 | 120,315 | 137/1710 (8.01%) | 182/2716 (6.70%) |
| Tcache disabled | make | 323,193 | 229,595 | 127,573 | 13 | 257/1136 (22.62%) | 501/2386 (21.00%) |

The percentages are pooled in-range samples divided by all CPU samples in each cell. They estimate **allocator self time as a share of sampled process CPU time**. They exclude time in out-of-range callees and omit initialization before the sampler starts, work after teardown and off-CPU waits. Signal delivery, timer granularity, profiling overhead and short runs can bias this estimate. Zero hits do not establish zero cost. The percentages cannot apportion the original wall-clock intervals or isolate time spent in link protection.

Gzip had negligible allocation activity on this input. Of the 8 BMI intervals that included zero, 3 came from gzip. The other two programs accounted for 5 intervals containing zero out of 8 total. These are descriptive counts. We kept all original workloads and timing results.

## Reproduce

The following command replays the archived measurements and compares them with the published summary. Run from the repository root.

```sh
python3 -B benchmarks/app_share.py --replay results/evaluation/app-share-raw.csv | cmp - results/evaluation/app-share.csv
```

To collect new data, set `work` to the private build directory printed by [the evaluation script](README.md#reproducing-the-evaluation) with CPUs 2 and 14 as its first and last CPU IDs. Use Linux x86-64, GNU nm, GCC 13, Python and Valgrind with Callgrind. The `--manifests` argument checks the fresh build and application hashes against that run's output. Omitting the argument requires the exact archived binaries and applications, including matching debug paths.

```sh
python3 -B benchmarks/app_share.py --work "$work" --manifests "$work/output" > "$work/output/app-share-raw.csv"
python3 -B benchmarks/app_share.py --replay "$work/output/app-share-raw.csv" > "$work/output/app-share.csv"
```

[Raw counts and samples](app-share-raw.csv) · [Summary](app-share.csv)
