# Per-cache masks and bin sentinels for glibc 2.44

This two-patch series changes how glibc stores links in all 76 tcache bins. It targets the GNU libc 2.44 release at `c3a3a9808ad3ab4a3336836833f83288b672ccbf`.

1. [Per-cache masks and unaligned sentinels](patches/0001-malloc-Use-per-tcache-masks-and-unaligned-sentinels.patch) replaces position-dependent link encoding, uses the unaligned address one byte into each bin's head slot as the end marker for all 76 bins, initializes the dummy heads statically, bounds mask retries with a half-bit-flip fallback, and adds three internal tests. This patch works independently.
2. [Large-bin insertion and lookup](patches/0002-malloc-Specialize-large-tcache-bin-insertion-and-lookup.patch) specializes large-bin head insertion and lookup with `tcache_walk_large` and `tcache_classify_ptr`, and moves the large-request fallback out of `__libc_malloc`. Apply it after patch 1.

[Build and test](#build-and-test) · [Performance](#performance) · [Summary CSV](results/benchmarks.csv) · [Matched observations](results/paired-times.csv)

## Threat model

ASLR initially hides absolute addresses. The attacker chooses allocation sizes and the order of `malloc` and `free` calls, predicts the order of entries in each free list and may know signed offsets between chunks.

- A use-after-free bug allows reads and writes to multiple freed payloads **only while each chunk is in tcache**.
- Access begins at the link field and stops immediately before the next physical chunk's `mchunk_prev_size`. Both words of the next header are excluded, even if a live allocation's usable size would extend into the first word.
- The attacker has no direct access to chunk headers, tcache control structures, arena state, the process memory map or arbitrary addresses.

## Link representation and limits

Let `A` be the address of the link field, `D` its signed offset to the successor, `H` the address of the bin's head slot and `M` the per-cache mask. For all 76 bins, the end marker `S` is `H + 1 byte` (the second byte of that bin's head slot). Empty heads hold `S` directly. Only entry links are encoded.

| Entry | Stock stored word | Patched stored word |
| --- | --- | --- |
| Terminal | `A >> 12` | `M XOR S` |
| Nonterminal | `(A >> 12) XOR (A + D)` | `M XOR (A + D)` |

**Terminal links.** Stock reveals the link's 4 KiB region without any offset information. The per-bin unaligned sentinel removes this direct disclosure and avoids encoding NULL, which would expose the mask. Any terminal link replayed from another bin fails the alignment check or exact per-bin marker comparison before chunk metadata is dereferenced.

**Nonterminal links.** With a known offset, both stock operands depend on the same unknown address. A reduced candidate set constitutes partial disclosure. Unique recovery requires a single remaining pair. The patched mask is generated independently of the link address.

**Multiple observations.** XORing two words encoded with the same mask cancels the mask and reveals the XOR of the targets. Knowing their relative distance need not determine a unique pair. Additional constraints may further narrow the candidates. Multi-link disclosure bounds remain open, and the timing results do not measure residual disclosure.

**Integrity.** Moving an encoded aligned link within one cache preserves its decoded value even across pages. The scheme does not authenticate links. Cross-bin terminal sentinel replays are rejected by the per-bin unaligned marker check, and the allocator retains alignment and double-free checks.

## Lookup and initialization

