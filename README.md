# Random per-tcache mask for Safe-Linking in glibc 2.44

This [patch](patches/0001-malloc-Use-a-random-per-tcache-mask-for-Safe-Linking.patch) replaces the position-dependent encoding of tcache links with a random 32-bit mask per cache. The mask also ends each list in place of NULL. It changes 127 lines of `malloc.c` (89 added, 38 removed), adds the glibc test `malloc/tst-tcache-link-mask` and targets the GNU libc 2.44 release at `c3a3a9808ad3ab4a3336836833f83288b672ccbf`.

[Build and test](#build-and-test) · [Performance](#performance) · [Summary CSV](results/benchmarks.csv) · [Matched observations](results/paired-times.csv)

## Threat model

ASLR initially hides absolute addresses. The attacker chooses allocation sizes and the order of `malloc` and `free` calls, predicts the order of entries in each free list and may know signed offsets between chunks.

- A use-after-free bug allows reads and writes to multiple freed payloads **only while each chunk is in tcache**.
- Access begins at the link field and stops immediately before the next physical chunk's `mchunk_prev_size`. Both words of the next header are excluded, even if a live allocation's usable size would extend into the first word.
- The attacker has no direct access to chunk headers, tcache control structures, arena state, the process memory map or arbitrary addresses.

## Link representation and limits

Let `A` be the address of the link field, `D` its signed offset to the successor and `M` the odd 32-bit mask of the cache. Bin heads are plain pointers, and an empty head holds `M`. Only entry links are encoded.

| Entry | Stock stored word | Patched stored word |
| --- | --- | --- |
| Terminal | `A >> 12` | `M XOR M = 0` |
| Nonterminal | `(A >> 12) XOR (A + D)` | `M XOR (A + D)` |

**Terminal links.** Stock reveals the link's 4 KiB region without any offset information. The patched word is always zero and reveals neither an address nor the mask. Encoding NULL instead would expose `M`.

**Nonterminal links.** With a known offset, both stock operands depend on the same unknown address. A reduced candidate set constitutes partial disclosure. Unique recovery requires a single remaining pair. The patched mask is generated independently of the link address. On 64-bit targets, pointer bits above bit 31 remain visible. The low bits of the mask are also visible, because chunk addresses are aligned.

**Multiple observations.** XORing two words encoded with the same mask cancels the mask and reveals the XOR of the targets. Knowing their relative distance need not determine a unique pair. Additional constraints may further narrow the candidates. Multi-link disclosure bounds remain open, and the timing results do not measure residual disclosure.

**Integrity.** The scheme does not authenticate links. Moving an encoded link within one cache preserves its decoded value, and writing zero to a link ends the list there. Checks are those of stock: `malloc`, `calloc` and thread exit abort on an unaligned entry before using it. Walks through large bins and aligned lookups read the size of each entry before checking its alignment, so a corrupt link there can crash without a diagnostic. The previous two-patch version of this repository checked each step.

## Implementation

- The mask is odd, so it never equals a chunk address. Tests against NULL become tests against `TCACHE_END`. The two dummy caches stay all zero, because a zero head equals a zero mask.
- `tcache_link_mask` samples clock-based `random_bits()` after the cache has been allocated, preserves `errno` and requires 8 to 24 set bits. Stock applies a similar check to `tcache_key`. `tcache_init` can run under an arena lock, so retries stop after 8 attempts. XORing the last sample with `0xaaaaaaaa` then gives 9 to 23 set bits and keeps the mask odd.
- `tcache_first` reads a small-bin head with a volatile access. GCC 12, 13 and 15 then compute the address in one base register, as they do when `tcache_put` stores a head. On the measured P cores, a stored head reaches the next load faster this way. Correctness does not depend on the generated addressing.
- Clock-derived masks are not cryptographically secure. Samples may be correlated or repeated, and a stuck clock yields a predictable mask. Fork copies the calling thread's cache and mask. Mask generation adds no startup `getrandom` request.
- Thread exit drains the cache with its saved mask. The mask stays in the freed cache structure, which the threat model places out of reach.
- On x86-64, `tcache_perthread_struct` grows from 760 to 768 bytes. `.rodata` grows by 32 bytes, and `.data.rel.ro`, `.relr.dyn` and thread-local storage keep their sizes.

## Performance

Each percentage is the median of `100 × (patched / stock − 1)` in time per iteration over 36 matched blocks. Negative values mean faster. `Faster` counts the blocks in which the patched library was faster.

| Driver | Cores | Workload | Patched vs stock | Faster |
| :--- | :---: | :--- | ---: | ---: |
| `tcache` | P | 64 B, 4-slot | +6.40% | 4/36 |
| `tcache` | P | 1 KiB, 4-slot | +6.66% | 0/36 |
| `tcache` | P | 64 B, 1-slot | −6.17% | 32/36 |
| `tcache` | P | 1 KiB, 1-slot | −6.18% | 36/36 |
| `tcache` | E | 64 B, 4-slot | −1.54% | 25/36 |
| `tcache` | E | 64 B, 1-slot | −1.75% | 27/36 |
| `tcache` | P | 2 KiB, 4-slot (`2 MiB` limit) | +0.19% | 15/36 |
| `tcache` | P | 2 KiB, 1-slot (`2 MiB` limit) | +1.36% | 10/36 |
| `tcache` | P | 8 KiB, 4-slot (`2 MiB` limit) | −0.19% | 22/36 |
| `tcache` | P | 8 KiB, 1-slot (`2 MiB` limit) | +1.47% | 11/36 |
| `simple` | P | 64 B, single-thread (×25) | −1.25% | 29/36 |
| `simple` | P | 64 B, single-thread (×400) | +0.95% | 9/36 |
| `simple` | P | 1 KiB, single-thread (×25) | −0.52% | 25/36 |
| `simple` | P | 1 KiB, single-thread (×400) | −0.12% | 22/36 |
| `thread` | Hybrid | 16 workers, mixed sizes | −0.03% | 18/36 |

Driver names refer to `bench-malloc-tcache`, `bench-malloc-simple` and `bench-malloc-thread`. `P` and `E` denote performance and efficiency cores. `Hybrid` allows all cores (`0–19`). Only the 2 KiB and 8 KiB workloads set `glibc.malloc.tcache_max=2097152`. All other `simple` batches stayed between `−1.25%` and `+1.40%`, except 64 B post-join batches of 25, which measured `−4.95%`.

**Four-slot loop and code placement.** The four-slot P-core loops are slower because `malloc` and `free` must load the mask. How much depends on where the code lands. The table below moves `__libc_malloc` and everything after it by 16 to 48 bytes without changing an instruction. It reports median cycles per iteration against stock at 64 B over 6 blocks.

| Shift | 0 (timed build) | 16 | 32 | 48 |
| :--- | ---: | ---: | ---: | ---: |
| Stock | 0.00% | −0.03% | +0.08% | +0.11% |
| Patched | +9.16% | +3.74% | +2.78% | +2.50% |
| Patched, without `tcache_first` | +10.55% | +9.56% | +10.67% | +9.67% |

The timed build therefore shows an unfavorable placement. The cause of this sensitivity was not determined.

**One-slot gain.** Most of the gain in the one-slot P-core loops comes from how the head is addressed, not from the mask. Stock glibc with the same addressing also became faster in that loop.

### Dataset and host details

[Summary CSV](results/benchmarks.csv) reports all 35 metrics with faster counts and observed ranges. [Matched observations](results/paired-times.csv) contain all 1,260 pairs from three runs (`final`, `s`, `w`) of 12 balanced blocks each. The runs also timed other variants between the two libraries. All pairs of the three runs are included. A few launches were disturbed and differ by up to 95% within a pair. They are kept, and the medians are robust to them.

Measurements used the three unmodified glibc 2.44 drivers on one Core i5-13600K with Linux 7.0.0-56-generic, the `powersave` governor, GCC 15.2.0 and GNU ld 2.46. Each process used the same shared loader and `libm`, and the runner verified the resolved `libc.so.6` digest before timing. Single-worker runs executed six concurrent blocks pinned to CPUs `0,2,4,6,8,10` (P) or `12–17` (E). 16-worker runs ran one process at a time across CPUs `0–19`. Results describe this configuration only.

## Validation

On Linux x86-64, a clean glibc 2.44 build from the patch passed 324 checks with 43 unsupported HugeTLB tests and zero failures ([malloc test summary](results/malloc-check.sum)). On Linux i686 (`-m32 -march=i686`), a clean build passed 321 checks with 43 unsupported and zero failures ([i686 malloc summary](results/i686-malloc-check.sum)). See [check totals](results/check-totals.txt) for top-level and external test counts.

The clean x86-64 `libc.so` matches the timed library byte-for-byte in `.text`, `.rodata`, `.data.rel.ro`, `.relr.dyn`, `.data`, `.tdata` and the stripped binary image (`objcopy -O binary -R .note.gnu.build-id`).

The new glibc test `tst-tcache-link-mask` checks the stored links and passed in all variants that ran. It fails on stock glibc 2.44.

External tests exercise [lifecycle and sorted bins](tests/run.sh), [terminal links and unaligned-link detection](tests/unaligned.c), [early allocations and new namespaces](tests/early.sh), [startup error handling](tests/startup.py) and [lazy initialization under seccomp](tests/seccomp.c). All 63 external checks passed on x86-64. On i686, all 5 `unaligned.c` checks and 35 startup fault-injection, lifecycle and sorted-bin checks passed. Static GNU Hurd remains untested.

On this system the startup probe observed stock `getrandom` requests (`16` and `8` bytes on x86-64; `16` and `4` bytes on i686). Injected errors and short reads left caching enabled at nonzero counts, while `tcache_count=0` kept caching disabled. The seccomp probe blocks direct `getrandom` and `clock_gettime` system calls after startup. It requires a working userspace clock path, which may vary by platform.

## Build and test

Start in this repository with the GNU libc 2.44 release archive, the glibc build prerequisites, GCC 15, Python 3, and `strace` with fault injection support. These commands build locally without replacing the host libc.

```sh
set -e
echo '37f600f2bef3c5e8300147059568b2a2e40a7ad6ccc65ce942556d49429cc667  glibc-2.44.tar.xz' | sha256sum -c
tar -xf glibc-2.44.tar.xz
patch --batch --fuzz=0 -p1 -d glibc-2.44 < patches/0001-malloc-Use-a-random-per-tcache-mask-for-Safe-Linking.patch
mkdir build
(cd build && ../glibc-2.44/configure --prefix=/usr --disable-werror CC=gcc-15 CFLAGS="-O2 -g -U_FORTIFY_SOURCE")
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

For a Git checkout at the release tag, apply the patch with `git am`.
