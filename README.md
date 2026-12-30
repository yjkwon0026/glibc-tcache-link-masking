# Random per-tcache Safe-Linking mask for glibc master (RFC)

Reading a freed tcache entry can reveal heap addresses in stock glibc. This [RFC v3 patch](patches/0001-malloc-Use-a-random-per-tcache-mask-for-Safe-Linking.patch) stores terminal links as zero and uses one mask per cache. In the x86-64 tests, a single nonterminal link no longer revealed the heap base when the cache and successor shared a thread heap. The patch does not authenticate links. On the i5-13600K, the small-bin four-slot loop took about 10% longer on performance cores. With 16 workers, `bench-malloc-thread` took 1.14% longer and spent 2.00% more cycles in `malloc` and `free` combined.

**RFC status.** This is a proposal for glibc master. The patch changes 99 lines of `malloc.c` (68 added, 31 removed) and adds `malloc/tst-tcache-link-mask`. The stock and patched builds use master commit `7fd45ac385265c8dab12d562c43fcd32709c7b21` (2.44.9000). I used AI assistance for code, testing, analysis and drafting.

[Build and test](#build-and-test) · [Limits](#known-limits) · [Performance](#performance) · [Summary CSV](results/benchmarks.csv) · [Matched observations](results/paired-times.csv) · [Function cycles](results/function-cycles.csv) · [Instruction counts](results/instructions.csv)

## Threat model

ASLR initially hides absolute addresses. The attacker chooses allocation sizes and the order of `malloc` and `free` calls, predicts the order of entries in each free list and may know signed offsets between chunks.

- A use-after-free bug allows reads and writes to multiple freed payloads **only while each chunk is in tcache**.
- Access begins at the link field and stops immediately before the next physical chunk's `mchunk_prev_size`. Both words of the next header are excluded, even if a live allocation's usable size would extend into the first word.
- The attacker has no direct access to chunk headers, tcache control structures, arena state, the process memory map or arbitrary addresses.

## Link representation

Let `A` be the address of the link field and `D` its signed offset to the successor. Let `C` be the address of the cache structure and `R` a `random_bits()` value. The mask of the cache is `M = (C XOR R) | 1`, as wide as a pointer. Bin heads are plain pointers, and an empty head holds `M`. Only entry links are encoded.

| Entry | Stock stored word | Patched stored word |
| --- | --- | --- |
| Terminal | `A >> 12` | `M XOR M = 0` |
| Nonterminal | `(A >> 12) XOR (A + D)` | `M XOR (A + D)` |

**Terminal links.** Stock reveals the link's 4 KiB region without any offset information. The patched word is always zero and reveals neither an address nor the mask. Encoding NULL instead would expose `M`.

**Nonterminal links in a thread arena.** With a known offset, both stock operands depend on the same unknown address. One link reveals both addresses if only one candidate pair remains. The default alignment of thread heaps is 64 MiB on x86-64 and 1 MiB on i686. When the cache and successor share a thread heap, the heap base cancels in `C XOR (A + D)`.

**Nonterminal links in the main arena.** In the x86-64 PIE runs, the upper 32 bits of the stored link were nonzero in 100% of stock processes and 0% of patched processes. In non-PIE runs they were zero for both builds. The main arena lacks the thread heap alignment guarantee, so carries can still depend on its address. In a model with a known page offset and known distances, one patched link leaves about 2^17 to 2^20 candidates for address bits 12 to 31.

Links were read from 10,000 processes per library and program type, on x86-64 with ASLR. The attacker was assumed to know the heap positions and, for forging, the process layouts seen in all other runs. The forging chances are ranges over two series, both program types (PIE and non-PIE) and both targets.

| One link read in the same thread heap as the cache | Stock | Patched |
| --- | ---: | ---: |
| Address recovered | 100% | 0% |
| Part of address bits 32 to 47 visible | 100% | 0% |
| Estimated chance to forge a link to TLS or a libc function | 1/15,000 to 1/17,000 | 1/40,000 to 1/50,000 |

## Known limits

- **Chunks in another heap.** The heap addresses do not cancel if a chunk lies in another heap than the cache, for example because a thread frees a chunk of the main arena. In a non-PIE program, such a link shows bits 32 to 47 of the thread heap address. Together with a link to one of the thread's own chunks, it left 17 possible heaps in the test above.
- **Several links.** XORing two words from one cache cancels the mask and reveals the XOR of the targets. With known distances, several links reveal roughly the address bits below the largest distance. In a thread heap this can give the position of the chunks in the heap, but not the address of the heap.
- **Predictable random bits.** `random_bits()` reads the clock and is not cryptographically secure. The four bytes of its result always XOR to zero, so it has at most 24 bits of entropy. Samples may be correlated or repeated, and a stuck clock yields a predictable value. Without ASLR, these bits are the only unknown part of the mask.
- **Integrity.** The scheme does not authenticate links. Moving an encoded link within one cache preserves its decoded value, and writing zero to a link ends the list there. An attacker who reads a link and knows how two addresses relate can redirect it, as with stock. Checks are those of stock: `malloc`, `calloc` and thread exit abort on an unaligned entry before using it. Walks through large bins and aligned lookups read the size of each entry before checking its alignment, so a corrupt link there can crash without a diagnostic.

### Overwriting without reading

The following comparison considers write-only access outside the read/write threat model. The estimates for a **full-word overwrite** assume known positions within the same heap. On the test system, the stock model estimated about 2^18 possible heap bases in a thread arena and at least 2^28 in the main arena of a PIE program. The patched model has at most 2^24 possible values of `random_bits()`. These counts do not measure protection against partial overwrites.

A separate test covered **overwrites of the least significant byte** on the same stock and patched builds. Each cell counts how often `malloc` returned the specified address in 4,000 trials with a fixed value from another process.

| Arena | Stock | Patched |
| --- | ---: | ---: |
| Thread | 4,000 / 4,000 | 24 / 4,000 |
| Main | 20 / 4,000 | 33 / 4,000 |

The observed count fell in the thread arena and rose in the main arena. In the main arena, the mask's fixed low bit leaves one fewer bit of uncertainty for the low byte. Under a uniform model the corresponding probabilities are 1/256 for stock and 1/128 for the patch. The counts above describe only the tested setup.

## Implementation

- The mask is odd, so it never equals a chunk address. Tests against NULL become tests against `TCACHE_END`. The two dummy caches stay all zero, because a zero head equals a zero mask.
- `tcache_link_mask` computes `((uintptr_t) tcache ^ random_bits ()) | 1` after the cache has been allocated and preserves `errno`. `tcache` is the address of the cache structure, not of the thread-local variable that points to it. The address is not shifted, so that its upper bits cancel as well.
- The low 32 bits of the mask must have 8 to 24 set bits. Stock applies a similar check to `tcache_key`. `tcache_init` can run under an arena lock, so retries stop after 8 attempts. XORing the last sample with `0xaaaaaaaa` then gives 9 to 23 set bits and keeps the mask odd.
- Everything else is left as in stock, including how bin heads are read and written.
- Fork copies the calling thread's cache and mask. Mask generation adds no startup `getrandom` request.
- Thread exit drains the cache with its saved mask. The mask stays in the freed cache structure, which the threat model places out of reach.
- On x86-64, `tcache_perthread_struct` grows from 760 to 768 bytes. `.rodata` grows by 32 bytes, and `.data.rel.ro`, `.relr.dyn` and thread-local storage keep their sizes.

## Alternatives considered

- **`random_bits()` alone.** An earlier revision used a 32-bit mask from this source only. One link from a thread arena and the known position of its target gave the address in every process, because the four bytes of the mask are not independent. Address bits above bit 31 stayed visible.
- **The cache address alone.** Thread heap addresses would cancel as well, but links could be forged from known heap positions without reading one.
- **A shifted cache address.** With `>> 12` as in stock, the upper bits do not cancel, and both operands of the encoding again depend on one unknown address.
- **Addresses outside the heap.** The addresses of thread-local variables, libc data and stack variables have a fixed distance to valuable targets, so a link to such a target could be forged without knowing any absolute address.
- **OR or AND instead of XOR.** Either exposes the random bits wherever the address bit is known to be zero (OR) or one (AND).
- **Encoded bin heads.** Masking the heads as well and storing NULL as zero removes the end marker and simplifies the list walks. Stored links are identical. The comparison used the earlier 32-bit mask on the same commit and host (36 pairs per workload). With encoded heads, batches of 25 at 64 B in the main arena ran 2.9% faster before thread creation and 8.8% faster afterwards. The four-slot loop ran 2.7% faster at 2 KiB and 3.1% faster at 8 KiB. Batches of 25 at 1 KiB took 2.6% to 9.7% longer across the three arena and threading configurations. This slowdown repeated in all three runs, so the RFC keeps plain heads.

## Performance

Each percentage is the median of `100 × (patched / stock − 1)` in time per iteration over 36 matched blocks. Negative values mean faster. `Faster` counts the blocks in which the patched library was faster.

| Driver | Cores | Workload | Patched vs stock | Faster |
| :--- | :---: | :--- | ---: | ---: |
| `tcache` | P | 64 B, 4-slot | +10.72% | 1/36 |
| `tcache` | P | 64 B, 1-slot | −1.41% | 24/36 |
| `tcache` | P | 1 KiB, 4-slot | +10.04% | 1/36 |
| `tcache` | P | 1 KiB, 1-slot | −0.81% | 21/36 |
| `tcache` | E | 64 B, 4-slot | +2.64% | 7/36 |
| `tcache` | E | 64 B, 1-slot | +2.88% | 10/36 |
| `tcache` | P | 2 KiB, 4-slot (`2 MiB` limit) | −0.11% | 19/36 |
| `tcache` | P | 2 KiB, 1-slot (`2 MiB` limit) | +1.59% | 11/36 |
| `tcache` | P | 8 KiB, 4-slot (`2 MiB` limit) | −0.71% | 21/36 |
| `tcache` | P | 8 KiB, 1-slot (`2 MiB` limit) | +1.30% | 8/36 |
| `simple` | P | 64 B, single-thread (×25) | +3.10% | 9/36 |
| `simple` | P | 64 B, single-thread (×100) | +3.45% | 6/36 |
| `simple` | P | 64 B, single-thread (×400) | +1.59% | 3/36 |
| `simple` | P | 64 B, main arena after thread creation (×25) | −5.36% | 31/36 |
| `simple` | P | 1 KiB, single-thread (×25) | +1.45% | 11/36 |
| `simple` | P | 1 KiB, single-thread (×400) | −0.44% | 25/36 |
| `simple` | P | 1 KiB, main arena after thread creation (×25) | −2.90% | 35/36 |
| `thread` | Hybrid | 16 workers, mixed sizes | +1.14% | 14/36 |

Driver names refer to `bench-malloc-tcache`, `bench-malloc-simple` and `bench-malloc-thread`. `P` and `E` denote performance and efficiency cores. `Hybrid` allows all cores (`0–19`). Only the 2 KiB and 8 KiB workloads set `glibc.malloc.tcache_max=2097152`. All other `simple` batches stayed between `−1.05%` and `+2.54%`.

To separate the design from code placement, the same drivers were also run with the code of `malloc` and `free` moved by 0, 16, 32 and 48 bytes, without changing any instruction (12 pairs each).

**Four-slot loop.** `malloc` and `free` must load the mask, whereas stock derives its mask from an address already in a register. This makes the four-slot P-core loops about 10% slower for small bins. All three runs agree on this to within 1.3 percentage points, and moving the code gave +9.1% to +11.2%. Large bins changed by less than 1%. The earlier revision with a 32-bit mask was about 7% slower there, although it executes the same number of instructions. The cause of this difference is unknown. The E-core result varied between +0.7% and +4.0% in the three runs and between −0.2% and +6.2% with moved code.

**One-slot loop.** The small-bin one-slot result on P cores is not stable. Its median was +5.2% at 1 KiB in the first run and −1.7% in the other two.

**Batches in the main arena.** Single-threaded `simple` batches of 64 B are up to 3.5% slower. Batches of 25 after a thread has been created were faster than stock. **This should not be credited to the design.** Another build whose `malloc` and `free` had the same instructions at other addresses was 4.34% slower at 64 B, and moving this one by 16 bytes gave +2.6% and +3.7% in two series. The cause is unknown.

**Threads.** `bench-malloc-thread` with 16 workers was +0.5%, +0.9% and +1.4% slower in the three runs, and +0.6% to +3.2% with moved code.

**Cycles inside `malloc` and `free`.** These are user cycles per iteration of `bench-malloc-thread`, sampled with `perf` in separate runs. Changes are medians of paired ratios.

| Workers | Function | Stock | Patched | Change | Fewer cycles |
| ---: | :--- | ---: | ---: | ---: | ---: |
| 1 (P cores) | `malloc` | 12.52 | 13.15 | +5.06% | 1/36 |
| 1 (P cores) | `free` | 10.43 | 10.31 | −1.14% | 21/36 |
| 1 (P cores) | Both | 23.02 | 23.43 | +1.88% | 2/36 |
| 16 (all cores) | Both | 29.90 | 30.51 | +2.00% | 0/18 |

**Instructions and loads.** These are retired user events per `malloc`/`free` pair in the four-slot loop of `bench-malloc-tcache` on P cores, including the loop itself. Each value is the median of 12 `perf` runs. The one-slot loop shows the same differences.

| Block size | Event | Stock | Patched | Change |
| :--- | :--- | ---: | ---: | ---: |
| 64 B, 1 KiB | Instructions | 81 | 80 | −1 |
| 64 B, 1 KiB | Loads | 20 | 22 | +2 |
| 64 B, 1 KiB | Stores | 10 | 10 | 0 |
| 2 KiB, 8 KiB (`2 MiB` limit) | Instructions | 105 | 108 | +3 |
| 2 KiB, 8 KiB (`2 MiB` limit) | Loads | 24 | 27 | +3 |
| 2 KiB, 8 KiB (`2 MiB` limit) | Stores | 11 | 12 | +1 |

In the disassembly, the small-bin hit path has 29 instructions in `malloc` (stock 30) and 33 in `free` (as in stock). Small bins are therefore slower despite executing one instruction fewer, which points to the added mask loads. The counts depend on the compiler and the architecture.

### Dataset and host details

[Summary CSV](results/benchmarks.csv) reports all 35 metrics with faster counts and observed ranges. [Matched observations](results/paired-times.csv) contain all 1,260 pairs from three runs (`c1`, `c2`, `c3`) of 12 balanced blocks each. All pairs of the three runs are included. Some launches were disturbed, and single pairs differ by up to 46%. They are kept, and the medians are robust to them. The earlier revision ran in the same blocks as a third library, so the position columns count three libraries.

Measurements used the three unmodified drivers of the same master commit on one Core i5-13600K with Linux 7.0.0-56-generic, the `powersave` governor, GCC 15.2.0 and GNU ld 2.46. Each process used the loader and `libm` of the stock build, and the runner verified the resolved `libc.so.6` digest before timing. Single-worker runs executed six concurrent blocks pinned to CPUs `0,2,4,6,8,10` (P) or `12–17` (E). 16-worker runs ran one process at a time across CPUs `0–19`. Results describe this configuration only. No other CPU was measured, and the patch was not built or tested on AArch64.

## Validation

On Linux x86-64, a clean master build with the patch passed 324 checks with 43 unsupported HugeTLB tests and zero failures ([malloc test summary](results/malloc-check.sum)). On Linux i686 (`-m32 -march=i686`), a clean build passed 319 checks with 43 unsupported and zero failures ([i686 malloc summary](results/i686-malloc-check.sum)). Stock master passed 321 with 42 unsupported. The difference is the new test. See [check totals](results/check-totals.txt) for top-level and external test counts.

The timed x86-64 library is the one that passed these tests.

The suite totals above include the original `tst-tcache-link-mask`. The revised test checks that two nonterminal links in different 4 KiB regions use the same odd mask. It also checks the zero terminal link, LIFO reuse and a fourth allocation distinct from the three live chunks. It compares untagged addresses and checks the upper 32 bits only on 64-bit builds, assuming the cache and successor share a thread heap. The allocator and benchmark binaries are unchanged.

The revised test was rebuilt separately on x86-64 and i686. The default, `hugetlb=1` and large-tcache runs passed on both ABIs. The host lacked reserved pages for `hugetlb=2`. On x86-64, the test failed on stock as expected and passed with emulated memory tags on the patched build. Hardware MTE remains untested.

External tests exercise [lifecycle and sorted bins](tests/run.sh), [terminal links and unaligned-link detection](tests/unaligned.c), [early allocations and new namespaces](tests/early.sh), [startup error handling](tests/startup.py) and [lazy initialization under seccomp](tests/seccomp.c). All 63 external checks passed on x86-64. On i686, all 5 `unaligned.c` checks and 35 startup fault-injection, lifecycle and sorted-bin checks passed. Static GNU Hurd remains untested.

On this system the startup probe observed stock `getrandom` requests (`16` and `8` bytes on x86-64; `16` and `4` bytes on i686). Injected errors and short reads left caching enabled at nonzero counts, while `tcache_count=0` kept caching disabled. The seccomp probe blocks direct `getrandom` and `clock_gettime` system calls after startup. It requires a working userspace clock path, which may vary by platform.

## Build and test

Start in this repository with Git, the glibc build prerequisites, GCC 15, Python 3, and `strace` with fault injection support. These commands build locally without replacing the host libc. Each block runs in a subshell so that `set -e` and `ulimit` affect only that block.

```sh
(
  set -e
  git clone https://sourceware.org/git/glibc.git
  git -C glibc checkout 7fd45ac385265c8dab12d562c43fcd32709c7b21
  git -C glibc apply --whitespace=error "$PWD"/patches/0001-malloc-Use-a-random-per-tcache-mask-for-Safe-Linking.patch
  mkdir build
  (cd build && ../glibc/configure --prefix=/usr --disable-werror CC=gcc-15 CFLAGS="-O2 -g -U_FORTIFY_SOURCE")
  make -C build -j8
  TIMEOUTFACTOR=4 make -C build -j6 subdirs=malloc check
  bash tests/run.sh build
  bash tests/early.sh build
  python3 -B tests/startup.py build
)
```

Run the terminal-link and unaligned-link check and the optional Linux x86-64 seccomp check with core dumps disabled for the disposable abort/filter child processes.

```sh
(
  set -e
  ulimit -c 0
  gcc-15 -O2 -std=c11 -fno-builtin -Wall -Wextra -Werror -pthread tests/unaligned.c -o build/unaligned
  env -i GLIBC_TUNABLES=glibc.malloc.tcache_max=2097152 build/elf/ld.so --inhibit-cache --library-path build build/unaligned
  gcc-15 -O2 -std=c11 -fno-builtin -Wall -Wextra -Werror -pthread tests/seccomp.c -o build/seccomp
  env -i build/elf/ld.so --inhibit-cache --library-path build build/seccomp cached
  env -i GLIBC_TUNABLES=glibc.malloc.tcache_count=0 build/elf/ld.so --inhibit-cache --library-path build build/seccomp disabled
)
```

The external tests check for version `2.44.9000`. The patch can also be applied with `git am`. It still applied to master at `e60f6760e9b4d178968e48ae31a54cbfcb1ab32d` on 2026-12-30.
