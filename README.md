# Safe-Linking with variable shifts for glibc 2.39

This [patch](glibc-2.39-enhanced-safe-linking.patch) changes how glibc 2.39 protects links between freed chunks in tcache and fastbins. It stores a literal `NULL` at the end of each list and varies the Safe-Linking shift for entries with a successor. All changes are confined to `malloc/malloc.c`.

[Security proofs](security/README.md) · [PDF](security/proofs.pdf) · [Apply the patch](#apply-the-patch) · [Reproduce the results](#reproduce-the-results)

## Threat model

The attacker chooses allocation sizes and the order of `malloc` and `free` calls. They can predict the order of chunks in each free list.

A use-after-free (UAF) bug lets the attacker read and write the payloads of multiple freed chunks. **The attacker can access a chunk through the UAF only while it is in tcache or a fastbin.**

For each such chunk, reads and writes are confined to the bytes from the start of the link field up to, but excluding, the next physical chunk's header. The attacker has no direct access to chunk headers, tcache control structures, arena state, the process memory map or arbitrary addresses.

## Why predictable chunk spacing matters

The attacker may know the distance between two chunks even when address space layout randomization (ASLR) hides their absolute addresses. The UAF bug lets the attacker read and overwrite the encoded link between them.

In [stock glibc 2.39](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L320-L331), let `A` be the address of a tcache entry's `next` field and `Δ` the signed offset from that field to the next entry. The stored word `E` satisfies

```text
E = (A >> 12) XOR (A + Δ)
```

With a known offset, both operands depend on the same unknown address. The fixed shift lets the leaked word constrain the possible values of `A`. If those constraints identify a unique address, the leak reveals the addresses of both entries. The last entry presents a separate problem. Its successor is NULL, so the stored word exposes the position mask directly.

**Impact on tcache.** If the leak reveals the address of the link field, an attacker who can also overwrite `tcache_entry.next` through the UAF may be able to make a later `malloc` return an address of their choosing.

**Impact on fastbins.** Overwriting a fastbin chunk's `fd` may allow an attacker to make a later `malloc` return a chunk of their choosing. When allocating directly from a fastbin, [`_int_malloc`](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L3918-L3940) checks the chunk's alignment and size class. These checks limit which chunks glibc will accept, making this attack harder to carry out reliably.

## Security objectives

### Address confidentiality

The first goal is to prevent an attacker from uniquely determining a chunk's address, even when they can read multiple links and know the distances between chunks.

### Single-attempt tampering resistance

Even when several addresses remain plausible, a single guess can succeed. The second goal is to establish a nontrivial upper bound on the probability that an attacker can redirect an allocation in **one attempt** after observing everything the threat model permits.

An attempt succeeds if tampering causes `malloc` to return an attacker-chosen address outside the set of valid results for that request. Rejection or process termination before that return counts as failure. We exclude retries from this measure without assuming that every failed attempt terminates the process.

## What the patch protects

The [proof report](security/README.md) covers the link representation, sequential list operations and fastbin publication under explicit snapshot and lifetime assumptions. It also explains why the measured shift frequencies alone cannot establish the improvement over stock glibc.

**The verified protection covers the last entry in each list.** Its link contains `NULL`, so reading it reveals no address-derived mask. As long as the tcache count or incoming fastbin marker remains intact, overwriting that word alone cannot change the successor the allocator selects. This holds even if the attacker knows the address.

For entries with a successor, `PROTECT_PTR` and `REVEAL_PTR` use a cached shift from 12 through 27. **Both objectives remain unproven for these links.** The table shows how each list chooses its shift and identifies its last entry.

| Free list | Shift for nonterminal links | How the allocator recognizes the last entry |
|---|---|---|
| Tcache | Each thread cache derives a shift from bits 12–15 of the TLS slot address `&tcache`. | The bin count determines whether the head has a successor. Traversal tracks how many entries remain. |
| Fastbins | Each arena derives its shift from bits 26–29 of its `malloc_state` address. | The incoming reference marks the last chunk, so the allocator stops without following that chunk's `fd`. |

**Fastbin shift selection.** During [arena initialization](glibc-2.39-enhanced-safe-linking.patch#L95-L98), glibc computes `av->fastbin_shift = 12 + (((uintptr_t) av >> 26) & 0xF)` once for each main or secondary arena. Secondary heaps in the tested x86-64 build start on 64 MiB (2²⁶-byte) boundaries. Bit 26 is the first bit of the heap base that can vary with this alignment.

Right-shifting by **26** and masking with `0xF` selects those four address bits. Adding 12 to their value produces the **12–27** shift count shared by all threads using the arena. For each nonterminal chunk `p`, the allocator computes the XOR mask as `(uintptr_t) &p->fd >> av->fastbin_shift`. The [generated instructions](results/init-combined.asm) show that the bit extraction runs once during arena initialization. Each link operation reuses the cached value.

**ASLR alone cannot guarantee link integrity.** The 16 possible shifts include the original value of 12 and can repeat across caches or arenas. Larger shifts also let more link positions share a mask. XOR provides no authentication. Having 16 possible shifts does not establish a 1-in-16 upper bound on success in a single attempt.

### Why protect fastbins as well as tcache?

The fastbin extension keeps the patch in effect when a thread frees a burst of small chunks in the same size class. By default, each thread's tcache holds [seven chunks per size class](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L309-L313). Once that bin is full, [further eligible frees go to the arena's fastbin](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L4547-L4570). Fastbins have no corresponding count limit, so filling tcache alone does not send those chunks to the unsorted bin.

On the tested x86-64 glibc 2.39 build, the [default fastbin limit](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L836-L838) is **`0x80` bytes of internal chunk size**. Setting `glibc.malloc.mxfast=160` raises it to the [maximum of `0xa0` bytes](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L1733-L1736). After [overhead and alignment](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L1314-L1317), the corresponding maximum `malloc` requests are `0x78` and `0x98` bytes, respectively.

The patch covers links in both lists. Later, [`malloc_consolidate`](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L4871-L4899) can drain fastbins and place the resulting chunks in the unsorted bin or merge them into the top chunk. The patch does not protect unsorted-bin links.

### Why 16 shift values?

Both tcache and fastbins use **16 shifts (12–27)**, the largest power-of-two range starting at 12 that keeps every shift count valid for a 32-bit left operand. The lower bound follows [glibc 2.39's 4 KiB page assumption](https://github.com/bminor/glibc/blob/glibc-2.39/malloc/malloc.c#L320-L331). [C11 §6.5.7, paragraph 3](https://www.open-std.org/jtc1/sc22/wg14/www/docs/n1570.pdf#page=113) requires the shift count to be less than the width of the promoted left operand.

For a 32-bit operand, 20 counts are available from 12 through 31. The patch extracts `k` address bits and adds 12 directly, so all $2^k$ values must fit without a separate range check or remapping.

$$
12 + (2^k - 1) < 32 \quad\Longrightarrow\quad 2^k \le 20 \quad\Longrightarrow\quad k \le 4
$$

Four bits give a maximum shift of 27. Five bits would allow shifts up to 43. This calculation bounds the number of choices for this implementation. It does not prove that 16 choices maximize security or add four bits of address entropy. We tested only x86-64, so 32-bit compatibility remains unverified.

## Performance against stock glibc 2.39

**78 of 80 condition medians met the 6% overhead target.** For 73 of the 80 medians, the upper endpoint of the 95% bootstrap confidence interval was also at or below 6%.

The [benchmark](benchmarks/bench.c) measures wall-clock time for about four million allocation/free pairs per worker after warm-up. We calculate overhead for each pair of runs in the same randomized block before computing any summary statistics.

```math
\text{Overhead}~(\%) = \frac{T_{\text{patched}} - T_{\text{stock}}}{T_{\text{stock}}} \times 100
```

Here, $T_{\text{stock}}$ is the elapsed time for stock glibc 2.39 and $T_{\text{patched}}$ is the elapsed time for the patched build under the same conditions.

We tested 40 combinations of workload, thread count, caller layout and tcache setting in two rounds. Each combination contributes one median per round, calculated from 31 paired runs to reduce the influence of transient timing variations.

| Configuration | Condition medians | Median | Max | ≤ 5% | ≤ 6% |
|---|---:|---:|---:|---:|---:|
| Default | 40 | +3.578% | +6.084% | 34/40 | 38/40 |
| Tcache disabled | 40 | +1.496% | +5.735% | 36/40 | 40/40 |
| Overall | 80 | +2.377% | +6.084% | 70/80 | 78/80 |

**Median** and **Max** give the median and maximum of the per-round results in each row. The last two columns show how many condition medians met each threshold before rounding.

Both results above 6% occurred in the first round with default settings and a 16-byte caller offset. Four-thread `burst` measured +6.037% (95% bootstrap interval of +5.091% to +6.338%) and single-threaded `overflow` measured +6.084% (+5.679% to +6.689%). In the second round, the same configurations measured +5.975% and +5.891%, respectively.

The supplementary benchmark results include [unfiltered measurements](results/raw.csv), [percentiles for condition medians and individual runs](results/percentiles.md) and an [analysis of run-to-run variability](results/variability.md).

### Workloads and test system

- `one` repeats a single 64-byte allocation and free. `resident` first allocates and frees seven 64-byte objects.
- `burst` allocates seven 64-byte objects before freeing them. `overflow` uses 16 objects.
- `mixed` uses batches of 1–7 objects ranging from 16 to 1,024 bytes. Some requests exceed the fastbin size range.

The test system ran x86-64 Linux on an Intel Core i5-13600K. GCC 15.2 built glibc and GCC 13 built the benchmark. The measured patch used BMI1 and BMI2. Tests used one or four pinned workers, two caller layouts 16 bytes apart, and either default settings or `glibc.malloc.tcache_count=0`.

The [isolated fastbin test](results/operations-summary.csv) measured an additional 0.213–0.387 ns per push/pop pair (+14.64% to +25.19%). It excludes locking and most allocator work, so its percentage uses a smaller baseline.

[Condition medians and confidence intervals](results/conditions.md) · [Percentile calculation](benchmarks/percentiles.py)

## Allocator compatibility and validation

The patch preserves the public allocation API, chunk layout, arena locking and fastbin compare-and-exchange operations. On the [tested ABI](results/abi.log), the per-thread cache grew from 640 to 648 bytes. Each arena remained 2,200 bytes. The patch adds no per-chunk storage, locks or system calls.

| Check | Result |
|---|---|
| [Link handling](results/unit.log) | All 16 shifts, all 65,536 tcache count values and 8,448 removal cases passed. Fastbin tests confirmed that six different terminal word values all yielded a NULL successor. |
| [Allocator regression tests](results/combined.sum) | [Stock glibc](results/base.sum), the [generic C build](results/plaincombined.sum) and the BMI build each passed 194 checks, including 188 malloc checks and six build-wide checks. Four test programs used `-fno-builtin` in all three builds to preserve allocator calls. |
| [Concurrency](results/lifecycle-runs.log) | All 240 runs passed across three builds, arena limits of 1 and 4, and tcache limits of 0, 1, 7 and 8. Coverage included cross-thread frees, concurrent insertion and removal, refill, trimming, thread exit and fork. |

The review found no new dependency on lock ordering or reproducible regression for valid allocator calls on this system. The fastbin marker changes the private list representation. On the tested 16-byte alignment, validation accepts two low-bit patterns, and external heap inspectors must account for both. The reported performance applies to the BMI-enabled build only. Other architectures and the full glibc test suite remain unverified.

## Apply the patch

Run these commands from the repository root with a fresh [glibc 2.39 source archive](https://ftp.gnu.org/gnu/glibc/glibc-2.39.tar.xz). The patch modifies only the extracted source tree.

```sh
tar -xf glibc-2.39.tar.xz
patch -d glibc-2.39 -p1 --fuzz=0 < glibc-2.39-enhanced-safe-linking.patch
```

The [tcache-only patch](benchmarks/tcache-only.patch) is a comparison build for the benchmarks. Both patches start from stock glibc. Apply only the root patch for the combined implementation.

## Reproduce the results

Run `security/verify.sh` from the repository root to check the Coq proofs, Z3 properties and recorded shift statistics. The [verification instructions](security/README.md#12-verification-record-and-reproduction) list the dependencies and optional C and GDB checks.

To verify the published measurements without compiling glibc, run the following commands from the repository root with Python 3.10 or later.

```sh
python3 -B -m unittest discover -s tests
python3 -B benchmarks/measure.py summarize results/raw.csv | cmp - results/summary.csv
python3 -B benchmarks/percentiles.py results/raw.csv | cmp - results/percentiles.md
```

To collect new measurements, use the original source archive and four distinct CPU IDs available to the process. The example uses the CPU IDs from the published runs.

```sh
benchmarks/reproduce.sh glibc-2.39.tar.xz 2 4 6 8
```

The [script](benchmarks/reproduce.sh) checks the archive checksum, builds private copies of glibc and runs each with its matching loader. It writes new results to a temporary directory and prints the path. It leaves the system libc and the checked-in results untouched. Set `TMPDIR` to a filesystem with enough space for the source and build trees. Set `JOBS` to change the default of 12 parallel build jobs.

The measured configuration uses x86-64 Linux with BMI1 and BMI2, Bash, Python 3.10+, GCC, GCC 13 with gcov-13, GNU Make, binutils, gawk, Bison, patch, tar, xz and GDB with Python support. The inspection tests require permission to debug child processes. The build also needs the usual glibc development prerequisites, including Linux kernel headers.

The script runs the project tests and 13 selected glibc malloc tests per combined build. The 194-check summaries in [Allocator compatibility and validation](#allocator-compatibility-and-validation) come from separate glibc regression runs. The [original build hashes](results/builds.sha256) identify the sources and binaries used in the published experiment. Their paths refer to the private build directory.

## License and attribution

[LICENSE](LICENSE) is a copy of glibc 2.39's `COPYING.LIB`. The upstream `malloc/malloc.c` notice credits the Free Software Foundation, Inc. (1996–2024) and the GNU Toolchain Authors and specifies the GNU Lesser General Public License, version 2.1 or later.