- All 76 bins use the second byte of their own head slot (`H + 1 byte`) as a deliberately unaligned end marker. Small-bin lookup (`tcache_get_small`) proceeds directly to removal on an aligned head, treats an unaligned head as a miss only if it matches that bin's exact marker, and otherwise triggers the allocator diagnostic. Large-bin and aligned lookups validate heads and decoded links against `tcache_end_slot (head)` before dereferencing `mem2chunk (te)`. The marker is never dereferenced.
- Large bins remain sorted by size. Starting with patch 2, separate head fast paths and `tcache_walk_large` preserve size order, exact-size selection, and last-in, first-out reuse among equal sizes, sharing the per-bin marker check through `tcache_classify_ptr` and tail-calling `malloc_printerr_tail` on insertion errors. `tcache_bin_head` uses `__builtin_assume_aligned` without inline assembly.
- Both dummy caches (`inactive` and `disabled`) have zero slot counts and static initializers for all 76 heads. Each head holds its own end marker as soon as relocations are complete, even if an allocation precedes `__ptmalloc_init`. No extra check is needed on the lookup path.
- In the x86-64 shared library the two dummies occupy 1,536 bytes in `.data.rel.ro` and become read-only under RELRO. The 152 additional relative relocation targets increase `.relr.dyn` from 272 bytes in stock glibc 2.44 to 304 bytes at either patch stage. With RELR packing disabled, the 152 x86-64 RELA records occupy 3,648 bytes. On i686, the two dummies occupy 920 bytes. Adding their 152 targets increased the packed section from 284 bytes with runtime dummy initialization to 308 bytes with static initialization.
- A zero cache count or failed cache allocation skips mask generation. After cache allocation succeeds, `tcache_link_mask` samples clock-based `random_bits()`, preserves `errno`, and requires a word with at least one quarter of its bits set and one quarter clear. Because `tcache_init` can run under an arena lock, retries are bounded to 8 attempts; if all 8 fail, XORing with `~(uintptr_t) 0 / 3` maps any rejected word into the accepted nonzero range without disabling caching.
- Clock-derived masks are not cryptographically secure. Samples may be correlated or repeated, and a stuck clock yields a predictable mask. Fork copies the calling thread's cache and mask. The double-free marker `tcache_key` remains separate. Mask generation adds no startup `getrandom` request.
- The cache owns `link_mask`. Head insertion uses a TLS copy (`tcache_put_mask`). Shutdown switches to the disabled dummy, drains the saved cache with its own mask, and clears both copies with volatile stores. On this x86-64 build, the per-thread cache structure grows from 760 to 768 bytes and libc TLS grows from 128 to 136 bytes.

## Performance

All measurements compare stock glibc 2.44, patch 1, and patches 1+2 within the same 12 matched blocks per workload. Each percentage is the median of `100 × (candidate / reference − 1)` in time per iteration across the 12 blocks (negative values mean faster). `Patch 2 vs Patch 1` isolates the incremental effect of patch 2; medians are computed separately and do not add up. `Faster` reports how many of the 12 blocks ran faster with both patches (`Full`) than stock.

### Cumulative patch comparison

Measured across 252 balanced launches covering the 7 primary workloads.

| Driver | Cores | Workload | Patch 1 vs stock | Patch 2 vs Patch 1 | Full (1+2) vs stock | Faster |
| :--- | :---: | :--- | ---: | ---: | ---: | ---: |
| `thread` | Hybrid | 16 workers, mixed sizes | +0.83% | −1.09% | **+0.82%** | 5/12 |
| `simple` | P | 64 B, single-thread (×400) | −2.57% | +0.10% | **−2.20%** | 12/12 |
| `tcache` | P | 64 B, 4-slot | +4.53% | +2.23% | **+5.79%** | 1/12 |
| `tcache` | E | 64 B, 4-slot | +5.48% | −2.96% | **+4.07%** | 5/12 |
| `tcache` | P | 1 KiB, 4-slot | +3.36% | +0.52% | **+3.98%** | 1/12 |
| `tcache` | P | 2 KiB, 4-slot (`2 MiB` limit) | +9.27% | −19.44% | **−12.32%** | 12/12 |
| `tcache` | P | 8 KiB, 4-slot (`2 MiB` limit) | +7.89% | −18.55% | **−12.67%** | 11/12 |
| `tcache` | P | 64 B, 1-slot | +5.73% | −6.78% | **−1.32%** | 12/12 |
| `tcache` | E | 64 B, 1-slot | +9.01% | −9.70% | **+1.72%** | 5/12 |
| `tcache` | P | 1 KiB, 1-slot | −0.51% | −0.77% | **−1.43%** | 11/12 |
| `tcache` | P | 2 KiB, 1-slot (`2 MiB` limit) | +5.49% | −12.54% | **−7.81%** | 12/12 |
| `tcache` | P | 8 KiB, 1-slot (`2 MiB` limit) | +5.74% | −12.34% | **−7.53%** | 12/12 |

