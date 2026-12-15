# Evaluating terminal handling and variable shifts in glibc 2.39 Safe-Linking

This follow-up evaluates the two changes separately and together. We kept the original patch, stock glibc and the benchmark workloads unchanged. The scripts create the experimental controls only in the private build directory. We report these measurements separately from the original experiment.

**Information disclosure.** Storing NULL removes the position information in a known, unmodified terminal word. The nonterminal results depend on which quantity the observer guesses. In the independent model the page became harder to guess and the successor became easier to guess. The previous report called the page result a benefit without scoring the successor. We withdraw that interpretation. Neither metric alone establishes a net security improvement.

**Performance.** The combined BMI build met the 6% overhead target in 79 of 80 allocator medians. Across 12 application configurations, median changes relative to stock ranged from −1.901% to +1.959% for BMI and −0.246% to +0.784% for generic C. The allocator microbenchmark has no matching generic C measurements.

## 1. Measuring information disclosure

### Known terminal links and the sampled page distribution

Assume the observer already knows that the link is terminal and reads only that unmodified field. Let X be the 4 KiB page number of the field modulo 256. The stock terminal word determines X. In both variants that store NULL, the word is independent of X. With prior information held fixed, the reduction in mutual information is exactly H(X), and the increase in average conditional min-entropy is Hmin(X). Both are zero if the observer already knows X.

The [sampler](../../security/dispersion.py) launched 8,192 fresh processes with the private stock glibc 2.39 loader and ASLR enabled. Each run classified the same program's first 64-byte allocation while the object was live. The sampler never read freed memory. The [aggregate counts](dispersion.json) are sorted in descending order, discarding the original class labels and run order. This comparison holds the prior distribution fixed to isolate the storage rule. It excludes any layout changes caused by the patch.

The most frequent class appeared 47 times in 8,192 runs. For this single terminal field, the estimated **reduction in mutual information was 7.977 bits** and the estimated **increase in min-entropy was 7.445 bits**, with a one-sided 95% lower bound of **7.096 bits** on the latter. These estimates apply only to the selected 8-bit classification. They do not measure total ASLR entropy.

For the largest observed class count m, we used the value of p satisfying P(Bin(n,p) ≤ m) = 0.05 as an upper bound on the largest class probability. The sample count of the true most probable class cannot exceed m, and the upper bound increases with m. Under independent, identically distributed sampling, −log₂(p) therefore gives a conservative one-sided 95% lower bound on Hmin. The Shannon entropy estimate is a point estimate from the empirical distribution.

### Nonterminal links and the choice of target

