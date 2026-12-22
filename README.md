# Per-cache masks and self-referential sentinels for glibc 2.44

This series replaces Safe-Linking in all 76 tcache bins with a per-cache mask and a self-referential sentinel for each bin. It applies to the `glibc-2.44` release tag at `c3a3a9808ad3ab4a3336836833f83288b672ccbf`.

**Patch 1 works on its own. Patch 2 requires patch 1.** Compare Common with stock to measure the representation change and Split with Common to measure the extra effect of specializing insertion and lookup in large tcache bins.

| Stage | What to apply | Behavior |
| --- | --- | --- |
| Stock | GNU libc 2.44 release | Safe-Linking and NULL termination |
| Common | [1/2 · Per-cache masks and sentinels](patches/0001-malloc-Use-per-tcache-masks-and-self-referential-sentinels.patch) | New link representation with a shared walk for large tcache bins |
| Split | [2/2 · Insertion and lookup in large tcache bins](patches/0002-malloc-Specialize-large-tcache-bin-insertion-and-lookup.patch) after 1/2 | Separate head checks and sorted walks, with an out-of-line fallback for large requests in malloc |

## Threat model

Address space layout randomization (ASLR) initially hides absolute addresses. The attacker chooses allocation sizes and the order of `malloc` and `free` calls, predicts the order of chunks in each free list and may know the signed offsets between chunks.

- A use-after-free bug allows reads and writes to multiple freed payloads, **each only while that chunk is in tcache**.
- Access starts at the `next` field and stops immediately before the next physical chunk's `mchunk_prev_size`. Both words of the next header are excluded, even when a live allocation's usable size extends into the first word.
- The attacker has no direct access to chunk headers, tcache control structures, arena state, the process memory map or arbitrary addresses.

## Representation and limits

### One stored link

Let `A` be the address of the entry's `next` field, `D` the signed offset from that field to its successor, `S` the address of the bin's head slot and `M` the cache mask.

| Entry | Stock stored word | Patched stored word |
| --- | --- | --- |
| Last in bin | `A >> 12` | `M XOR S` |
| Has a successor | `(A >> 12) XOR (A + D)` | `M XOR (A + D)` |

**Terminal links.** Stock exposes the link's 4 KiB region even when distances are unknown. The sentinel removes that direct disclosure. An empty head holds its own address. Heads remain unencoded.

**Nonterminal links.** Under stock Safe-Linking, a known offset `D` makes both operands depend on the same unknown address `A`. The stored word can narrow the possible address pairs. If only one pair remains, both addresses are known. The patched representation uses a mask independent of the link's location.

### Two links sharing a mask

Consider two patched links that point to entries at addresses `A` and `B`. Here the addresses refer to the targets of the links. If both links use the same mask `M`, it cancels when the stored words are XORed.

```text
masked_A = M XOR A
masked_B = M XOR B
masked_A XOR masked_B = A XOR B
```

Even if `B = A + offset` and the offset is known, **the XOR and offset alone do not guarantee a unique value of `A`**. Different address pairs can have the same XOR and the same signed offset. A smaller set of possible pairs still constitutes partial disclosure. Additional observations or address constraints may narrow that set further, potentially to a single pair. The measurements below do not quantify this residual disclosure.

### Integrity trade-off

Copying an encoded link within one cache preserves its decoded value even across 4 KiB regions. The scheme does not authenticate links. Alignment and double-free checks remain in place.

## Initialization and lifetime

- Allocator startup initializes two dummy caches with zero slot counts and self-referential heads. The runtime loop leaves both dummies writable outside RELRO.
- After applying `glibc.malloc.tcache_count`, the allocator requests a separate 128-bit key in pointer-sized reads. Count zero skips all additional reads. On this x86-64 test the request lengths were 16 and 8 bytes at count zero, and 16, 8, 8 and 8 bytes by default. The existing double-free marker is separate.
- **A failed or short key read disables tcache for this libc instance for its lifetime.** This includes transient EAGAIN. Allocation continues through the arenas. There is no retry.
- Cache creation derives a nonzero pointer-width mask using SipHash-2-4 with a 32-bit sequence number and a cached ID. NPTL uses the thread descriptor's TID, the Hurd uses its PID and the generic fallback uses zero. Lazy initialization needs no additional system calls for mask derivation. Fork copies the key, counter and calling thread's cache. Masks may repeat.
- The cache owns the mask. Head insertion reads a TLS copy. Explicit link helpers take the mask as an argument. Shutdown switches to the disabled dummy, drains the saved cache with its own mask and clears both copies.
- The empty GNU assembly constraint in `tcache_bin_head` encourages the compiler to reuse the head address for the sentinel comparison and the update. It applies to small tcache bin lookups in `malloc` and `calloc` and to the insertion and lookup walks for large tcache bins. Its effect can depend on the compiler and architecture. Patch 2 preserves size order, exact matches and last-in, first-out reuse among equal sizes.