Driver names refer to `bench-malloc-thread`, `bench-malloc-simple`, and `bench-malloc-tcache`. `P` and `E` denote performance and efficiency cores; `Hybrid` allows all cores (`0–19`). Only the 2 KiB and 8 KiB `tcache` workloads set `glibc.malloc.tcache_max=2097152`; all other runs use the default limit. Both 1-slot and 4-slot `tcache` loops perform one allocation and one free per steady-state iteration.

For the four-slot P-core workloads at 2 and 8 KiB, patch 2 changed time per iteration by `−19.44%` and `−18.55%` relative to patch 1. In the single-threaded 64 B P-core test, the full series changed time per iteration by `−1.87%` at ×100 and `−3.11%` at ×1600 relative to stock.

### 1 KiB simple-batch follow-up

Measured in a separate 36-launch, 12-block P-core run of `bench-malloc-simple` at 1 KiB.

| Arena and mode | Batch | Patch 1 vs stock | Patch 2 vs Patch 1 | Full (1+2) vs stock | Faster |
| :--- | ---: | ---: | ---: | ---: | ---: |
| Main arena, post-join (MT) | 25 | +0.33% | +0.02% | **+0.30%** | 4/12 |
| Main arena, post-join (MT) | 400 | +0.08% | −0.12% | **−0.09%** | 7/12 |
| Main arena, single-thread (ST) | 25 | +2.91% | −0.65% | **+2.72%** | 0/12 |
| Main arena, single-thread (ST) | 400 | −0.15% | −0.10% | **−0.13%** | 7/12 |
| Thread arena | 25 | +0.61% | −0.65% | **−0.39%** | 8/12 |
| Thread arena | 400 | −0.09% | +0.07% | **−0.03%** | 7/12 |

An earlier unbounded-retry build took 18.78% longer than stock on the post-join 25-allocation batch. In a separate controlled experiment with that build, moving only `__libc_free` by 32 bytes reduced time by 16.47% relative to the control layout, bringing it to 1.00% below stock. Small code-placement shifts can therefore affect mixed tcache/arena batches on P cores.

### Dataset and host details

[Summary CSV](results/benchmarks.csv) reports all 105 cumulative comparisons across all 35 metrics (23 `primary` and 12 `followup`), including faster counts and observed min–max ranges. [Matched observations](results/paired-times.csv) contain all 420 three-library block records (`stock`, `p1`, `p12`) with their within-block positions and native driver timing units. Each workload ran two 6-block rounds covering all 6 permutations of the three libraries twice (so each library occupied every position 4 times). All observations, including outliers, are retained.

Measurements used the three unmodified glibc 2.44 drivers on one Core i5-13600K with Linux 7.0.0-48-generic, the `powersave` governor, GCC 15.2.0, and GNU ld 2.46. Each process used the same shared loader and `libm`, and the runner verified the resolved `libc.so.6` digest before timing. Single-worker runs executed six concurrent blocks pinned to CPUs `0,2,4,6,8,10` (P) or `12–17` (E); 16-worker runs ran one process at a time across CPUs `0–19`. Results describe this configuration only.

## Validation

On Linux x86-64, independent clean glibc 2.44 builds of both patch 1 and patches 1+2 passed 322 checks with 42 unsupported HugeTLB tests and zero failures ([malloc test summary](results/malloc-check.sum), identical at both stages). On Linux i686 (`-m32 -march=i686`), an independent clean build of patches 1+2 passed 319 checks with 42 unsupported and zero failures ([i686 malloc summary](results/i686-malloc-check.sum)). See [check totals](results/check-totals.txt) for top-level and external test counts.

