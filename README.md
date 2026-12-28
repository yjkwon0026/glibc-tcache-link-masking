# Per-cache masks and common end marker for glibc 2.44

This two-patch series changes how glibc stores links in all 76 tcache bins. It targets the GNU libc 2.44 release at `c3a3a9808ad3ab4a3336836833f83288b672ccbf`.

1. [Per-cache masks and common end marker](patches/0001-malloc-Use-per-tcache-masks-and-common-end-marker.patch) replaces position-dependent link encoding with a per-cache 32-bit random mask, uses one common mask-derived odd end marker across all 76 bins, initializes the dummy heads statically in `.rodata`, bounds mask retries with a half-bit-flip fallback, and applies a 60% branch-probability hint to small-bin alignment checks. This patch works independently.
2. [Large-bin insertion and lookup](patches/0002-malloc-Specialize-large-tcache-bin-insertion-and-lookup.patch) specializes large-bin head insertion and lookup with `tcache_walk_large`, `tcache_classify_ptr`, and out-of-line `tcache_put_large_walk` for zero callee-saved spills in `__libc_free`, and moves large-bin lookup and its fallback into `tcache_get_large_or_fallback` with matching base-only head addressing. Apply it after patch 1.

[Build and test](#build-and-test) · [Performance](#performance) · [Summary CSV](results/benchmarks.csv) · [Matched observations](results/paired-times.csv)

## Threat model

ASLR initially hides absolute addresses. The attacker chooses allocation sizes and the order of `malloc` and `free` calls, predicts the order of entries in each free list and may know signed offsets between chunks.

- A use-after-free bug allows reads and writes to multiple freed payloads **only while each chunk is in tcache**.
- Access begins at the link field and stops immediately before the next physical chunk's `mchunk_prev_size`. Both words of the next header are excluded, even if a live allocation's usable size would extend into the first word.
- The attacker has no direct access to chunk headers, tcache control structures, arena state, the process memory map or arbitrary addresses.

## Link representation and limits

Let `A` be the address of the link field, `D` its signed offset to the successor and `M` the per-cache 32-bit mask (`uint32_t`). For all 76 bins of a cache, the common end marker `S` is `(uintptr_t) M | 1` (an odd value). Empty heads hold `S` directly. Only entry links are encoded.

| Entry | Stock stored word | Patched stored word |
| --- | --- | --- |
| Terminal | `A >> 12` | `M XOR S` (`0` or `1`) |
| Nonterminal | `(A >> 12) XOR (A + D)` | `M XOR (A + D)` |

**Terminal links.** Stock reveals the link's 4 KiB region without any offset information. Encoding the common odd marker `M | 1` with `M` leaves only the single parity bit `!(M & 1)` (`0` or `1`) in the terminal link, omitting both the chunk or head address and the bin index while avoiding encoding NULL, which would expose `M`.

**Nonterminal links.** With a known offset, both stock operands depend on the same unknown address. A reduced candidate set constitutes partial disclosure. Unique recovery requires a single remaining pair. The patched 32-bit mask is generated independently of the link address; on 64-bit targets, upper pointer bits above bit 31 remain unmasked (partial upper-bit disclosure remains, while the lower 32 bits are masked).

**Multiple observations.** XORing two words encoded with the same mask cancels the mask and reveals the XOR of the targets. Knowing their relative distance need not determine a unique pair. Additional constraints may further narrow the candidates. Multi-link disclosure bounds remain open, and the timing results do not measure residual disclosure.

**Integrity.** Moving an encoded aligned link within one cache preserves its decoded value even across pages. The scheme does not authenticate links. Because all 76 bins share one common end marker, replaying a valid terminal link from another bin of the same cache is accepted as an end marker rather than rejected; bin identity and list length are not verified. Any corrupted unaligned value other than `S` fails the alignment check or exact marker comparison before chunk metadata is dereferenced, and the allocator retains alignment and double-free checks.

## Lookup and initialization

- All 76 bins share the odd end marker `(uintptr_t) cache->link_mask | 1`. Small-bin lookup (`tcache_at_end_small`) uses `__builtin_expect_with_probability (!misaligned_mem (te), 1, 0.60)` (an experimental compile-time layout hint for GCC, not a runtime hit rate) so aligned hits fall through directly to removal while valid empty bins take one conditional jump before falling into `__libc_malloc2`, and any other unaligned value triggers the allocator diagnostic. Large-bin and aligned lookups validate heads and decoded links against `tcache_end (tcache)` before dereferencing `mem2chunk (te)`. The marker is never dereferenced.
- Large bins remain sorted by size. Starting with patch 2, separate head fast paths and `tcache_walk_large` preserve size order, exact-size selection, and last-in, first-out reuse among equal sizes, sharing the common marker check through `tcache_classify_ptr`. Moving the cold interior insertion walk into a `noinline` tail-called `tcache_put_large_walk` and tail-calling `malloc_printerr_tail` on insertion errors keeps zero callee-saved spills in `__libc_free`, while passing `tcache_bin_head (tc_idx)` (`__builtin_assume_aligned`, no inline assembly) into `tcache_get_large_or_fallback` maintains matching base-only head addressing across `malloc` and `free`.
- Both dummy caches (`inactive` and `disabled`) have zero slot counts, a zero mask, and static initializers setting all 76 heads to `(tcache_entry *) 1`. Because the marker is a constant integer rather than a self-pointer, both dummies are ready before `__ptmalloc_init` with zero dynamic relocations and no extra check on the lookup path.
- In the x86-64 shared library the two dummies occupy 1,536 bytes in read-only `.rodata` (up from 768 bytes in stock glibc 2.44), leaving `.data.rel.ro` unchanged at 11,616 bytes and `.relr.dyn` unchanged at 272 bytes (0 added relocations). On i686, the two dummies occupy 920 bytes in `.rodata` and `.relr.dyn` stays unchanged at 284 bytes.
- A zero cache count or failed cache allocation skips mask generation. After cache allocation succeeds, `tcache_link_mask` samples clock-based `random_bits()`, preserves `errno`, and requires a 32-bit word with 8 to 24 bits set (at least one quarter set and one quarter clear). Because `tcache_init` can run under an arena lock, retries are bounded to 8 attempts; if all 8 fail, XORing with `UINT32_MAX / 3` maps any rejected word into 9 to 23 set bits without disabling caching.
- Clock-derived masks are not cryptographically secure. Samples may be correlated or repeated, and a stuck clock yields a predictable mask. Fork copies the calling thread's cache and mask. The double-free marker `tcache_key` remains separate. Mask generation adds no startup `getrandom` request.
- The cache stores a single `uint32_t link_mask` with no separate TLS copy. Shutdown switches to the disabled dummy, drains the saved cache with its saved mask, and clears empty heads and `link_mask` with volatile stores. On this x86-64 build, `tcache_perthread_struct` grows from 760 to 768 bytes while libc `PT_TLS` remains unchanged at 128 bytes (72 bytes on i686).

## Performance

All measurements compare stock glibc 2.44, patch 1, and patches 1+2 within the same 12 matched blocks per workload. Each percentage is the median of `100 × (candidate / reference − 1)` in time per iteration across the 12 blocks (negative values mean faster). `Patch 2 vs Patch 1` isolates the incremental effect of patch 2; medians are computed separately and do not add up. `Faster` reports how many of the 12 blocks ran faster with both patches (`Full`) than stock.

### Cumulative patch comparison

Measured across 288 balanced launches covering all 8 workloads (35 metrics total).

| Driver | Cores | Workload | Patch 1 vs stock | Patch 2 vs Patch 1 | Full (1+2) vs stock | Faster |
| :--- | :---: | :--- | ---: | ---: | ---: | ---: |
| `thread` | Hybrid | 16 workers, mixed sizes | −5.99% | +1.31% | **−5.20%** | 11/12 |
| `simple` | P | 64 B, single-thread (×400) | +0.14% | +7.25% | **+7.02%** | 0/12 |
| `tcache` | P | 64 B, 4-slot | +10.51% | −0.02% | **+10.46%** | 0/12 |
| `tcache` | E | 64 B, 4-slot | −5.22% | −0.00% | **−4.83%** | 12/12 |
| `tcache` | P | 1 KiB, 4-slot | +10.39% | −0.09% | **+10.50%** | 0/12 |
| `tcache` | P | 2 KiB, 4-slot (`2 MiB` limit) | +8.62% | −11.32% | **−3.17%** | 12/12 |
| `tcache` | P | 8 KiB, 4-slot (`2 MiB` limit) | +9.51% | −10.89% | **−2.99%** | 12/12 |
| `tcache` | P | 64 B, 1-slot | −1.76% | −0.05% | **−1.84%** | 12/12 |
| `tcache` | E | 64 B, 1-slot | −3.13% | +0.00% | **−2.66%** | 8/12 |
| `tcache` | P | 1 KiB, 1-slot | −1.78% | +0.03% | **−1.79%** | 11/12 |
| `tcache` | P | 2 KiB, 1-slot (`2 MiB` limit) | +8.24% | −9.29% | **−1.69%** | 12/12 |
| `tcache` | P | 8 KiB, 1-slot (`2 MiB` limit) | +8.44% | −9.42% | **−1.90%** | 11/12 |

Driver names refer to `bench-malloc-thread`, `bench-malloc-simple`, and `bench-malloc-tcache`. `P` and `E` denote performance and efficiency cores; `Hybrid` allows all cores (`0–19`). Only the 2 KiB and 8 KiB `tcache` workloads set `glibc.malloc.tcache_max=2097152`; all other runs use the default limit. Both 1-slot and 4-slot `tcache` loops perform one allocation and one free per steady-state iteration.

For the four-slot P-core workloads at 2 and 8 KiB, patch 2 changed time per iteration by `−11.32%` and `−10.89%` relative to patch 1 (12/12 faster each), bringing both below stock. In the single-threaded 64 B P-core test, patch 1 alone stayed within `+0.24%` at ×100 and `−0.64%` at ×1600 relative to stock, whereas adding patch 2 shifted `_int_free_chunk` and `_int_malloc` by `+0x80` bytes (from emitting `tcache_put_large_walk`) and moved the full series to `+4.90%` at ×100 and `+5.22%` at ×1600 relative to stock.

### 1 KiB simple-batch breakdown

Measured within the same 288-launch P-core run of `bench-malloc-simple` at 1 KiB.

| Arena and mode | Batch | Patch 1 vs stock | Patch 2 vs Patch 1 | Full (1+2) vs stock | Faster |
| :--- | ---: | ---: | ---: | ---: | ---: |
| Main arena, post-join (MT) | 25 | −0.76% | −0.22% | **−1.04%** | 11/12 |
| Main arena, post-join (MT) | 400 | −0.19% | +0.20% | **+0.29%** | 4/12 |
| Main arena, single-thread (ST) | 25 | +0.22% | −0.25% | **+0.23%** | 5/12 |
| Main arena, single-thread (ST) | 400 | −0.36% | −0.04% | **−0.29%** | 7/12 |
| Thread arena | 25 | +1.44% | −2.43% | **−1.42%** | 12/12 |
| Thread arena | 400 | −0.05% | +0.21% | **+0.26%** | 4/12 |

All 12 1 KiB `bench-malloc-simple` metrics stayed between `−1.42%` and `+0.98%` of stock with both patches. Because small code-placement shifts can affect mixed tcache/arena batches on P cores (such as the 64 B single-thread batches above), patch 1 can be used standalone when default `tcache_max` leaves large bins unused.

### Dataset and host details

[Summary CSV](results/benchmarks.csv) reports all 105 cumulative comparisons across all 35 metrics, including faster counts and observed min–max ranges. [Matched observations](results/paired-times.csv) contain all 420 three-library block records (`stock`, `p1`, `p12`) with their within-block positions and native driver timing units. Each workload ran two 6-block rounds covering all 6 permutations of the three libraries twice (so each library occupied every position 4 times). All observations, including outliers, are retained.

Measurements used the three unmodified glibc 2.44 drivers on one Core i5-13600K with Linux 7.0.0-48-generic, the `powersave` governor, GCC 15.2.0, and GNU ld 2.46. Each process used the same shared loader and `libm`, and the runner verified the resolved `libc.so.6` digest before timing. Single-worker runs executed six concurrent blocks pinned to CPUs `0,2,4,6,8,10` (P) or `12–17` (E); 16-worker runs ran one process at a time across CPUs `0–19`. Results describe this configuration only.

## Validation

On Linux x86-64, independent clean glibc 2.44 builds of both patch 1 and patches 1+2 passed 319 checks with 42 unsupported HugeTLB tests and zero failures ([malloc test summary](results/malloc-check.sum), identical at both stages). On Linux i686 (`-m32 -march=i686`), an independent clean build of patches 1+2 passed 316 checks with 42 unsupported and zero failures ([i686 malloc summary](results/i686-malloc-check.sum)). See [check totals](results/check-totals.txt) for top-level and external test counts.

At both x86-64 stages, the independently built `libc.so` matches the timed library byte-for-byte in `.text`, `.rodata`, `.data.rel.ro`, `.relr.dyn`, `.data`, `.tdata`, and the stripped binary image (`objcopy -O binary -R .note.gnu.build-id`).

External tests exercise [lifecycle and sorted bins](tests/run.sh), [terminal-link parity and unaligned-link detection](tests/unaligned.c), [early allocations and new namespaces](tests/early.sh), [startup error handling](tests/startup.py), and [lazy initialization under seccomp](tests/seccomp.c). All 71 external checks passed at both x86-64 stages, and i686 stage 2 passed all 13 `unaligned.c` checks (2 sanity/parity and 11 `SIGABRT`) plus 35 startup fault-injection, lifecycle, and sorted-bin checks. Static GNU Hurd remains untested.

On this system the startup probe observed stock `getrandom` requests (`16` and `8` bytes on x86-64; `16` and `4` bytes on i686). Injected errors and short reads left caching enabled at nonzero counts, while `tcache_count=0` kept caching disabled. The seccomp probe blocks direct `getrandom` and `clock_gettime` system calls after startup; it requires a working userspace clock path, which may vary by platform.

## Build and test

Start in this repository with the GNU libc 2.44 release archive, the glibc build prerequisites, GCC 15, Python 3, and `strace` with fault injection support. These commands build locally without replacing the host libc.

```sh
set -e
echo '37f600f2bef3c5e8300147059568b2a2e40a7ad6ccc65ce942556d49429cc667  glibc-2.44.tar.xz' | sha256sum -c
tar -xf glibc-2.44.tar.xz
patch --batch --fuzz=0 -p1 -d glibc-2.44 < patches/0001-malloc-Use-per-tcache-masks-and-common-end-marker.patch
patch --batch --fuzz=0 -p1 -d glibc-2.44 < patches/0002-malloc-Specialize-large-tcache-bin-insertion-and-lookup.patch
mkdir build
(cd build && ../glibc-2.44/configure --prefix=/usr --disable-werror CC=gcc-15 CFLAGS="-O2 -g -U_FORTIFY_SOURCE")
make -C build -j8
TIMEOUTFACTOR=4 make -C build -j6 subdirs=malloc check
bash tests/run.sh build
bash tests/early.sh build
python3 -B tests/startup.py build
```

Run the unaligned-link and terminal-parity check and the optional Linux x86-64 seccomp check with core dumps disabled for the disposable abort/filter child processes.

```sh
ulimit -c 0
gcc-15 -O2 -std=c11 -fno-builtin -Wall -Wextra -Werror -pthread tests/unaligned.c -o build/unaligned
env -i GLIBC_TUNABLES=glibc.malloc.tcache_max=2097152 build/elf/ld.so --inhibit-cache --library-path build build/unaligned
gcc-15 -O2 -std=c11 -fno-builtin -Wall -Wextra -Werror -pthread tests/seccomp.c -o build/seccomp
env -i build/elf/ld.so --inhibit-cache --library-path build build/seccomp cached
env -i GLIBC_TUNABLES=glibc.malloc.tcache_count=0 build/elf/ld.so --inhibit-cache --library-path build build/seccomp disabled
```

For a Git checkout at the release tag, apply both files in order with `git am /path/to/patches/000[12]-*.patch`.