## Space costs on x86-64

| Quantity | Stock | Common | Split |
| --- | ---: | ---: | ---: |
| Per-thread cache structure, bytes | 760 | 768 | 768 |
| Internal allocation, bytes | 768 | 784 | 784 |
| libc TLS memory, bytes | 128 | 136 | 136 |
| Dummy storage per libc instance, bytes | 768 | 1,536 | 1,536 |
| malloc.os .text, bytes | 22,902 | 23,478 | 23,350 |
| RELR relocation targets | 1,095 | 1,095 | 1,095 |

The live cache is allocated lazily. The chunk sizes include allocator rounding. Stock overlaps the two dummy caches in a read-only union. The new layout gives each dummy its own head slots. Initializing the self-references at startup avoids extra head relocations and leaves the storage writable.

## Performance

[Matched times](results/paired-times.csv) · [Direct comparisons](results/benchmarks.csv)

Measurements used the three unchanged glibc 2.44 drivers on one Intel Core i5-13600K running x86-64 Linux with GCC 15.2.0 and GNU ld 2.46. We reused one loader, libm and driver set and verified the loaded libc for each launch. The table gives median paired changes in elapsed time per iteration, computed as `100 * (candidate / reference - 1)`. A negative value means less time. Each column uses the indicated reference directly.

| Workload | Common vs stock | Split vs stock | Split vs Common |
| --- | ---: | ---: | ---: |
| Default, pooled, one slot | +7.12% | -1.64% | -8.31% |
| Default, pooled, four slots | +7.29% | +5.15% | -2.10% |
| 64 B, one slot | +7.09% | -1.68% | -8.31% |
| 64 B, four slots | +7.95% | +3.42% | -2.51% |
| 512 B, one slot | +8.05% | +0.77% | -6.96% |
| 512 B, four slots | +6.99% | +5.20% | -2.52% |
| 1 KiB, one slot | +7.10% | -2.04% | -8.56% |
| 1 KiB, four slots | +7.03% | +6.18% | -1.40% |
| 2 KiB, raised limit, one slot | +12.28% | -8.10% | -17.92% |
| 2 KiB, raised limit, four slots | +10.76% | -11.06% | -19.96% |
| 8 KiB, raised limit, one slot | +13.62% | -7.83% | -18.05% |
| 8 KiB, raised limit, four slots | +10.29% | -12.26% | -20.67% |
| Batch, median of 96 conditions | +0.22% | +0.00% | -0.44% |
| Mixed sizes, 16 workers | +0.45% | +2.28% | +2.04% |

- **bench-malloc-tcache** ran six processes concurrently, one pinned to each of six P-cores (CPUs 0, 2, 4, 6, 8 and 10). Two blocks each covered all six launch orders, giving 12 pairs per size. The pooled default value spans 36 pairs at 64, 512 and 1024 bytes. The larger requests used `glibc.malloc.tcache_max=2097152`. The default limit excludes those requests.
- **bench-malloc-simple** used the same CPUs and six orders for each power-of-two request size from 8 through 1024 bytes. Each condition contributes one result, the median of six paired changes. The batch row gives the median across all 96 conditions.
- **bench-malloc-thread** measured time per iteration at the default cache limit with 16 workers on CPUs 0–15 and six matched pairs. These samples characterize one machine and configuration.
- The paired CSV records all three times from each group in the driver's native timing units. Each group shares a CPU set, argument, block, metric and cache limit. The summaries include pair counts, faster counts and ranges.

The second patch reduced the repeated large-hit times in every four-slot pair at both raised sizes. It also changed code generation for small requests. On this build Common saves and restores `%rbx` on the small malloc hit and Split does not. The timings include such effects and do not isolate the fallback attribute, interior traversal or missed lookups.

