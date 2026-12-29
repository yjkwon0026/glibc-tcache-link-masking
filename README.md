# Random per-tcache mask for Safe-Linking in glibc master

This [patch](patches/0001-malloc-Use-a-random-per-tcache-mask-for-Safe-Linking.patch) replaces the position-dependent encoding of tcache links with a random mask per cache. Each mask mixes a secret key, read once at startup, with a clock sample. The mask also ends each list in place of NULL. The patch changes 108 lines of `malloc.c` (72 added, 36 removed), adds the glibc test `malloc/tst-tcache-link-mask` and targets glibc master at `7fd45ac385265c8dab12d562c43fcd32709c7b21` (2.44.9000). All results below compare patched and stock builds of that commit.

[Build and test](#build-and-test) · [Performance](#performance) · [Summary CSV](results/benchmarks.csv) · [Matched observations](results/paired-times.csv) · [Function cycles](results/function-cycles.csv) · [Instruction counts](results/instructions.csv)

## Threat model

ASLR initially hides absolute addresses. The attacker chooses allocation sizes and the order of `malloc` and `free` calls, predicts the order of entries in each free list and may know signed offsets between chunks.

- A use-after-free bug allows reads and writes to multiple freed payloads **only while each chunk is in tcache**.
- Access begins at the link field and stops immediately before the next physical chunk's `mchunk_prev_size`. Both words of the next header are excluded, even if a live allocation's usable size would extend into the first word.
- The attacker has no direct access to chunk headers, tcache control structures, arena state, the process memory map or arbitrary addresses.

## Link representation and limits

Let `A` be the address of the link field, `D` its signed offset to the successor and `M` the odd, pointer-sized mask of the cache. Bin heads are plain pointers, and an empty head holds `M`. Only entry links are encoded.

| Entry | Stock stored word | Patched stored word |
| --- | --- | --- |
| Terminal | `A >> 12` | `M XOR M = 0` |
| Nonterminal | `(A >> 12) XOR (A + D)` | `M XOR (A + D)` |

**Terminal links.** Stock reveals the link's 4 KiB region without any offset information. The patched word is always zero and reveals neither an address nor the mask. Encoding NULL instead would expose `M`.

**Nonterminal links.** With a known offset, both stock operands depend on the same unknown address. A reduced candidate set constitutes partial disclosure. Unique recovery requires a single remaining pair. The patched mask does not depend on the link address and covers the whole pointer. Bits of the mask are visible where the address bits are known: the low bits, because chunks are aligned, and the top 17 bits with 47-bit addresses.

**Known heap position.** Thread heaps are aligned to 64 MiB, so an attacker who knows where a chunk lies in its heap knows the low 26 address bits and can read the same mask bits. The key keeps the other bits secret. In a test on the real libraries, one link gave the address in 0 of 200 threads. With masks from `random_bits()` alone it was 200 of 200.

**Multiple observations.** XORing two words encoded with the same mask cancels the mask and reveals the XOR of the targets. With known distances, several links reveal roughly the address bits below the largest distance. In a thread heap this can give the position of the chunks in the heap. It does not give the address of the heap, because those bits are equal in all targets and cancel.

**Integrity.** The scheme does not authenticate links. Moving an encoded link within one cache preserves its decoded value, and writing zero to a link ends the list there. Checks are those of stock: `malloc`, `calloc` and thread exit abort on an unaligned entry before using it. Walks through large bins and aligned lookups read the size of each entry before checking its alignment, so a corrupt link there can crash without a diagnostic.

## Implementation

- The mask is odd, so it never equals a chunk address. Tests against NULL become tests against `TCACHE_END`. The two dummy caches stay all zero, because a zero head equals a zero mask.
- `tcache_key_initialize` reads `tcache_key` and the new `tcache_link_key` with one `getrandom` call. Startup makes no additional system call. If the read fails, both start as zero, and `tcache_key` falls back to `random_bits()` as in stock.
- `tcache_link_mask` computes `(tcache_link_key ^ random_bits()) | 1`. The key provides the secret. The clock-based `random_bits()` gives each cache a different mask and is the fallback without a key. Both cases run the same code.
- The low 32 bits of the mask must have 8 to 24 set bits. Stock applies a similar check to `tcache_key`. `tcache_init` can run under an arena lock, so retries stop after 8 attempts. XORing the last sample with `0xaaaaaaaa` then gives 9 to 23 set bits and keeps the mask odd.
- Everything else is left as in stock, including how bin heads are read and written.
- Without a key, for example early during boot, caching stays enabled, but the masks are only as strong as `random_bits()`. The four bytes of its result always XOR to zero, so a mask has at most 24 bits of entropy, and address bits above bit 31 are visible.
- All caches share the key. A mask that leaks from one cache also reveals most of the others. Fork copies the key and the calling thread's cache and mask.
- Thread exit drains the cache with its saved mask. The mask stays in the freed cache structure, which the threat model places out of reach.
- On x86-64, `tcache_perthread_struct` grows from 760 to 768 bytes. `.rodata` grows by 32 bytes, and `.data.rel.ro`, `.relr.dyn` and thread-local storage keep their sizes.

## Alternatives considered

- **`random_bits()` alone.** One sample is too weak, as described above. Two samples in a row are almost equal, because the clock advances by only a few tens of nanoseconds. The visible top bits of a 64-bit mask made from them reveal the first sample and thereby the second.
- **`tcache_key` as the secret.** Every chunk in the tcache holds a copy of it next to the link.
- **A `getrandom` call per cache.** It would add a system call to every thread that uses the cache, sometimes under an arena lock, and would kill new threads under a seccomp filter that kills on `getrandom`.
- **Encoded bin heads.** Masking the heads as well and storing NULL as zero removes the end marker and simplifies the list walks. Stored links are identical, so disclosure does not change. Batches of 25 at 1 KiB took 2.6% to 9.7% longer than with plain heads (36 pairs, same commit and host, measured with a 32-bit mask), so heads stay plain.
- **The tcache address as the mask.** This would avoid the mask load. With a known distance between the tcache and a chunk, both operands of the encoding would again depend on one unknown address, as in stock.

## Performance

Each percentage is the median of `100 × (patched / stock − 1)` in time per iteration over 36 matched blocks. Negative values mean faster. `Faster` counts the blocks in which the patched library was faster.

| Driver | Cores | Workload | Patched vs stock | Faster |
| :--- | :---: | :--- | ---: | ---: |
| `tcache` | P | 64 B, 4-slot | +10.67% | 0/36 |
| `tcache` | P | 64 B, 1-slot | −1.52% | 26/36 |
| `tcache` | P | 1 KiB, 4-slot | +10.29% | 0/36 |
| `tcache` | P | 1 KiB, 1-slot | −1.53% | 27/36 |
| `tcache` | E | 64 B, 4-slot | +0.00% | 18/36 |
| `tcache` | E | 64 B, 1-slot | −0.09% | 20/36 |
| `tcache` | P | 2 KiB, 4-slot (`2 MiB` limit) | +0.06% | 17/36 |
| `tcache` | P | 2 KiB, 1-slot (`2 MiB` limit) | +1.54% | 1/36 |
| `tcache` | P | 8 KiB, 4-slot (`2 MiB` limit) | +0.95% | 6/36 |
| `tcache` | P | 8 KiB, 1-slot (`2 MiB` limit) | +1.64% | 3/36 |
| `simple` | P | 64 B, single-thread (×25) | −1.18% | 28/36 |
| `simple` | P | 64 B, single-thread (×400) | −0.10% | 20/36 |
| `simple` | P | 64 B, main arena after thread creation (×25) | +4.34% | 0/36 |
| `simple` | P | 64 B, thread arena (×25) | +6.16% | 3/36 |
| `simple` | P | 1 KiB, single-thread (×25) | −0.58% | 28/36 |
| `simple` | P | 1 KiB, single-thread (×400) | −0.34% | 32/36 |
| `simple` | P | 1 KiB, main arena after thread creation (×25) | +3.48% | 1/36 |
| `simple` | P | 1 KiB, thread arena (×25) | +6.56% | 0/36 |
| `thread` | Hybrid | 16 workers, mixed sizes | +0.83% | 15/36 |

Driver names refer to `bench-malloc-tcache`, `bench-malloc-simple` and `bench-malloc-thread`. `P` and `E` denote performance and efficiency cores. `Hybrid` allows all cores (`0–19`). Only the 2 KiB and 8 KiB workloads set `glibc.malloc.tcache_max=2097152`. All other `simple` batches stayed between `−0.53%` and `+1.34%`.

**Four-slot loop.** `malloc` and `free` must load the mask, whereas stock derives its mask from an address already in a register. This makes the four-slot P-core loops about 10% slower for small bins. All three runs agree on this to within 1.3 percentage points. Large bins changed by less than 1%. An earlier revision with a 32-bit mask was about 7% slower there, although it executes the same number of instructions. The cause of this difference is unknown.

**One-slot loop.** The small-bin one-slot result on P cores is not stable. Its median was −1.5% in most runs, but +3.7% at 64 B in the first.

**Batches of 25.** In the main arena, these `simple` batches are about 4% slower after a thread has been created. In a thread arena they were 6.2% (64 B) and 6.6% (1 KiB) slower in the timed library. This slowdown disappears when the code of `malloc` is moved by 16, 32 or 48 bytes without changing any instruction (−0.5% to +2.0%, 12 pairs each), so it appears to depend on code placement. At the same four positions, the main-arena result at 64 B ranged from +3.6% to +8.4%.

**Cycles inside `malloc` and `free`.** These are user cycles per iteration of `bench-malloc-thread`, sampled with `perf` in separate runs. Changes are medians of paired ratios.

| Workers | Function | Stock | Patched | Change | Fewer cycles |
| ---: | :--- | ---: | ---: | ---: | ---: |
| 1 (P cores) | `malloc` | 12.42 | 12.80 | +3.58% | 5/36 |
| 1 (P cores) | `free` | 10.47 | 10.12 | −3.36% | 30/36 |
| 1 (P cores) | Both | 22.94 | 23.00 | +0.29% | 13/36 |
| 16 (all cores) | Both | 29.93 | 30.05 | +0.32% | 8/18 |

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

[Summary CSV](results/benchmarks.csv) reports all 35 metrics with faster counts and observed ranges. [Matched observations](results/paired-times.csv) contain all 1,260 pairs from three runs (`y1`, `y2`, `y3`) of 12 balanced blocks each. All pairs of the three runs are included. A few launches were disturbed. One pair differs by 92% and all others by at most 23%. They are kept, and the medians are robust to them.

Measurements used the three unmodified drivers of the same master commit on one Core i5-13600K with Linux 7.0.0-56-generic, the `powersave` governor, GCC 15.2.0 and GNU ld 2.46. Each process used the loader and `libm` of the stock build, and the runner verified the resolved `libc.so.6` digest before timing. Single-worker runs executed six concurrent blocks pinned to CPUs `0,2,4,6,8,10` (P) or `12–17` (E). 16-worker runs ran one process at a time across CPUs `0–19`. Results describe this configuration only. No other CPU was measured, and the patch was not built or tested on AArch64.

## Validation

On Linux x86-64, a clean master build with the patch passed 324 checks with 43 unsupported HugeTLB tests and zero failures ([malloc test summary](results/malloc-check.sum)). On Linux i686 (`-m32 -march=i686`), a clean build passed 319 checks with 43 unsupported and zero failures ([i686 malloc summary](results/i686-malloc-check.sum)). Stock master passed 321 with 42 unsupported. The difference is the new test. See [check totals](results/check-totals.txt) for top-level and external test counts.

The timed x86-64 library is the one that passed these tests.

The new glibc test `tst-tcache-link-mask` checks the stored links and, on 64-bit targets with a working `getrandom`, that the mask covers the upper half. It passed in all variants that ran. It fails on stock master. The test removes memory tags before comparing addresses, because under MTE `malloc` returns tagged pointers while links hold untagged ones. This was checked on x86-64 with emulated tags, not on MTE hardware.

External tests exercise [lifecycle and sorted bins](tests/run.sh), [terminal links and unaligned-link detection](tests/unaligned.c), [early allocations and new namespaces](tests/early.sh), [startup error handling](tests/startup.py) and [lazy initialization under seccomp](tests/seccomp.c). All 63 external checks passed on x86-64. On i686, all 5 `unaligned.c` checks and 35 startup fault-injection, lifecycle and sorted-bin checks passed. Static GNU Hurd remains untested.

On this system the startup probe observed two `getrandom` requests, as with stock. The second one grew by one word (`16` and `16` bytes on x86-64; `16` and `8` bytes on i686). Injected errors and short reads left caching enabled at nonzero counts, while `tcache_count=0` kept caching disabled. The seccomp probe blocks direct `getrandom` and `clock_gettime` system calls after startup. It requires a working userspace clock path, which may vary by platform.

## Build and test

Start in this repository with Git, the glibc build prerequisites, GCC 15, Python 3, and `strace` with fault injection support. These commands build locally without replacing the host libc.

```sh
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
```

Run the terminal-link and unaligned-link check and the optional Linux x86-64 seccomp check with core dumps disabled for the disposable abort/filter child processes.

```sh
ulimit -c 0
gcc-15 -O2 -std=c11 -fno-builtin -Wall -Wextra -Werror -pthread tests/unaligned.c -o build/unaligned
env -i GLIBC_TUNABLES=glibc.malloc.tcache_max=2097152 build/elf/ld.so --inhibit-cache --library-path build build/unaligned
gcc-15 -O2 -std=c11 -fno-builtin -Wall -Wextra -Werror -pthread tests/seccomp.c -o build/seccomp
env -i build/elf/ld.so --inhibit-cache --library-path build build/seccomp cached
env -i GLIBC_TUNABLES=glibc.malloc.tcache_count=0 build/elf/ld.so --inhibit-cache --library-path build build/seccomp disabled
```

The external tests check for version `2.44.9000`. The patch can also be applied with `git am`. It still applied to master at `e60f6760e9b4d178968e48ae31a54cbfcb1ab32d` on 2026-12-30.