The [calculation](../../security/information.py) enumerates synthetic inputs for one normally stored word O. The observer knows the fixture, distributions and storage rules. We score each target T separately, using either the page label X or the successor label Y. A terminal entry has no successor target. Following [König, Renner and Schaffner](https://arxiv.org/abs/0807.1338), we report optimal guessing probability and average conditional min-entropy.

$$
G(T\mid O) = \sum_o \max_t P(T=t,O=o), \qquad
\widetilde H_{\min}(T\mid O) = -\log_2 G(T\mid O).
$$

A larger G means easier guessing. The signed change ΔHmin compares a build with stock for the **same target**. A positive value means more uncertainty about that target. The two changes cannot be added or interpreted as an overall security score.

#### Where the shift weights come from

The [364 rows](information.csv) cross four builds, seven valid fixture–target pairs and 13 weight distributions. We use the fresh validation weights as the primary measured inputs. We retain the original pilot weights to reproduce the earlier claims and a uniform distribution as a reference.

| CSV sample prefix | Launches per build and fixture | Tcache observations | Main / worker arena observations |
|---|---:|---:|---:|
| `pilot-` | 128 | 640 | 128 / 128 |
| `validation-` | 1,024 | 5,120 | 1,024 / 1,024 |

Each measured cohort supplies six distributions, one for each combination of build (generic C or BMI) and group (pooled tcache, main arena or worker arena). Tcache contributes five observations per launch. The [original C](../singletons-plaincombined.csv) and [BMI](../singletons-combined.csv) tcache counts and [C](../inspect-plaincombined.csv) and [BMI](../inspect-combined.csv) arena counts are pilot data. The [validation cohort](../../security/validation/) consists of eight additional batches per build and fixture. We keep them separate from the pilot, consistent with the [statistical analysis](../../security/README.md#10-what-the-measurements-establish). The later [role-specific counts](../../security/role-counts.csv) omit the original shift labels, so their ranks cannot supply weights for specific shifts.

These calculations assume the shift is independent of position and successor. We treat the marginal frequencies as fixed inputs. The resulting probabilities have no sampling confidence intervals and do not validate that independence assumption. They describe a single observation in a finite model. We have no measured joint distribution of actual layouts, successors, shifts and observation histories.

#### Independent successor

X selects one of 256 synthetic fields uniformly, spaced 4 KiB apart starting at 4 GiB. Y independently selects one of 64 equally likely successor references, spaced 16 bytes apart starting at 16 MiB. We model ordinary unmarked references. For these nonterminal fixtures, stock and terminal-only have the same storage rule, as do variable-only and combined.

| Shift weights | Page G | Page ΔHmin (bits) | Successor G | Successor Hmin (bits) | Successor ΔHmin (bits) |
|---|---:|---:|---:|---:|---:|
| Stock, fixed shift | 6.250% | 0 | 6.250% | 4.000 | 0 |
| BMI tcache, validation | 2.333% | +1.421 | **57.134%** | 0.808 | **−3.192** |
| BMI tcache, pilot | 2.520% | +1.310 | **60.205%** | 0.732 | **−3.268** |
| Uniform | 2.490% | +1.328 | 55.859% | 0.840 | −3.160 |

With pilot weights, successor guessing increased from 6.25% to **60.21%** (9.63 times the stock probability). The direction persists under the separate validation weights. In the pilot, Shannon mutual information fell by 2.348 bits for the page and rose by 2.715 bits for the successor.

**Why the metrics move in opposite directions.** Only bits 12–19 vary across the synthetic field positions. Shifts of 20–27 discard all eight bits, so the mask is constant across X for each such shift. Even if the observer learns the shift, the independent model retains the entire +1.310-bit page difference. The page metric rewards truncation. As a limiting example, a constant zero mask would leave X independent of the observation and increase page min-entropy by 4 bits over stock while exposing the successor directly.

At each fixed shift from 16 through 27, successor G is 100% in this particular finite model. This means the observation distinguishes the 64 allowed successor labels when the shift is fixed and known. The stored word can still differ from the successor. The mixed-shift rows above instead withhold the shift.

The same truncation affects the synthetic terminal control. With pilot weights, page G is 100% for stock, 11.993% for variable shifts with stock terminal handling and 0.391% for either NULL-storing variant. With validation weights, the variable-only figure is 11.205%. Both variable-only estimates depend on the eight-bit window. The NULL-store result follows from the constant observation for any prior, with 0.391% specific to the uniform 256-class prior.

#### Dependence on the layout

The original `coupled` fixture advances the field by 4,096 bytes per page label and the successor by 16 bytes from 16 MiB. That 256:1 stride ratio makes the distance vary with X. It does not represent the [fixed-distance premise](../../README.md#motivation). In this fixture, collisions across shifts arise from overlap between the shifted fixed base bit and the varying successor bits at shifts 21–27. The `same_stride` sensitivity check instead keeps the successor 80 bytes beyond the field. In each fixture X and Y correspond one-to-one, so both targets give the same G.

| Layout | Stock G | Validation G | Validation ΔHmin (bits) | Pilot G | Pilot ΔHmin (bits) |
|---|---:|---:|---:|---:|---:|
| Original coupled | 100% | 62.793% | +0.671 | 67.031% | +0.577 |
| Same stride | 100% | 93.060% | +0.104 | 92.246% | +0.116 |

For both layouts, disclosing the shift raises G to 100%. With the shift withheld, changing the layout reduces the pilot estimate to about one fifth of its original size. Neither layout establishes how often such collisions occur in glibc. These results cannot quantify invalid allocation rates or exploitation success.

#### Reading the CSV

The `target` column identifies the label being scored. For each target, `hidden_gain` compares a variant with the same variant when the observer also learns the shift. The `other_gain` column compares that disclosed variant with stock. Their sum is `delta_min`. For example, in the independent pilot model, withholding the shift contributes +0.431 bits for the successor, but the disclosed variant is 3.699 bits below stock. The net change is −3.268 bits. The `ratio` column divides stock G by variant G, so a value below one means guessing became easier. The `saved_info` column subtracts the variant's Shannon mutual information from stock's. We aggregate integer weights before converting to floating-point values.

## 2. Cost of each change

The [control build script](../../benchmarks/controls.sh) verifies the SHA-256 hashes of its source inputs.

| Build | Configuration |
|---|---|
| `base` | Stock glibc 2.39 |
| `terminal` | Fixed shift with count-based tcache termination and fastbin terminal markers |
| `variable` | Variable shifts with stock terminal handling |
| `combined` | BMI implementation of both changes in the published patch |
| `reset` | Earlier tcache-only reference build |
| `plaincombined` | Generic C implementation of both changes |

The allocator microbenchmark used only the first five builds. **No matching allocator timings are available for the generic C build (`plaincombined`).** Both the generic C and BMI builds appear in the [application benchmarks](#5-application-benchmarks).

The allocator benchmark crossed the five original workloads with one or four threads, caller offsets of 0 or 16 bytes, and default settings or tcache disabled. Each configuration ran for two rounds of 31 randomized blocks, for 12,400 runs in total. Each setting has 40 medians from 20 configurations measured twice. We report the median percentage change in the paired time ratio across blocks and an individual 95% percentile bootstrap interval. We apply the 6% target to the combined build relative to stock using unrounded values.

[Raw measurements](allocator.csv) · [Comparisons with stock and the earlier build](conditions.md) · [Elapsed time and TSC](allocator-summary.csv) · [Paired comparisons by feature](factorial.csv)

The [factorial analysis](../../benchmarks/factorial.py) compares the combined build with each single-feature build within the same block. We calculate the interaction as `100 × (combined × base / (terminal × variable) − 1)`, using elapsed times. Zero means the effects of the two changes combine multiplicatively.

In the [generated code](assembly.csv), the static count of `push` instructions in `_int_free` rose from 5 in stock to 6 in the combined build. The start offset of `_int_malloc` modulo 64 bytes changed from 16 to 32. Static counts do not tell us how often instructions execute. Whole-build timings include these differences, so they cannot isolate the cost of the protection operations.

The isolated [tcache](tcache-summary.csv), [refill insertion](refill-summary.csv) and [fastbin](fastbin-summary.csv) measurements retain the original drivers' depths, input order and operation counts. The tcache runs use equivalent logical inputs in separate processes whose virtual addresses may differ. The fastbin runs reuse one array in the same process. These measurements exclude initialization and most general allocator work. Individual intervals provide no simultaneous coverage guarantee for the entire table.

### Whole-allocator results

Each cell gives the median of 40 per-round medians relative to stock, followed by the minimum and maximum percentage changes in parentheses.

| Build | Default | Tcache disabled |
|---|---:|---:|
| Earlier tcache-only build | +3.055% (+0.062 to +5.406) | +0.218% (−1.444 to +3.488) |
| Terminal only | +3.308% (+0.702 to +6.281) | +2.442% (+0.345 to +9.662) |
| Variable only | −0.752% (−2.054 to +6.234) | +0.562% (−3.122 to +6.075) |
| Combined | +3.673% (+1.295 to +6.239) | +1.533% (−5.579 to +5.651) |

The combined build met the 6% target in 39/40 default results and 40/40 results with tcache disabled. The upper limits of the 95% intervals also stayed within 6% in 37/40 and 39/40 results, respectively. At the 5% reference point the counts were 34/40 and 36/40. The [full table](conditions.md#combined--base) lists all 10 medians above 5% and their intervals.

Four individual 95% intervals extended above 6%. Only the first median exceeded 6%. The same four-thread `burst` configuration measured +5.160% [1.667, 5.594] in round 2.

| Setting | Workload | Threads | Caller offset (B) | Round | Median [95% CI], % |
|---|---|---:|---:|---:|---:|
| Default | `burst` | 4 | 16 | 1 | **+6.239** [+3.807, +7.988] |
| Default | `overflow` | 1 | 16 | 1 | +5.614 [+5.033, +6.204] |
| Default | `overflow` | 1 | 16 | 2 | +5.731 [+5.521, +6.066] |
| Tcache disabled | `mixed` | 1 | 16 | 2 | +5.651 [+5.043, +6.535] |

The [original three-build experiment](../conditions.md) met the target in 78/80 results and the five-build follow-up in 79/80. The patch was unchanged. The extra controls and different run order prevent us from attributing the difference to an optimization.

### How the two changes interact

Each count column classifies 40 individual 95% intervals in the [paired comparisons](factorial.csv). The three counts give intervals entirely above zero, entirely below zero and including zero, in that order.

| Within-block comparison | Default median | Above / below / includes zero | Tcache disabled median | Above / below / includes zero |
|---|---:|---:|---:|---:|
| Combined vs. terminal only | −0.165% | 12 / 11 / 17 | −1.022% | 2 / 30 / 8 |
| Combined vs. variable only | +3.427% | 34 / 3 / 3 | +0.087% | 18 / 10 / 12 |
| Interaction | +0.987% | 15 / 12 / 13 | −1.495% | 0 / 33 / 7 |

With tcache disabled, only 29/40 [terminal-only medians](conditions.md#terminal--base) were within 6% of stock. The largest increase was +9.662% [+8.796, +11.325] for single-thread `burst` at offset 16 in round 2. In the same configuration the combined build took 11.850% less time than terminal handling alone. Across the disabled setting, 30/40 intervals for that direct comparison and 33/40 interaction intervals were entirely negative.

The interaction shows that the two standalone effects do not reliably predict the combined timing. Even the earlier tcache-only build differed from stock when tcache was disabled. The reversal cannot establish that adding a variable shift speeds up allocation.

### Additional time per operation pair

Each cell gives the range across depths of the median paired time difference in nanoseconds. Tcache and refill used 61 blocks at each depth (1, 7 and mixed). Fastbins used 31 blocks at each depth (1, 7, 64 and mixed). The refill test changes only the insertion selection path.

| Operation | Variable only vs. stock | Terminal only vs. stock | Combined vs. stock | Combined vs. terminal only |
|---|---:|---:|---:|---:|
| Tcache | +0.021 to +0.293 | +0.088 to +0.297 | +0.159 to +0.389 | −0.007 to +0.093 |
| Refill | +0.017 to +0.306 | +0.093 to +0.205 | +0.141 to +0.293 | −0.032 to +0.089 |
| Fastbin | −0.009 to +0.053 | +0.142 to +0.489 | +0.183 to +0.384 | −0.303 to +0.235 |

The reversal also appears in the [isolated fastbin measurements](fastbin-summary.csv). At mixed depth, terminal handling alone added 0.489 ns per pair over stock and the combined build added 0.190 ns. The direct paired median for combined versus terminal only was **−0.303 ns per pair** (−15.331%, 95% CI [−15.817%, −14.912%]). Each comparison takes its own median, so subtracting the first two medians need not reproduce the direct result.

Isolation removes most allocator work but leaves differences in compiler output. For example, the [kernel build script](../../benchmarks/isolated_controls.sh) emits `operation/<variant>/kernel.asm` under `isolated-controls/`. In the measured build, the terminal-only push and pop functions contained 3 and 4 register pushes, respectively, and used immediate shifts. The combined functions contained 5 each and used `shrx`. These differences can obscure the cost of the protection operations. The experiment cannot assign the timing reversal to any particular instruction or layout change.

## 3. Agreement between the model and implementation

- **[Coq and Z3](proofs.log).** The Coq kernel and 57 assumption checks passed. Z3 confirmed that the premises were satisfiable and verified 12 properties. Coq checks the mathematical models. The original SMT expressions represent operations transcribed by hand.
- **[Synthetic inputs](../../tests/test_fixture.py).** We computed stored values with macros and tcache insertion selectors extracted from four source variants. The SHA-256 hashes of the ordered output sequences matched the Python model. Each fixed-shift build covered 17,152 values and each variable-shift build covered 274,432, for a total of 583,168 across the four layouts. This comparison excludes atomic fastbin updates.
- **[Generated instructions](../../tests/compiler_matrix.md).** We checked six return values covering the two shift selectors, the position mask, head selection, ordinary insertion and refill insertion. The checker assigns manually defined bit-vector semantics to recognized instruction sequences from the extracted functions. Z3 checks that the results agree with their contracts. An unrecognized sequence fails the check. The result depends on the disassembler, the instruction semantics and the ABI assumptions.
- **[Boundary](depth.log), [model](control-check.log), [behavior](builds.log) and [upstream glibc](upstream.log) tests.** All six builds passed 10 runs at each tcache depth of 0, 1, 7 and 8, a separate cycle of 65,535 insertions and removals, and 13 selected upstream tests. We report these 13 separately from the earlier 194 checks.
- **[Compiled helper coverage](unit.log).** gcov reported line coverage of 96.67% for generic C and 92.50% for BMI in `helpers.h`, and 100% for both in `links.h`. The [Python coverage figures](python-tests.log) cover the six evaluation modules listed in the log.

These checks leave open the behavior of code inlined throughout libc, the formal correspondence between the C memory model and actual concurrent execution, and whole-program equivalence for all inputs.

## 4. Reproducibility

The [test system](environment.log) ran x86-64 Linux on one Intel Core i5-13600K. We verified the source archive hash, built glibc with GCC 15.2 under matching settings and recorded [separate hashes](builds.sha256) for sources, drivers, loaders, libraries and the `.text` sections. For each of the four builds shared with the original experiment, the new libc `.text` matched the original. The full binaries, which include debug information, had different hashes.

| Core | Helper build combinations | Return-value checks | Test program runs | Lifecycle checks pinned to one CPU |
|---|---:|---:|---:|---:|
| [P-core 2](compiler-2.log) | 24 | 144 | 144 | [48](lifecycle-2.log) |
| [E-core 14](compiler-14.log) | 24 | 144 | 144 | [48](lifecycle-14.log) |

On each core, we tested GCC 12, 13 and 15 and Clang 18, 21 and 22 with both generic C and BMI implementations and both AT&T and Intel assembly syntax. Identical instruction sequences can repeat the same proof obligation. The six compilers built the extracted functions. The results do not establish that all six can build the full library or that the results generalize to other machines.

All 48 [unpinned lifecycle checks](lifecycle.log) also passed. We checked [BMI flag combinations](features.log) and [internal structure sizes](abi.log) separately.

## 5. Application benchmarks

The [benchmark driver](../../benchmarks/applications.py) starts each installed executable with the private loader for each build. It clears the inherited environment and checks that the loader resolves the intended libc before timing. The driver accepts each measurement only if the SHA-256 hash of the output bytes matches stock. Each CPU ran 6 builds × 2 settings × 3 programs × 31 blocks, for 2,232 runs across both CPUs. Elapsed time includes process startup and standard input and output. The driver computes output hashes outside the timed interval.

- `gzip` compresses 100,000 generated log lines.
- `sed` reformats the first 24,000 lines of the same log with a regular expression.
- GNU `make` processes dependencies for 8,500 targets and prints the commands it would run. The `-n` option excludes actual compilation.

- P-core 2 · [Raw measurements](app-2.csv) · [Summary](app-2-summary.csv) · [Input and binary hashes](app-2.json)
- E-core 14 · [Raw measurements](app-14.csv) · [Summary](app-14-summary.csv) · [Input and binary hashes](app-14.json)

The table gives median changes in elapsed time relative to stock, with individual 95% intervals in percent. Across the 12 configurations, medians ranged from **−1.901% to +1.959%** for BMI (`combined`) and **−0.246% to +0.784%** for generic C (`plaincombined`). All output hashes matched stock.

| Setting | Program | Build | P-core 2 | E-core 14 |
|---|---|---|---:|---:|
| Default | gzip | BMI | -0.212% [-0.681, +0.314] | +0.149% [-0.027, +0.382] |
| Default | gzip | Generic C | -0.124% [-0.397, +0.259] | +0.287% [-0.001, +0.452] |
| Default | sed | BMI | +0.145% [-0.213, +0.503] | -0.242% [-0.348, +0.061] |
| Default | sed | Generic C | +0.614% [+0.173, +1.208] | -0.071% [-0.175, +0.101] |
| Default | make | BMI | -1.901% [-3.257, -0.052] | +1.959% [-1.804, +3.539] |
| Default | make | Generic C | +0.784% [-1.957, +2.321] | +0.574% [-1.253, +2.507] |
| Tcache disabled | gzip | BMI | -0.182% [-0.511, -0.004] | +0.028% [-0.101, +0.189] |
| Tcache disabled | gzip | Generic C | -0.008% [-0.479, +0.216] | -0.002% [-0.190, +0.173] |
| Tcache disabled | sed | BMI | +0.759% [+0.219, +1.416] | +0.361% [+0.108, +0.654] |
| Tcache disabled | sed | Generic C | +0.192% [-0.235, +0.841] | +0.298% [+0.006, +0.549] |
| Tcache disabled | make | BMI | +0.900% [-0.909, +2.235] | -1.435% [-3.339, +2.570] |
| Tcache disabled | make | Generic C | -0.246% [-1.684, +2.444] | +0.269% [-3.532, +2.864] |

Eight of the 12 BMI intervals and 10 of the 12 generic C intervals included zero. For BMI, only `sed` with tcache disabled had an entirely positive interval on both cores. For generic C, the two entirely positive intervals were for `sed` with default settings on the P-core and with tcache disabled on the E-core.

These end-to-end timings use fixed synthetic inputs and include startup and I/O. They do not represent production traffic or sustained throughput. Estimating the impact on a service requires measurements with that service's workload.

### How often the applications used the allocator

The original timing runs recorded no allocation counts or allocator time. We therefore ran a [separate diagnostic on stock glibc](app-share.md) with the same applications, inputs and output checks. Callgrind counted calls to four named allocation functions once per configuration. In 31 separate native runs per configuration, we counted how often a CPU timer interrupted execution inside the allocator. The table gives the range of pooled sample shares across the two cores for each setting.

| Program | `malloc` calls per run | `free` calls per run | Default CPU sample share | Tcache disabled CPU sample share |
|---|---:|---:|---:|---:|
| `gzip` | 0 | 1 | 0 hits | 0 hits |
| `sed` | 120,524 | 168,297 | 3.83–4.78% | 6.70–8.01% |
| `make -n` | 323,191 default, 323,193 disabled | 229,595 | 17.81–20.45% | 21.00–22.62% |

The [full counts and sample denominators](app-share.md#call-counts-and-cpu-samples) include `calloc` and `realloc`. These shares estimate the allocator's own CPU time. They cannot establish its share of the original wall time or the cost of link protection. Zero hits do not imply zero cost.

Each program contributed four intervals per build. In the BMI results, 3 of 4 intervals for `gzip` included zero, compared with 5 of 8 for `sed` and `make -n` together. For generic C, the counts were 4 of 4 and 6 of 8. We retained all workloads. Counting intervals equally gives a program with negligible allocation activity as much weight as one with hundreds of thousands of calls.

## Reproducing the evaluation

Run the commands from the root of `glibc-enhanced-safe-linking/`. The first command uses Python and Bash to recompute the published summaries from the saved data.

The second command repeats the main experiment. It requires the glibc 2.39 archive, an x86-64 CPU with BMI1 and BMI2, the [recorded toolchain](environment.log), GCC 12, 13 and 15, Clang 18, 21 and 22, GNU awk, binutils, GDB and the glibc build dependencies. We used CPython 3.14 for coverage. The first four CPU IDs select allocator workers. The first and last IDs select the two cores for the compiler checks and application measurements.

```sh
tests/replay_evaluation.sh
benchmarks/evaluate.sh /path/to/glibc-2.39.tar.xz 2 4 6 8 14
```

The [evaluation script](../../benchmarks/evaluate.sh) combines the steps used in this study. It builds in a fresh temporary directory and leaves the system glibc and checked-in results untouched. The script prints the working directory and saves results in its `output` subdirectory. Timings, sample frequencies and hashes of files containing debug paths can vary between runs. The [supplementary application profile](app-share.md#reproduce) runs separately to keep instrumentation out of the timing runs.
