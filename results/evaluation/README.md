# Evaluating terminal handling and variable shifts in glibc 2.39 Safe-Linking

This follow-up evaluates the two changes separately and together. We kept the original patch, stock glibc and the benchmark workloads unchanged. The scripts create the experimental controls only in the private build directory. We report these measurements separately from the original experiment.

**Information disclosure.** Storing NULL in a known terminal field removes the information that field would otherwise reveal about its position. Variable shifts increased uncertainty about the page class in both nonterminal models. How much of that gain came from keeping the shift secret depended on the model. We lack the joint distribution of positions, successors, shifts and observation histories in real programs, so we cannot give a universal estimate of the gain over stock glibc for nonterminal links.

**Performance.** The combined build met the 6% overhead target in 79 of 80 allocator medians. Across 12 application configurations, median changes in elapsed time ranged from −1.901% to +1.959% relative to stock.

## 1. Measuring information disclosure

### Known terminal links and the sampled page distribution

Assume the observer already knows that the link is terminal and reads only that unmodified field. Let X be the 4 KiB page number of the field modulo 256. The stock terminal word determines X. In both variants that store NULL, the word is independent of X. With prior information held fixed, the reduction in mutual information is exactly H(X), and the increase in average conditional min-entropy is Hmin(X). Both are zero if the observer already knows X.

The [sampler](../../security/dispersion.py) launched 8,192 fresh processes with the private stock glibc 2.39 loader and ASLR enabled. Each run classified the same program's first 64-byte allocation while the object was live. The sampler never read freed memory. The [aggregate counts](dispersion.json) are sorted in descending order, discarding the original class labels and run order. This comparison holds the prior distribution fixed to isolate the storage rule. It excludes any layout changes caused by the patch.

The most frequent class appeared 47 times in 8,192 runs. For this single terminal field, the estimated **reduction in mutual information was 7.977 bits** and the estimated **increase in min-entropy was 7.445 bits**, with a one-sided 95% lower bound of **7.096 bits** on the latter. These estimates apply only to the selected 8-bit classification. They do not measure total ASLR entropy.

For the largest observed class count m, we used the value of p satisfying P(Bin(n,p) ≤ m) = 0.05 as an upper bound on the largest class probability. The sample count of the true most probable class cannot exceed m, and the upper bound increases with m. Under independent, identically distributed sampling, −log₂(p) therefore gives a conservative one-sided 95% lower bound on Hmin. The Shannon entropy estimate is a point estimate from the empirical distribution.

### Sensitivity to the nonterminal model