The 16-worker results went the other way. Split took longer than Common in five of six pairs. The batch figure rounds to zero against stock, with individual condition medians ranging from -5.45% to +3.04%. The largest slowdown occurred in the single-threaded main arena with batches of 25 allocations of 1 KiB. The tests do not establish an overall throughput improvement.

## Validation

Patch 1 registers four tests in `malloc/Makefile` under `tests-internal`. Run `make subdirs=malloc check` after either stage to execute them.

| Test | What it checks |
| --- | --- |
| `tst-malloc-tcache-sentinel` | Two small bins repeatedly empty and refill in worker threads. It checks LIFO reuse and zeroing, then exits with both bins populated. |
| `tst-malloc-tcache-disabled` | With a zero cache count, freeing a small allocation reduces the arena's in-use byte count. |
| `tst-malloc-tcache-large` | Three lookup misses leave the sorted entries available. The test checks exact-size reuse, equal-size LIFO order, zeroing and refill after draining. |
| `tst-malloc-tcache-key` | A test-local reader simulates errors, empty and short reads at each key position. A complete read must reproduce the eight-byte SipHash-2-4 reference vector. |

The allocator and key test include the same private `malloc/tcache-key.h`. The simulated reader affects only the test executable. The separate startup check below exercises the actual libc initialization path.

Separate out-of-tree tests passed at both stages. The [lifecycle and sorted-bin checks](tests/run.sh) covered 18 cache configurations and all 12 large bins on x86-64. [Early allocation checks](tests/early.sh) covered eight configurations including preinit, constructors and a new libc namespace. [Startup tests](tests/startup.py) covered six count settings and six simulated key-read failures per stage. A post-startup [seccomp check](tests/seccomp.c) passed with caching enabled and disabled.

The [glibc malloc check summary](results/malloc-check.sum) was identical for each stage, with 316 passes, 42 unsupported tests and no failures in the malloc subdirectory. Including seven top-level checks, [each full invocation](results/check-totals.txt) reported 323 passes, 42 unsupported tests and no failures. The early allocation tests also passed in a static build. The performance data above come from the builds before test integration. For each patched stage the rebuilt library matched the timed library in `.rodata`, `.data.rel.ro` and `.relr.dyn`. Only 17 assertion line numbers changed in `.text`. All results are for Linux x86-64. We did not run `build-many-glibcs.py` or verify the Hurd and generic ID paths for this revision.

## Build and test

Start in this repository with a clean GNU libc 2.44 archive and the glibc build prerequisites on x86-64 Linux. These commands use a local loader. Omit the second patch command to test Common alone. Use a fresh directory for each configuration.

```sh
set -e
echo '37f600f2bef3c5e8300147059568b2a2e40a7ad6ccc65ce942556d49429cc667  glibc-2.44.tar.xz' | sha256sum -c
tar -xf glibc-2.44.tar.xz
patch --batch --fuzz=0 -p1 -d glibc-2.44 < patches/0001-malloc-Use-per-tcache-masks-and-self-referential-sentinels.patch
patch --batch --fuzz=0 -p1 -d glibc-2.44 < patches/0002-malloc-Specialize-large-tcache-bin-insertion-and-lookup.patch
mkdir build
(cd build && ../glibc-2.44/configure --prefix=/usr --disable-werror CC=gcc-15 CFLAGS="-O2 -g -U_FORTIFY_SOURCE")
make -C build -j8
TIMEOUTFACTOR=4 make -C build -j6 subdirs=malloc check
bash tests/run.sh build
bash tests/early.sh build
python3 -B tests/startup.py build
```

The [startup check](tests/startup.py) uses Linux strace fault injection and expects the x86-64 request sequence above. The optional [seccomp check](tests/seccomp.c) installs a process-local filter after startup.

```sh
ulimit -c 0
gcc-15 -O2 -std=c11 -fno-builtin -Wall -Wextra -Werror -pthread tests/seccomp.c -o build/seccomp
env -i build/elf/ld.so --inhibit-cache --library-path build build/seccomp cached
env -i GLIBC_TUNABLES=glibc.malloc.tcache_count=0 build/elf/ld.so --inhibit-cache --library-path build build/seccomp disabled
```

For a Git checkout of glibc 2.44, apply the two files with `git am /path/to/patches/000[12]-*.patch` in order. For performance comparisons, use the same loader, libm and benchmark drivers for each libc and verify the resolved library with the loader's `--list` option.
