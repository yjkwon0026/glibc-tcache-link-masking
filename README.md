# Safe-Linking for tcache and fastbins in glibc 2.39

This [patch](glibc-2.39-enhanced-safe-linking.patch) changes how glibc 2.39 stores links in tcache and fastbins. It modifies only `malloc/malloc.c`.

**The strongest result concerns the last link in a list.** Reading a known, unmodified terminal link reveals no position mask. In the [list model](#established-security-guarantees), changing only terminal words leaves the sequence of selected chunks unchanged. The [threat model](#threat-model) permits other changes that the proof does not cover.

For links with a successor, the patch varies the shift by thread cache or arena. **The synthetic results do not establish a net security improvement over stock.** In one [finite model](#follow-up-evaluation), the page containing the link became harder to guess while its successor became easier to guess. The effect on real workloads and the probability of an invalid allocation [remain open](#open-security-objectives-and-limitations).

[Security proofs](security/README.md) · [PDF](security/proofs.pdf) · [Apply the patch](#apply-the-patch) · [Reproduce the results](#reproduce-the-results)

## Follow-up evaluation

The [full evaluation report](results/evaluation/README.md) compares stock glibc 2.39 with terminal handling alone, variable shifts alone and the combined patch. The patch was unchanged between the [original benchmark](#performance-against-stock-glibc-239) and this experiment. The follow-up added two controls and changed the randomized run order. We report the two experiments separately.

**Terminal links.** Across [8,192 fresh stock processes](results/evaluation/dispersion.json), the page number of the first live 64-byte allocation, taken modulo 256, had an estimated Shannon entropy of 7.977 bits. Given that a link is terminal, the stock word determines this page class. Storing zero reveals no information about the class. Holding the sampled distribution fixed, the estimated gain in conditional min-entropy was 7.445 bits (one-sided 95% lower bound of 7.096 bits under independent, identically distributed sampling).

**Nonterminal links.** The [revised analysis](results/evaluation/README.md#nonterminal-links-and-the-choice-of-target) scores the page and successor separately. With the original 128-launch BMI tcache pilot weights, the independent model gave **+1.310 bits** of conditional min-entropy for the page but **−3.268 bits** for the successor. Optimal successor guessing rose from **6.25% to 60.21%**. Using the separate 1,024-launch validation weights gave **57.13%**. These probabilities apply only to the synthetic inputs.

The page label varies in just eight bits. Shifts of 20–27 discard all eight bits, and disclosing the shift leaves the independent model's page result unchanged. The earlier **+0.577 bits** in the coupled model also depended on the layout. Making the successor move by the same amount as the field reduced that difference to **+0.116 bits** under the same pilot weights. Neither result measures exploitation success.

**Allocator timings.** The [five-build follow-up](results/evaluation/conditions.md) ran 12,400 trials. **79 of 80 medians met the 6% target**, compared with 78 of 80 in the original experiment. Each row summarizes 20 configurations over two rounds. Percentages compare the combined BMI build with stock.

| Setting | Median overhead | Maximum | Medians ≤ 6% | 95% upper limits ≤ 6% |
|---|---:|---:|---:|---:|
| Default | +3.673% | +6.239% | 39/40 | 37/40 |
| Tcache disabled | +1.533% | +5.651% | 40/40 | 39/40 |

Four individual 95% intervals extended above 6%. Only the first median exceeded the target. The same `burst` configuration measured +5.160% [+1.667%, +5.594%] in round 2.

| Setting | Workload | Threads | Offset (B) | Round | Median [95% CI], % |
|---|---|---:|---:|---:|---:|
| Default | `burst` | 4 | 16 | 1 | **+6.239** [+3.807, +7.988] |
| Default | `overflow` | 1 | 16 | 1 | +5.614 [+5.033, +6.204] |
| Default | `overflow` | 1 | 16 | 2 | +5.731 [+5.521, +6.066] |
| Tcache disabled | `mixed` | 1 | 16 | 2 | +5.651 [+5.043, +6.535] |

With tcache disabled, the [terminal-only build](results/evaluation/conditions.md#terminal--base) reached +9.662% relative to stock. Of the 40 intervals for the combined build versus terminal handling alone, 30 lay entirely below zero, two lay above zero and eight included zero. The [isolated mixed-depth fastbin test](results/evaluation/fastbin-summary.csv) also gave a negative paired difference (−0.303 ns per pair). [Compiler output and layout](results/evaluation/README.md#how-the-two-changes-interact) differed across builds, so these reversals cannot establish a speedup from the shift operation.

**Application timings.** All output hashes matched stock across 2,232 runs of `gzip`, `sed` and GNU `make -n` on two cores of one i5-13600K. Across 12 configurations, medians relative to stock ranged from **−1.901% to +1.959% for BMI** and **−0.246% to +0.784% for generic C**. The [per-program intervals](results/evaluation/README.md#5-application-benchmarks) included zero in 8/12 BMI and 10/12 generic C cases. These elapsed times include startup and I/O.

A [separate stock-only profile](results/evaluation/app-share.md) found no allocator CPU samples for `gzip` on these inputs. The allocator accounted for 3.83–8.01% of CPU samples for `sed` and 17.81–22.62% for `make -n` across both settings and cores. Of the eight BMI intervals that included zero, three came from `gzip`. These samples cannot attribute the original changes in elapsed time to the allocator.

**Implementation checks.** The [compiled C fixtures](tests/test_fixture.py) matched the model for 583,168 synthetic stores. All 24 combinations of compiler version, implementation and assembly dialect passed on both the [P-core](results/evaluation/compiler-2.log) and the [E-core](results/evaluation/compiler-14.log). The [instruction checks](tests/compiler_matrix.md) cover six scalar results in isolated wrappers. A proof for all of compiled glibc remains open.

## Threat model

The attacker chooses allocation sizes and the order of `malloc` and `free` calls. They can predict the order of chunks in each free list.

A use-after-free (UAF) bug lets the attacker read and write the payloads of multiple freed chunks. **The attacker can access a chunk through the UAF only while it is in tcache or a fastbin.**

Access starts at the link field and stops immediately before the next physical chunk's `mchunk_prev_size` field. This excludes both words of the next header, even where the usable size of a live allocation would extend into the first word. The attacker has no direct access to chunk headers, tcache control structures, arena state, the process memory map or arbitrary addresses.

### Prior knowledge and observations

The attacker may know relative distances between chunks. The [formal model](security/README.md#1-threat-model-and-experiment) distinguishes information available before a comparison from the complete record of subsequent observations. Earlier observations remain available. Any addresses already known from ordinary allocations belong in the prior information. The model leaves the distribution of that information and the visibility of ordinary return values to the specific experiment.

## Motivation

The attacker may know the distance between two chunks even when address space layout randomization (ASLR) hides their absolute addresses. The UAF bug lets the attacker read and overwrite the encoded link between them.

In [stock glibc 2.39](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L320-L331), let `A` be the address of a tcache entry's `next` field and `Δ` the signed offset from that field to the next entry. The stored word `E` satisfies

```text
E = (A >> 12) XOR (A + Δ)
```

With a known offset, both operands depend on the same unknown address. The fixed shift lets the leaked word constrain the possible values of `A`. If those constraints identify a unique address, the leak reveals the addresses of both entries. The last entry presents a separate problem. Its successor is NULL, so the stored word exposes the position mask directly.

Reads raise a confidentiality question. What does a stored link reveal about a chunk's address? Writes raise a separate integrity question. Can changing that word alter which chunk the allocator selects, or even redirect a later allocation to an invalid address?

At the end of a list there is no successor to encode. The design can therefore avoid storing a mask and make the stopping decision independent of the terminal word. For links with a successor, the [remaining questions](#open-security-objectives-and-limitations) are how much information the encoding reveals and how often tampering can change an allocation's result.

## Design

### Terminal links

The allocator can identify the last entry from the remaining tcache count or a marker on the incoming fastbin reference. It stores a literal `NULL` in the last entry and ignores that word when selecting a successor.

| Free list | Shift for nonterminal links | How the allocator recognizes the last entry |
|---|---|---|
| Tcache | Each thread cache derives a shift from bits 12–15 of the TLS slot address `&tcache`. | The bin count determines whether the head has a successor. Traversal tracks how many entries remain. |
| Fastbins | Each arena derives its shift from bits 26–29 of its `malloc_state` address. | The incoming reference marks the last chunk, so the allocator stops without following that chunk's `fd`. |

### Variable shifts

We explored several ways to limit what an observer could learn from encoded links while keeping runtime overhead low. We chose to vary the shift because it preserves Safe-Linking's shift-and-XOR operation and requires only a small change to how the allocator computes the mask. Variable shifts aim to increase uncertainty rather than provide deterministic link integrity. Because larger shifts also narrow the mask, whether this trade-off improves security over stock glibc's fixed shift remains open.

The allocator derives the shift once per thread cache or arena. Both `PROTECT_PTR` and `REVEAL_PTR` reuse the cached shift, so the allocator can recover the original pointer by applying the same XOR mask again. This keeps shift selection out of individual link operations.

**Fastbin shift selection.** At [arena initialization](glibc-2.39-enhanced-safe-linking.patch#L95-L98), glibc sets `av->fastbin_shift = 12 + (((uintptr_t) av >> 26) & 0xF)`. On the tested x86-64 build, secondary heaps start on 64 MiB boundaries. Bit 26 is the first bit of that base address that alignment leaves free to vary. The same expression applies to the main arena. The [generated code](results/init-combined.asm) shows the one-time calculation. Alignment alone says nothing about the distribution of the selected bits.

### Why 16 shift values?

We kept [glibc's starting shift of 12](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L320-L331) and added a four-bit value directly. This gives **12–27**. Four bits are the most this rule can use while keeping every count below 32, the [C11 shift-count limit](https://www.open-std.org/jtc1/sc22/wg14/www/docs/n1570.pdf#page=113) for a 32-bit promoted operand. Five bits would allow 43. We chose direct extraction for simplicity. A different mapping at initialization could use another range, and we have no measurement showing that a one-time remapping would be costly.

**Mask width and entropy.** For a position with at most `w` significant bits, a valid unsigned right shift by `s` leaves at most `max(w − s, 0)` significant bits. If the shift discards every significant bit, the mask is zero and XOR leaves the value unchanged. Here `w` describes the value, while the C shift-count limit depends on the operand type.

At shift 27 the mask has at most 20 bits for a 47-bit address and five for a 32-bit address. Positions in the same aligned 128 MiB region share that mask at this shift. Actual uncertainty depends on the address distribution and prior observations. The selector width establishes neither four extra bits of entropy nor an optimal security range. We tested only x86-64. The choice of arena bits and 32-bit compatibility need separate validation on other targets.

### Why protect fastbins as well as tcache?

The fastbin extension keeps the patch in effect when a thread frees a burst of small chunks in the same size class. By default, each thread's tcache holds [seven chunks per size class](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L309-L313). Once that bin is full, [further eligible frees go to the arena's fastbin](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L4547-L4570). Fastbins have no corresponding count limit, so filling tcache alone does not send those chunks to the unsorted bin.

On the tested x86-64 glibc 2.39 build, the [default fastbin limit](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L836-L838) is **`0x80` bytes of internal chunk size**. Setting `glibc.malloc.mxfast=160` raises it to the [maximum of `0xa0` bytes](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L1733-L1736). After [overhead and alignment](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L1314-L1317), the corresponding maximum `malloc` requests are `0x78` and `0x98` bytes, respectively.

The patch covers links in both lists. Later, [`malloc_consolidate`](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L4871-L4899) can drain fastbins and place the resulting chunks in the unsorted bin or merge them into the top chunk. The patch does not protect unsorted-bin links.

## Established security guarantees

The [proof report](security/README.md) establishes two properties of the **current terminal word**. Neither requires a secret shift.

- **Reading a known terminal link.** The allocator stores zero. Provided the word is unchanged and its terminal status is already known, reading it adds zero information about the address, shift or mask. With the same prior information, this [strictly reduces optimal success at guessing the stock position mask](security/README.md#3-what-a-terminal-word-reveals) whenever at least two masks were possible. This comparison covers that field alone.
- **Changing only terminal links.** For the same initial lists and legal operation sequence, [the selected chunk identities stay the same](security/README.md#4-selection-after-terminal-writes) if writes affect only current terminal words. This applies to lists of any length. It assumes intact counts, incoming markers and nonterminal links, distinct owned chunks, sufficient capacity and no count overflow. It says nothing about returned payload contents.

The [fastbin history proof](security/README.md#5-atomic-fastbin-publication-and-detachment) also assumes valid node lifetimes, current successor snapshots for successful unmarked removals and exclusive ownership of detached chains.

**What was checked.** Coq checks mathematical models. Z3 checks manually transcribed expressions. Tests exercise extracted helpers and private builds. [A proof that the compiled C and inline assembly implement these models](security/README.md#12-verification-record-and-reproduction) remains open for both sequential and concurrent execution.

## Open security objectives and limitations

### Where the terminal guarantees stop

The threat model permits observations and writes at multiple positions. A chunk's position can change with the allocation history. The selection theorem covers changes confined to the last link at the time of each write. It does not establish integrity for the full writable payload, including nonterminal links and other tcache metadata. In particular, the theorem assumes valid ownership throughout the trace and does not establish double-free prevention.

**Fastbin marker trade-off.** Tcache keeps its count outside the payload. Fastbins carry the terminal marker in the incoming reference, which can itself be part of a writable link. The allocator relies on that marker to decide when to stop. If the marker is set on a nonterminal reference, traversal stops prematurely without reading that chunk's `fd`. If the marker is cleared on a terminal reference, the allocator decodes the terminal chunk's `fd` as the next reference instead of stopping. Direct allocation and tcache refill have different validation paths. The [selection theorem](security/README.md#4-selection-after-terminal-writes) assumes valid incoming references in both paths.

On the tested 16-byte alignment, the [fastbin alignment check](security/README.md#alignment-and-selector-checks) accepts two low-bit patterns instead of one. Under a uniform four-bit input, the fraction passing this check increases from 1/16 to 2/16. This is a property of one check. It does not quantify the probability of an invalid allocation.

### Address confidentiality

**An initially unknown address need not remain ambiguous.** The unrestricted model allows two possible layouts with different target addresses and distinguishable observation records. If those are the only two possibilities, the observer starts without the address and can distinguish the layouts after observing the record. This refutes the universal claim for the unrestricted model. It does not establish what a single link reveals on a particular build.

- **Existence.** Consider all layouts consistent with the prior information and the complete record, including any known distances and alignment requirements. If those layouts agree on one address, that record identifies it, even if several shifts remain possible. A single such record refutes a universal guarantee. Checking this [criterion](security/README.md#6-address-ambiguity-and-the-limits-of-marginal-data) requires knowing which states are feasible, without assigning relative probabilities to them.
- **Frequency.** How often does a record identify an address? How often does one candidate dominate even when several remain? These questions require probabilities for the layouts and observations. The open comparison is the average success of an optimal guess under matched workloads, prior knowledge and observation rules for stock and patched glibc.

The [finite example](results/observations.md#a-uniform-distribution-before-observation) illustrates the distinction with initially unknown labels. It does not estimate address recovery rates for glibc.

### Single-attempt tampering resistance

The goal is to bound the probability of redirecting one allocation after the allowed observations. In the [one-attempt experiment](security/README.md#one-attempt-experiment), the attacker chooses a target address, one intervention and the request to evaluate. Comparisons use the same permitted interventions, subsequent operations and set of valid results.

An attempt succeeds if tampering causes `malloc` to return an attacker-chosen address outside the set of valid results for that request. Rejection or process termination before that return counts as failure. We exclude retries from this measure without assuming that every failed attempt terminates the process.

A numerical bound for glibc still requires concrete limits on writes and calls, a model of the checks leading to a return and a distribution over the remaining states.

### What the four-bit selector establishes

**The patch has no established 1/16 bound on invalid returns.** The [conditional theorem](security/README.md#8a-when-does-one-in-sixteen-apply) requires two separate properties.

1. **Uniformity after observation.** Holding prior information fixed, every shift must still have probability 1/16 after every feasible record. Even a perfectly uniform starting distribution satisfies this requirement only if the record is independent of the shift. A record that rules out any shift gives it posterior probability zero. In an [exact enumeration of 256 outcomes](results/observations.md#a-uniform-distribution-before-observation), two experiments have identical marginal frequencies, yet only one preserves conditional uniformity.
2. **At most one successful shift per decision.** Different shift counts need not produce distinct masks. Equal masks alone do not show that the same decision produces an invalid return under both shifts. That conclusion depends on the complete allocator state, the permitted intervention and the subsequent checks. The condition applies to the whole decision, which can involve multiple payload changes. It remains unproved for invalid returns.

### What the shift measurements test

Uniformity after every record implies marginal uniformity by averaging over records. The [tcache](tests/verify.py#L37) and [fastbin](tests/inspect_gdb.py#L64) fixtures both leave address randomization enabled in GDB. The studies test the marginal distribution under the sampling assumptions in the proof report.

- [Initial validation](security/README.md#11a-do-the-recorded-shifts-look-uniform) rejected exact uniformity for the five-thread tcache mixture in both builds. The fastbin tests in this study were inconclusive.
- The [tcache follow-up](security/README.md#11b-does-aslr-make-the-tcache-shift-uniform) separated the main thread from four workers and did not retest fastbins. The tests rejected uniformity for the pooled workers in both builds and both guard settings (adjusted p-value bounds below 0.000001). The [most frequent worker shift](security/role-counts.csv) accounted for 593 of 4,096 observations (14.48%) in the generic C build with a 64 KiB guard. A uniform distribution assigns 6.25% to each fixed shift. Main-thread tests were inconclusive.

The [empirical total variation distance between main-thread and worker distributions](results/observations.md#comparing-thread-roles) ranged from 8.89% to 10.47% across the four configurations. These distances are descriptive. Sampling variation alone can produce a positive distance even when the underlying distributions are identical. The histograms contain no individual link observations and cannot measure the posterior distribution after a read.

The [benefit of withholding a shift](security/README.md#8b-strict-improvement-without-uniformity) compares the same patch with and without disclosure. It does not measure improvement over stock glibc.

## Performance against stock glibc 2.39

The **original three-build benchmark** set a 6% overhead target for tcache and fastbins together. The 5% column retains the earlier tcache-only reference point. The tables in this section compare the [BMI-enabled build](#apply-the-patch) (`combined`) with stock glibc (`base`). Neither the original nor the five-build follow-up allocator microbenchmark included the generic C build (`plaincombined`). Its [application timings](results/evaluation/README.md#5-application-benchmarks) do not supply the missing allocator measurements.

**38 of 40 configurations had medians at or below 6% in both rounds.** With default settings, 18 of 20 met this criterion. With tcache disabled, all 20 did. The table counts each round separately, giving 80 medians from 40 configurations.

| Setting | Medians | Min | Median | Max | Below 0% | ≤ 5% | ≤ 6% |
|---|---:|---:|---:|---:|---:|---:|---:|
| Default | 40 | +1.080% | +3.578% | +6.084% | 0 | 34/40 | 38/40 |
| Tcache disabled | 40 | -5.327% | +1.496% | +5.735% | 8 | 36/40 | 40/40 |
| Overall | 80 | -5.327% | +2.377% | +6.084% | 8 | 70/80 | 78/80 |

The [benchmark](benchmarks/bench.c) measures elapsed wall time for about four million allocation/free pairs per worker after warm-up. Each randomized block pairs a patched run with a stock run under the same conditions. We calculate `100 × (T_patched − T_stock) / T_stock` per pair and take the median of 31 pairs per configuration per round. The table gives each median equal weight and uses unrounded values for all counts. The [full results](results/conditions.md#combined--base) include individual intervals for all ten medians above 5%.

### Which results crossed the 6% threshold?

The upper endpoint of the individual 95% bootstrap interval was at or below 6% in **73 of 80** results (34/40 default and 39/40 with tcache disabled). The other seven results came from the four configurations below. Each cell gives the median and its interval in percent. The offset moves the benchmark caller by the indicated number of bytes.

| Setting | Workload | Threads | Offset (B) | Round 1 (%) | Round 2 (%) |
|---|---|---:|---:|---:|---:|
| Default | `burst` | 4 | 0 | +4.853 [+4.032, +6.462] | +4.939 [+3.827, +7.016] |
| Default | `burst` | 4 | 16 | +6.037 [+5.091, +6.338] | +5.975 [+5.362, +8.755] |
| Default | `overflow` | 1 | 16 | +6.084 [+5.679, +6.689] | +5.891 [+5.617, +6.502] |
| Tcache disabled | `mixed` | 1 | 0 | +5.735 [+5.475, +6.149] | +5.197 [+4.947, +5.625] |

Only the two 16-byte-offset rows had medians above 6%, both in round 1. Both round 2 intervals still extended above 6%. The intervals apply separately to each round and configuration. They provide no simultaneous 95% guarantee across the workload matrix.

### Workloads and test system

- `one` repeats a single 64-byte allocation and free. `resident` first allocates and frees seven 64-byte objects, then runs the same loop as `one` for warm-up and measurement.
- `burst` allocates seven 64-byte objects before freeing them. `overflow` uses 16 objects.
- `mixed` uses batches of 1–7 objects ranging from 16 to 1,024 bytes. In the [request count experiment](results/observations.md#counting-mixed-requests), 461,391 of 4,003,176 requests per worker (11.53%) fit the default fastbin size limit. The other 88.47% were too large for direct fastbin allocation even with tcache disabled. The 11.53% is an upper bound on the share served directly from fastbins. The tcache setting and allocator state determine the actual share.

The test system ran x86-64 Linux on an Intel Core i5-13600K. GCC 15.2 built glibc and GCC 13 built the benchmark. Tests used one or four pinned workers, two caller layouts 16 bytes apart, and either default settings or `glibc.malloc.tcache_count=0`.

### What the timings measure

All eight negative medians came from four-thread `one` and single-thread `burst` with tcache disabled. They remain in the summaries. In that setting, single-thread `burst` reached **−5.327%**, while single-thread `mixed` reached **+5.735%** despite its small share of fastbin-sized requests. These differences describe the complete builds. They do not show that extra link operations made allocation faster.

Two [comparisons with the tcache-only build](results/conditions.md) illustrate why attribution is difficult.

- With tcache disabled, the tcache-only build (`reset`) differed from stock by −1.437% to +2.876% across the per-round medians, even though the workload did not use tcache for link storage.
- With default settings, the seven-object `burst` fits in tcache after warm-up. For one thread and offset 0, `combined` took 4.236% and 3.446% longer than `reset` in the two rounds.

The [generated instructions](results/instructions.log) show differences in function placement and register saves inside libc. Moving the caller does not control those differences. The [stock-versus-stock experiment](results/variability.md) measures run-to-run variability within a build. Neither experiment isolates how much of the change comes from internal code layout, register allocation or other effects.

### Isolated operation costs

The following ranges cover paired operations at the tested depths, comparing `combined` with `base`. These tests start with the shift initialized and omit most allocator work. The percentages use a smaller baseline than a full `malloc`/`free` pair.

- [Tcache insertion and removal](results/tcache-summary.csv) added 0.156–0.390 ns per pair (+7.11% to +15.38%).
- [Tcache insertion during refill and removal](results/refill-summary.csv) added 0.121–0.296 ns per pair (+5.50% to +11.71%). This [test](tests/tcache.sh) isolates the refill insertion variant and excludes the rest of the refill loop.
- [Fastbin push and pop](results/operations-summary.csv) added 0.213–0.387 ns per pair (+14.64% to +25.19%).

[Raw measurements](results/raw.csv) · [Medians and confidence intervals](results/summary.csv) · [Percentiles](results/percentiles.md) · [Percentile calculation](benchmarks/percentiles.py)

## Allocator compatibility and validation

The patch preserves the public allocation API, chunk layout, arena locking and fastbin compare-and-exchange operations. On the [tested ABI](results/abi.log), the per-thread cache grew from 640 to 648 bytes. Each arena remained 2,200 bytes. The patch adds no per-chunk storage, locks or system calls.

| Check | Result |
|---|---|
| [Link handling](results/unit.log) | All 16 shifts, all 65,536 tcache count values and 8,448 removal cases passed. Fastbin tests confirmed that six different terminal word values all yielded a NULL successor. |
| [Allocator regression tests](results/combined.sum) | [Stock glibc](results/base.sum), the [generic C build](results/plaincombined.sum) and the BMI build each passed 194 checks, including 188 malloc checks and six build-wide checks. [Four test programs](#run-the-separate-allocator-regression-checks) used `-fno-builtin` in all three builds to preserve allocator calls. |
| [Concurrency](results/lifecycle-runs.log) | All 240 runs passed across three builds, arena limits of 1 and 4, and tcache limits of 0, 1, 7 and 8. Coverage included cross-thread frees, concurrent insertion and removal, refill, trimming, thread exit and fork. |

These checks cover the tested x86-64 system. External heap inspectors must recognize both fastbin reference patterns. The full glibc test suite and other architectures remain unverified.

## Apply the patch

Run these commands from the repository root with a fresh [glibc 2.39 source archive](https://ftp.gnu.org/gnu/glibc/glibc-2.39.tar.xz). The patch modifies only the extracted source tree.

```sh
tar -xf glibc-2.39.tar.xz
patch -d glibc-2.39 -p1 --fuzz=0 < glibc-2.39-enhanced-safe-linking.patch
```

**Generic C (`plaincombined`).** With the default x86-64 compiler target used here, the commands above prepare the generic C source. Skip the next step for this build. Compiler targets that define `__BMI__` or `__BMI2__` can select the corresponding instruction paths automatically.

**Measured BMI build (`combined`).** On x86-64 Linux with BMI1 and BMI2, run this additional command on a private patched tree **before building**.

```sh
benchmarks/enable.sh glibc-2.39/malloc/malloc.c
```

The [helper](benchmarks/enable.sh) checks CPU support and edits the file in place to define `SAFE_LINK_USE_SHRX` and `TCACHE_USE_BMI1`. The resulting build requires both features. The [benchmark script](benchmarks/reproduce.sh) prepares both versions automatically. It also applies the [tcache-only patch](benchmarks/tcache-only.patch) to a separate copy of stock glibc for comparison.

## Reproduce the results

### Replay the follow-up evaluation

Run `tests/replay_evaluation.sh` from the repository root to recompute the information metrics and timing summaries from the saved data and check the application manifests. To repeat the main experiment in a fresh private directory, use `benchmarks/evaluate.sh glibc-2.39.tar.xz 2 4 6 8 14`. The first four CPU IDs select allocator workers. The first and last select the two cores for compiler checks and application runs. See the [recorded environment](results/evaluation/environment.log) and [compiler requirements](tests/compiler_matrix.md). The coverage runner uses CPython 3.14. The [supplementary profiling instructions](results/evaluation/app-share.md#reproduce) cover a separate run with Callgrind and a native CPU sampler.

### Check the published data

The benchmark summaries and Python tests below require Python 3.10 or later. Run them from the repository root without compiling glibc.

```sh
python3 -B -m unittest discover -s tests
python3 -B benchmarks/measure.py summarize results/raw.csv | cmp - results/summary.csv
python3 -B benchmarks/measure.py report results/summary.csv | cmp - results/conditions.md
python3 -B benchmarks/percentiles.py results/raw.csv | cmp - results/percentiles.md
```

The separate [proof verification](security/README.md#12-verification-record-and-reproduction) requires Python 3.11+, Bash, Coq and Z3. Run `security/verify.sh` to check the proofs, fixed-width properties and saved shift statistics.

### Collect new measurements

Use the original source archive and four distinct CPU IDs available to the process. The example uses the CPU IDs from the published runs.

```sh
benchmarks/reproduce.sh glibc-2.39.tar.xz 2 4 6 8
```

The script checks the archive checksum, builds private copies of glibc and runs each with its matching loader. It writes new results to a temporary directory and prints the path. It leaves the system libc and the checked-in results untouched. Set `TMPDIR` to a filesystem with enough space for the source and build trees. Set `JOBS` to change the default of 12 parallel build jobs.

The measured configuration uses x86-64 Linux with BMI1 and BMI2, Bash, Python 3.10+, GCC, GCC 13 with gcov-13, GNU Make, binutils, gawk, Bison, patch, tar, xz and GDB with Python support. The inspection tests require permission to debug child processes. The build also needs the usual glibc development prerequisites, including Linux kernel headers. The [original hashes](results/builds.sha256) identify sources and binaries relative to the private build directory.

### Run the separate allocator regression checks

The benchmark script runs [13 selected glibc tests](tests/upstream.sh) per combined build. The 194 checks reported above come from a separate `subdirs=malloc` run. To repeat it, use a fresh source tree and a fresh build directory for each variant. For stock glibc, extract the archive without patching. For the two patched variants, follow [Apply the patch](#apply-the-patch). Run the following from the directory containing `glibc-2.39/`, one variant at a time.

```sh
mkdir build
cd build
../glibc-2.39/configure --prefix=/usr --disable-werror CFLAGS="-O2 -g -U_FORTIFY_SOURCE"
cat >configparms <<'EOF'
CFLAGS-tst-aligned-alloc.c += -fno-builtin
CFLAGS-tst-aligned-alloc-static.c += -fno-builtin
CFLAGS-tst-compathooks-on.c += -fno-builtin
CFLAGS-tst-malloc-too-large.c += -fno-builtin
EOF
make -j12
TIMEOUTFACTOR=4 make -j2 subdirs=malloc check
```

The four per-source flags preserve allocator calls in the test programs. They leave the allocator's build flags unchanged. Compare `build/tests.sum` with the corresponding [stock](results/base.sum), [generic C](results/plaincombined.sum) or [BMI](results/combined.sum) summary. The archived runs include 188 malloc checks and six build-wide checks.

## License and attribution

[LICENSE](LICENSE) is a copy of glibc 2.39's `COPYING.LIB`. The upstream `malloc/malloc.c` notice credits the Free Software Foundation, Inc. (1996–2024) and the GNU Toolchain Authors and specifies the GNU Lesser General Public License, version 2.1 or later.