At x86-64 stage 1, the built `libc.so` matches the timed library byte-for-byte in `.text`, `.rodata`, `.data.rel.ro`, `.relr.dyn`, `.data`, `.tdata`, and the stripped binary image (`objcopy -O binary -R .note.gnu.build-id`). At stage 2, `.rodata`, `.data.rel.ro`, `.relr.dyn`, `.data`, and `.tdata` remain byte-for-byte identical to the timed library, and `.text` keeps identical length and instructions, differing only in 17 `__malloc_assert` line-number immediates (`+1`) from naming `size_t csize` in `tcache_get_large`.

In six x86-64 startup traces (static, static PIE and dynamic at both stages), all 152 dummy heads held the expected end markers during a non-allocating IFUNC resolver and on entry to `__ptmalloc_init`. A dynamic i686 trace with both patches confirmed the same ordering. The full dummy object was read-only by the preinit callback in all seven traces. These checks cover Linux. Static GNU Hurd remains untested.

The series adds three internal glibc tests covering disabled caching, sorted large bins, and small-bin reuse and thread teardown. External tests exercise [lifecycle and sorted bins](tests/run.sh), [cross-bin sentinel replays](tests/sentinel.c), [early allocations and new namespaces](tests/early.sh), [startup error handling](tests/startup.py), and [lazy initialization under seccomp](tests/seccomp.c). All 74 external checks passed at both x86-64 stages, and both x86-64 and i686 detected 15/15 cross-bin terminal sentinel replays with `SIGABRT`.

On this system the startup probe observed stock `getrandom` requests (`16` and `8` bytes on x86-64; `16` and `4` bytes on i686). Injected errors and short reads left caching enabled at nonzero counts, while `tcache_count=0` kept caching disabled. The seccomp probe blocks direct `getrandom` and `clock_gettime` system calls after startup; it requires a working userspace clock path, which may vary by platform.

## Build and test

Start in this repository with the GNU libc 2.44 release archive, the glibc build prerequisites, GCC 15, Python 3, and `strace` with fault injection support. These commands build locally without replacing the host libc.

```sh
set -e
echo '37f600f2bef3c5e8300147059568b2a2e40a7ad6ccc65ce942556d49429cc667  glibc-2.44.tar.xz' | sha256sum -c
tar -xf glibc-2.44.tar.xz
patch --batch --fuzz=0 -p1 -d glibc-2.44 < patches/0001-malloc-Use-per-tcache-masks-and-unaligned-sentinels.patch
patch --batch --fuzz=0 -p1 -d glibc-2.44 < patches/0002-malloc-Specialize-large-tcache-bin-insertion-and-lookup.patch
mkdir build
(cd build && ../glibc-2.44/configure --prefix=/usr --disable-werror CC=gcc-15 CFLAGS="-O2 -g -U_FORTIFY_SOURCE")
make -C build -j8
TIMEOUTFACTOR=4 make -C build -j6 subdirs=malloc check
bash tests/run.sh build
bash tests/early.sh build
python3 -B tests/startup.py build
```

Run the cross-bin sentinel replay check and the optional Linux x86-64 seccomp check with core dumps disabled for the disposable abort/filter child processes.

```sh
ulimit -c 0
gcc-15 -O2 -std=c11 -fno-builtin -Wall -Wextra -Werror -pthread tests/sentinel.c -o build/sentinel
env -i GLIBC_TUNABLES=glibc.malloc.tcache_max=2097152 build/elf/ld.so --inhibit-cache --library-path build build/sentinel
gcc-15 -O2 -std=c11 -fno-builtin -Wall -Wextra -Werror -pthread tests/seccomp.c -o build/seccomp
env -i build/elf/ld.so --inhibit-cache --library-path build build/seccomp cached
env -i GLIBC_TUNABLES=glibc.malloc.tcache_count=0 build/elf/ld.so --inhibit-cache --library-path build build/seccomp disabled
```

For a Git checkout at the release tag, apply both files in order with `git am /path/to/patches/000[12]-*.patch`.
