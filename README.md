# Per-cache masks and bin sentinels for glibc 2.44

This two-patch series changes how glibc stores links in all 76 tcache bins. It targets the GNU libc 2.44 release at `c3a3a9808ad3ab4a3336836833f83288b672ccbf`.

1. [Per-cache masks and sentinels](patches/0001-malloc-Use-per-tcache-masks-and-self-referential-sentinels.patch) replaces the position-dependent encoding, handles empty bins and adds three internal tests. This patch works independently.
2. [Large-bin insertion and lookup](patches/0002-malloc-Specialize-large-tcache-bin-insertion-and-lookup.patch) specializes the sorted walks and moves the large-request fallback out of `__libc_malloc`. Apply it after patch 1.

[Build and test](#build-and-test) · [Results](#performance) · [Paired observations](results/paired-times.csv)

## Threat model

ASLR initially hides absolute addresses. The attacker chooses allocation sizes and the order of `malloc` and `free` calls, predicts the order of entries in each free list and may know signed offsets between chunks.

- A use-after-free bug allows reads and writes to multiple freed payloads **only while each chunk is in tcache**.
- Access begins at the link field and stops immediately before the next physical chunk's `mchunk_prev_size`. Both words of the next header are excluded, even if a live allocation's usable size would extend into the first word.
- The attacker has no direct access to chunk headers, tcache control structures, arena state, the process memory map or arbitrary addresses.

## Link representation and limits

Let `A` be the address of the link field, `D` its signed offset to the successor, `H` the address of the bin's head slot and `M` the per-cache mask. The end marker `S` is `H + 1 byte` for small bins and `H` for large bins. Empty heads hold the marker directly. Only entry links are encoded.

| Entry | Stock stored word | Patched stored word |
| --- | --- | --- |
| Terminal | `A >> 12` | `M XOR S` |
| Nonterminal | `(A >> 12) XOR (A + D)` | `M XOR (A + D)` |

**Terminal links.** Stock reveals the link's 4 KiB region without any offset information. The sentinel removes this direct disclosure and avoids encoding NULL, which would expose the mask.

**Nonterminal links.** With a known offset, both stock operands depend on the same unknown address. A reduced candidate set constitutes partial disclosure. Unique recovery requires a single remaining pair. The patched mask is generated independently of the link address.

**Multiple observations.** XORing two words encoded with the same mask cancels the mask and reveals the XOR of the targets. Knowing their relative distance need not determine a unique pair. Additional constraints may further narrow the candidates. The timing results do not measure residual disclosure.

**Integrity.** Moving an encoded link within one cache preserves its decoded value even across pages. The scheme does not authenticate links. The allocator retains alignment and double-free checks.

## Lookup and initialization

- Small bins use the second byte of the head slot as a deliberately unaligned marker. An aligned head proceeds to ordinary removal. An unaligned head is a miss only if it matches that bin's exact marker. All other unaligned heads trigger the allocator diagnostic. The marker is never dereferenced.
- Large bins use the slot address itself. Separate insertion and lookup walks preserve size order, exact-size selection and last-in, first-out reuse among equal sizes.
- Startup initializes two writable dummy caches with zero slot counts. A zero cache count or failed cache allocation skips mask generation. After a successful allocation, `tcache_link_mask` uses clock-based `random_bits()`, preserves `errno` and retries until a nonzero word has at least one quarter of its bits set and one quarter clear. **Persistent rejection can stall initialization indefinitely**, including while holding an arena lock.
- Clock samples can repeat. The bit-count filter guarantees neither unpredictability nor uniqueness. Fork copies the calling thread's cache and mask. The double-free marker `tcache_key` remains separate. Mask generation adds no startup `getrandom` request.
- The cache owns the mask. Head insertion uses a TLS copy. Shutdown switches to the disabled dummy, drains the saved cache with its own mask and clears both copies. On this x86-64 build, the per-thread cache structure grows from 760 to 768 bytes and libc TLS from 128 to 136 bytes.

## Performance

The following results compare **both patches together with stock glibc 2.44**. Negative values mean less time per iteration. Each value is the median of per-block changes computed as `100 × (patched / stock − 1)`.

| Driver | CPU | Request or workers | Metric | Pairs | Change |
| --- | --- | --- | --- | ---: | ---: |
| bench-malloc-simple | P | 64 B | Single-thread main arena, 100 allocations | 24 | −0.70% |
| bench-malloc-simple | P | 64 B | Single-thread main arena, 400 allocations | 24 | −0.43% |
| bench-malloc-simple | P | 64 B | Single-thread main arena, 1600 allocations | 24 | −1.95% |
| bench-malloc-thread | P | 6 workers | Mixed sizes | 12 | −3.45% |
| bench-malloc-thread | E | 6 workers | Mixed sizes | 12 | −3.00% |
| bench-malloc-thread | Hybrid | 16 workers | Mixed sizes | 12 | −2.92% |
| bench-malloc-tcache | P | 64 B | Four slots | 24 | +2.59% |
| bench-malloc-tcache | P | 512 B | Four slots | 24 | +3.64% |
| bench-malloc-tcache | P | 1024 B | Four slots | 24 | +6.00% |
| bench-malloc-tcache | P | 2048 B | Four slots | 24 | −12.10% |
| bench-malloc-tcache | P | 8192 B | Four slots | 24 | −12.50% |
| bench-malloc-tcache | E | 64 B | Four slots | 24 | +1.43% |
| bench-malloc-tcache | E | 1024 B | Four slots | 24 | −0.68% |

Mixed-size medians improved in all six CPU configurations. The P-core four-slot test at 1024 B was slower in all 24 pairs. At 2048 and 8192 B it was faster in all 24 pairs at each size. Only those two larger requests used `glibc.malloc.tcache_max=2097152`. One-slot and four-slot runs each perform one allocation and one free per steady-state iteration.

[All 56 metrics](results/benchmarks.csv) include faster counts and observed ranges. [Paired times](results/paired-times.csv) contain 1,296 matched observations in each driver's native timing units. Rows identify the round, CPU set, block and original positions within a balanced four-library schedule. The CSV retains the stock and final runs only. All of their observations, including outliers, are included. For example, the 400-allocation row above was faster in 13 of 24 pairs, with changes from −7.53% to +44.29%.

Measurements used the three unmodified glibc 2.44 drivers on one Core i5-13600K with Linux 7.0.0-48-generic, the powersave governor, GCC 15.2.0 and GNU ld 2.46. Each process used the same loader and libm. The runner verified the resolved libc. Single-worker blocks ran concurrently on CPUs 0,2,4,6,8,10 (P) or 12–17 (E). Two-worker processes used CPU pairs 0+2, 4+6 and 8+10. Six-worker runs used one of the two core sets. The hybrid group allowed CPUs 0–19. Results describe this configuration only.

## Validation

On Linux x86-64, patch 1 alone and both patches together each passed 322 checks with 42 unsupported and zero failures. The [malloc test summary](results/malloc-check.sum) is identical for both stages. The [invocation totals](results/check-totals.txt) also include seven top-level checks. All 58 external checks passed at each stage.

The allocator sources after both patches match those used for the timings. The rebuilt libc matched the measured library in `.text`, `.rodata`, `.data.rel.ro`, `.relr.dyn`, `.data` and `.tdata`.

The series includes internal tests for small-bin reuse and teardown, disabled caching and large-bin ordering. External tests exercise [lifecycle and sorted bins](tests/run.sh), [early allocations and new namespaces](tests/early.sh), [startup error handling](tests/startup.py) and [lazy initialization under seccomp](tests/seccomp.c).

On this system the startup probe observed 16-byte and 8-byte `getrandom` requests. Injected errors and short reads left caching enabled at the default count. Count zero kept caching disabled. The seccomp probe blocks direct `getrandom` and `clock_gettime` system calls after startup. It requires a working userspace clock path, which may vary by platform.

## Build and test

Start in this repository with the GNU libc 2.44 release archive, the glibc build prerequisites, GCC 15, Python 3 and strace with fault injection support. These commands build locally without replacing the host libc.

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

For the optional Linux x86-64 seccomp check, disable core dumps for the disposable filter probes.

```sh
ulimit -c 0
gcc-15 -O2 -std=c11 -fno-builtin -Wall -Wextra -Werror -pthread tests/seccomp.c -o build/seccomp
env -i build/elf/ld.so --inhibit-cache --library-path build build/seccomp cached
env -i GLIBC_TUNABLES=glibc.malloc.tcache_count=0 build/elf/ld.so --inhibit-cache --library-path build build/seccomp disabled
```

For a Git checkout at the release tag, apply both files in order with `git am /path/to/patches/000[12]-*.patch`.