The [calculation](../../security/information.py) enumerates finite models in which X is uniform over 256 synthetic pages. The [84 results](information.csv) assume that the observer knows the experiment, input distribution and storage rules. For one normally stored word O, we use the [definition of König, Renner and Schaffner](https://arxiv.org/abs/0807.1338) to compute the optimal guessing probability G and average conditional min-entropy.

$$
G = \sum_o \max_x P(X=x,O=o), \qquad
\widetilde H_{\min}(X\mid O) = -\log_2 G.
$$

Mutual information is H(X) − H(X|O). The calculation accumulates integer weights before converting them to floating-point values.

| Input | Model assumptions |
|---|---|
| Position | 256 synthetic fields, one every 4 KiB starting at 4 GiB |
| `terminal` | An unmodified last entry with no successor |
| `independent` | A uniform choice among 64 successor references spaced 16 bytes apart starting at 16 MiB, independent of X |
| `coupled` | The reference at index X from the same starting point, so the position and successor vary together |
| Shift | Independent of position and successor. We evaluated one uniform distribution and six measured distributions, covering the tcache thread mixture, main arena and worker arenas in both the generic C and BMI builds. |

The nonterminal models cover the value stored for a valid, unmarked reference. They omit other fastbin reference states and repeated observations over time. The synthetic values do not reproduce a particular heap layout. We did not estimate how often these combinations occur on a real heap.

The shift frequencies come from [C tcache](../singletons-plaincombined.csv), [BMI tcache](../singletons-combined.csv), [C arenas](../inspect-plaincombined.csv) and [BMI arenas](../inspect-combined.csv). The calculations treat each marginal distribution as fixed, so the model results have no sampling confidence intervals.

The table uses the BMI tcache frequencies. G is the probability of correctly guessing the synthetic page class. The last two columns show the combined build's gain over stock and the portion attributable to withholding the shift.

| Model | Stock G | Terminal only G | Variable only G | Combined G | Combined ΔHmin | Gain from withholding the shift |
|---|---:|---:|---:|---:|---:|---:|
| Terminal | 100% | 0.391% | 11.993% | 0.391% | 8.000 bits | 0 |
| Independent successor | 6.250% | 6.250% | 2.520% | 2.520% | 1.310 bits | 0 |
| Coupled successor | 100% | 100% | 67.031% | 67.031% | 0.577 bits | 0.577 bits |

The CSV separates the total gain from the effect of keeping the shift secret. The `hidden_gain` column compares a variant with the same variant when the observer also learns the shift. The `other_gain` column compares that disclosed variant with stock. Their sum is `delta_min`.

In the independent model, disclosing the shift leaves the entire gain intact. In the coupled model, withholding the shift accounts for the entire gain. The combined build reduced Shannon mutual information by 2.348 and 1.165 bits, respectively. The `ratio` column divides stock G by the variant's G for this classification task. It cannot estimate the probability of guessing a complete real address, obtaining an invalid allocation or successfully exploiting a bug.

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

The allocator benchmark used the first five builds. It crossed the five original workloads with one or four threads, caller offsets of 0 or 16 bytes, and default settings or tcache disabled. Each configuration ran for two rounds of 31 randomized blocks, for 12,400 runs in total. Each setting has 40 medians from 20 configurations measured twice. We report the median percentage change in the paired time ratio across blocks and an individual 95% percentile bootstrap interval. We apply the 6% target to the combined build relative to stock using unrounded values.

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

Only one median exceeded 6%. With default settings, four-thread `burst` at caller offset 16 bytes measured **+6.239% [3.807, 7.988]** in round 1 and +5.160% [1.667, 5.594] in round 2. The [original three-build experiment](../conditions.md) met the target in 78/80 results and the five-build follow-up in 79/80. The patch was unchanged. The extra controls and different run order prevent us from attributing the difference to an optimization.

| Within-block comparison | Default median | Median with tcache disabled |
|---|---:|---:|
| Add variable shifts to terminal handling | −0.165% | −1.022% |
| Add terminal handling to variable shifts | +3.427% | +0.087% |
| Interaction between the two changes | +0.987% | −1.495% |

With default settings, 12 of the 40 intervals for the combined build versus terminal handling alone were entirely positive, 11 were entirely negative and 17 included zero. The cost of adding variable shifts varied by configuration. Even with tcache disabled, the earlier tcache-only build differed from stock. Negative medians do not establish that the protection operations themselves made allocation faster.

### Additional time per operation pair

Each cell gives the range across depths of the median paired time difference in nanoseconds. Tcache and refill used 61 blocks at each depth (1, 7 and mixed). Fastbins used 31 blocks at each depth (1, 7, 64 and mixed). The refill test changes only the insertion selection path.

| Operation | Variable only vs. stock | Terminal only vs. stock | Combined vs. stock | Combined vs. terminal only |
|---|---:|---:|---:|---:|
| Tcache | +0.021 to +0.293 | +0.088 to +0.297 | +0.159 to +0.389 | −0.007 to +0.093 |
| Refill | +0.017 to +0.306 | +0.093 to +0.205 | +0.141 to +0.293 | −0.032 to +0.089 |
| Fastbin | −0.009 to +0.053 | +0.142 to +0.489 | +0.183 to +0.384 | −0.303 to +0.235 |

## 3. Agreement between the model and implementation

- **[Coq and Z3](proofs.log).** The Coq kernel and 57 assumption checks passed. Z3 confirmed that the premises were satisfiable and verified 12 properties. Coq checks the mathematical models. The original SMT expressions represent operations transcribed by hand.
- **[Synthetic inputs](../../tests/test_fixture.py).** We computed stored values with macros and tcache insertion selectors extracted from four source variants. The SHA-256 hashes of the ordered output sequences matched the Python model. Each fixed-shift build covered 16,896 values and each variable-shift build covered 270,336, for a total of 574,464. This comparison excludes atomic fastbin updates.
- **[Generated instructions](../../tests/compiler_matrix.md).** We checked six return values covering the two shift selectors, the position mask, head selection, ordinary insertion and refill insertion. The checker assigns manually defined bit-vector semantics to recognized instruction sequences from the extracted functions. Z3 checks that the results agree with their contracts. An unrecognized sequence fails the check. The result depends on the disassembler, the instruction semantics and the ABI assumptions.
- **[Boundary](depth.log), [model](control-check.log), [behavior](builds.log) and [upstream glibc](upstream.log) tests.** All six builds passed 10 runs at each tcache depth of 0, 1, 7 and 8, a separate cycle of 65,535 insertions and removals, and 13 selected upstream tests. We report these 13 separately from the earlier 194 checks.
- **[Compiled helper coverage](unit.log).** gcov reported line coverage of 96.67% for generic C and 92.50% for BMI in `helpers.h`, and 100% for both in `links.h`. The [Python coverage figures](python-tests.log) cover only the five new modules.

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

The table gives median changes in elapsed time for the combined build relative to stock, with individual 95% intervals in percent. These applications ran on fixed synthetic inputs. The measurements do not represent production traffic or sustained throughput.

| Setting | Program | P-core 2 | E-core 14 |
|---|---|---:|---:|
| Default | gzip | -0.212% [-0.681, +0.314] | +0.149% [-0.027, +0.382] |
| Default | sed | +0.145% [-0.213, +0.503] | -0.242% [-0.348, +0.061] |
| Default | make | -1.901% [-3.257, -0.052] | +1.959% [-1.804, +3.539] |
| Tcache disabled | gzip | -0.182% [-0.511, -0.004] | +0.028% [-0.101, +0.189] |
| Tcache disabled | sed | +0.759% [+0.219, +1.416] | +0.361% [+0.108, +0.654] |
| Tcache disabled | make | +0.900% [-0.909, +2.235] | -1.435% [-3.339, +2.570] |

Eight of the 12 intervals included zero. Only `sed` with tcache disabled had an entirely positive 95% interval on both cores. Estimating the cost for a particular deployment requires measurements with that service's workload. All output hashes matched stock.

## Reproducing the evaluation

Run the commands from the root of `glibc-enhanced-safe-linking/`. The first command uses Python and Bash to recompute the published summaries from the saved data.

The second command repeats the full experiment. It requires the glibc 2.39 archive, an x86-64 CPU with BMI1 and BMI2, the [recorded toolchain](environment.log), GCC 12, 13 and 15, Clang 18, 21 and 22, GNU awk, binutils, GDB and the glibc build dependencies. We used CPython 3.14 for coverage. The first four CPU IDs select allocator workers. The first and last IDs select the two cores for the compiler checks and application measurements.

```sh
tests/replay_evaluation.sh
benchmarks/evaluate.sh /path/to/glibc-2.39.tar.xz 2 4 6 8 14
```

The [evaluation script](../../benchmarks/evaluate.sh) combines the steps used in this study. It builds in a fresh temporary directory and leaves the system glibc and checked-in results untouched. The script prints the working directory and saves results in its `output` subdirectory. Timings, sample frequencies and hashes of files containing debug paths can vary between runs.
