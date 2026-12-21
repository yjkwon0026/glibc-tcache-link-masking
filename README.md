# SipHash masks and self-sentinels for glibc 2.44 tcache

This experimental [patch](glibc-2.44-tcache-siphash.patch) changes how glibc ends each tcache list and encodes the links between freed chunks. It changes only `malloc/malloc.c`.

**The design trades location binding for less direct address disclosure.** The final link no longer stores the 4 KiB region of the freed chunk in plain sight. A single mask now covers all links in one thread cache, so moving an encoded link across regions within that cache preserves its decoded value. The patch does not authenticate links.

On one x86-64 host, the default four-slot loop took **6.23–7.64% longer** than stock. With the cache limit raised to 2 MiB, the same loop took **13.50% less time at 2 KiB** and **12.80% less at 8 KiB**. These results cover the whole patch, including changes to large-bin traversal.

[Design](#design) · [Threat model](#threat-model) · [Address disclosure and limits](#address-disclosure-and-limits) · [Performance](#performance) · [Test results](#test-results) · [Build and test](#build-and-test-locally)

## Design

A thread cache groups freed chunks into 64 small bins and 12 large bins. Each bin has a head slot. Each cached entry has a `next` field in its payload.

| Property | Stock glibc 2.44 | Patched glibc 2.44 |
| --- | --- | --- |
| Empty bin | The head contains `NULL`. | The head points to its own slot. |
| Last entry | The decoded link is `NULL`. | The decoded link points to the bin's head slot, its sentinel. |
| Mask | The link field's address shifted right by 12 bits. | A nonzero pointer-width value derived once per cache using SipHash-2-4. |

### Why SipHash

The main reason is **compatibility with seccomp filters installed after allocator startup**. An application may allow `getrandom` during startup and block it before worker threads first use tcache. Requesting random bytes for each new cache would introduce a system call at that point. SipHash lets each worker derive its mask in user space from a key obtained at startup.

This avoids a per-cache `getrandom` call. Startup still needs random reads, and the clock read in `random_bits()` can fall back to a system call. A filter that terminates the process on a forbidden startup call leaves no opportunity to handle an error.

### Key and mask lifetime

1. At allocator startup, glibc requests a separate 128-bit key using pointer-sized nonblocking random reads. The double-free marker remains separate. **A short or failed read leaves tcache disabled** for that libc instance. Allocation continues through the arenas.
2. At cache initialization, the patch hashes one 64-bit word. The low 32 bits come from an atomic counter and the high 32 bits from the clock-based `random_bits()` helper. The clock adds variation. Secrecy depends on the process key. The result is converted to `uintptr_t` and retried if zero.
3. The cache stores the mask and keeps a thread-local copy for head insertion. Neither the thread pointer nor the cache address is a hash input. Cache hits use the stored mask. Teardown clears both copies after draining the lists.

For large bins, the patch checks the head before traversing the sorted list and keeps exact-size lookup. It moves large-request lookup and fallback into a separate function.

## Threat model

Address space layout randomization initially hides absolute addresses. An attacker can choose allocation sizes and the order of `malloc` and `free` calls, predict free-list order and know relative distances between chunks.

- A use-after-free bug permits reads and writes to multiple freed payloads, **each only while that chunk is in tcache**.
- Access begins at the link field and ends immediately before the next physical chunk's `mchunk_prev_size` field. Both words of the next header are excluded, even when a live allocation's usable size extends into the first word.
- The attacker has no direct access to chunk headers, cache control structures, arena state, the process memory map or arbitrary addresses.

## Address disclosure and limits

Let `A` be the address of the current `next` field, `E` its stored word and `M` the cached mask.

### Terminal links

With a `NULL` successor, stock Safe-Linking stores `E = A >> 12`. This identifies the link's 4 KiB region without any knowledge of chunk spacing. The offset within the region remains unknown.

With a sentinel at address `S`, the patch stores `E = M XOR S`. Keeping a null successor would expose `M` directly. The sentinel removes that direct disclosure while its absolute address is unknown.

### Nonterminal links

For a successor at signed offset `Δ`, stock stores `E = (A >> 12) XOR (A + Δ)`. Both operands depend on the same unknown address, even across 4 KiB regions. Narrowing the candidate set is **partial disclosure**. Only a single remaining candidate establishes **unique recovery** of both addresses.

The patch stores `E = M XOR (A + Δ)`. Knowing the offset alone no longer reduces this expression to the stock equation in `A`. This change comes from the mask. The sentinel only affects the end of a list.

### Remaining limits

All bins and address regions of a cache share one mask. Multiple observations can retain information about the relationships between addresses. A fork inherits the key and any live cache. New masks can repeat. The counter can wrap and clock values need not be unique.

SipHash derives the mask once. It does not verify individual links. The design provides no general protection against link replay or tcache poisoning. The tests below cover correctness and timing. They do not quantify residual disclosure or establish address confidentiality.

## Performance

[All 137 conditions](results/benchmarks.csv) · [423 paired metric observations](results/paired-times.csv)

The tables compare elapsed time with stock glibc 2.44. **Positive values mean slower execution.** Each entry is the median of `100 × (patched ticks / stock ticks − 1)` computed within matched pairs. We kept all observations, including the selected repeats.

### Fixed-size requests

`bench-malloc-tcache` alternates allocation and release using one or four pointer slots. The number of slots describes the loop. The cache capacity stayed at the default 16 entries per bin.

| Request | Cache limit | Pairs per loop | One slot | Four slots |
| --- | --- | ---: | ---: | ---: |
| 64 B | Default | 3 | −0.96% | +6.23% |
| 512 B | Default | 3 | −1.18% | +6.57% |
| 1 KiB | Default | 3 | +0.24% | +7.64% |
| 1 KiB | 2 MiB | 3 | −1.53% | +8.35% |
| 2 KiB | 2 MiB | 3 | −6.94% | −13.50% |
| 8 KiB | 2 MiB | 6 | −10.21% | −12.80% |

The patch took longer in all nine default four-slot pairs. Requests of 2 and 8 KiB exceed the default cache limit. With `glibc.malloc.tcache_max=2097152`, both loops were faster in every pair at those sizes. At 8 KiB one unusually slow stock run prompted a repeat. The four-slot median changed from −9.23% in the first round to −15.95% in the repeat.

### Batch allocations

`bench-malloc-simple` allocates and frees batches of 25, 100, 400 and 1,600 objects in three contexts. These are the main arena before and after creating a thread, and a worker's arena. Each of the 12 conditions per size has three pairs at the default cache limit.

Across ten sizes from 8 B to 4 KiB, the median of the 12 condition medians ranged from **−0.54% to +0.85%**. Individual conditions varied more. For example, batches of 400 objects of 32 B in the single-threaded main arena took 5.12% longer.

### Mixed request sizes

`bench-malloc-thread` varies request sizes and reports time per iteration. The cache limit stayed at its default.

| Threads | Pairs | Median change | Range of paired changes |
| ---: | ---: | ---: | ---: |
| 1 | 3 | −4.00% | −6.21% to −0.67% |
| 4 | 3 | −1.43% | −8.50% to +3.25% |
| 8 | 3 | −1.37% | −1.67% to +0.99% |
| 16 | 6 | +0.49% | −7.26% to +11.37% |
| 32 | 6 | −0.87% | −2.37% to +5.30% |

At 16 and 32 threads the median changed sign when we reversed launch order. Neither result establishes a consistent speedup or slowdown. The 32-thread run shared 20 logical CPUs.

<details>
<summary>Build, run order and CSV fields</summary>

- Intel Core i5-13600K, Linux 7.0.0-48-generic x86-64, powersave governor, variable frequency, GCC 15.2.0 and GNU ld 2.46.
- Stock and patched libraries shared the loader, non-allocator objects and three unmodified [glibc 2.44 benchmark drivers](https://sourceware.org/git/?p=glibc.git;a=tree;f=benchtests;hb=glibc-2.44). Only the allocator object changed. The published patch produces the measured source byte for byte.
- Each build ran once per block. We ran one process at a time, rotating three builds through all launch positions. The CSVs retain the stock and patched runs from each block. They cover 72 launches per build. A single launch can report several metrics.
- Single-CPU cases used logical CPU 2. The 4, 8, 16 and 32 worker configurations used CPUs 2/4/6/8, 0/2/4/6/8/10/12/13, 0–15 and 0–19 respectively.
- Each condition had three initial blocks. After inspecting the data, we repeated the 8 KiB fixed-size case and the 16- and 32-thread cases in reverse order for three more blocks each. Small samples, scheduling and code layout limit precision. The benchmarks do not isolate first-cache initialization costs.
- The argument is a byte count or a thread count. Numeric cache limits are in bytes. For tcache, `simple` and `optimized` mean one and four slots. Each paired row gives the round, CPU set, block, launch positions within the block, driver ticks and percentage change. Quartiles use inclusive interpolation.

</details>

## Test results

On x86-64, [the glibc check summary](results/malloc-check.sum) records **319 passes, 42 unsupported tests and zero failures**. This includes seven top-level passes and 312 malloc passes. All unsupported cases used the huge-page setting `malloc-hugetlb2`.

The [local runner](tests/run.sh) passed all 30 cases on x86-64 and the same tests passed under QEMU i386. The [18 lifecycle cases](tests/lifecycle.c) cover cache settings, alignment, thread exit and fork. The [12 large-bin cases](tests/sorted.c) check sorted insertion, equal-size reuse and lookup misses.

The fixed-length helper matched one known vector and 4,096 additional comparisons with libsodium. Separate test builds simulated a failed first key read and a short second read. Both disabled caching and passed the lifecycle test. The x32 library linked. AArch64, ARMv7 and RISC-V 64 checks covered allocator object compilation only.

On x86-64 Linux, a seccomp filter installed after startup terminated a control child with `SIGSYS` on a direct `getrandom` system call. With the same filter active, eight newly created workers initialized and used tcache successfully. The test also checked allocation with caching disabled.

## Build and test locally

Start in the repository root on x86-64 Linux with the glibc build prerequisites, including GCC 15, GNU Make, GNU Awk and Bison. Place the GNU libc 2.44 archive here as `glibc-2.44.tar.xz`. These commands use the local loader without installing glibc on the host.

```sh
set -e
echo '37f600f2bef3c5e8300147059568b2a2e40a7ad6ccc65ce942556d49429cc667  glibc-2.44.tar.xz' | sha256sum --check
echo 'a56159e63f3dd9d5d91621f2c84e190c435c342756c6d0a934e806c03aaec05f  glibc-2.44-tcache-siphash.patch' | sha256sum --check
tar -xf glibc-2.44.tar.xz
patch --batch --fuzz=0 -p1 -d glibc-2.44 < glibc-2.44-tcache-siphash.patch
mkdir build
(cd build && ../glibc-2.44/configure --prefix=/usr --disable-werror CC=gcc-15 CFLAGS="-O2 -g -U_FORTIFY_SOURCE")
make -C build -j16
TIMEOUTFACTOR=4 make -C build -j6 subdirs=malloc check
bash tests/run.sh build
```

Run the three drivers with their default Makefile arguments from the same directory. The additional cache limits, thread counts and paired schedule are described above.

```sh
make -C build bench BENCHSET="malloc-tcache malloc-simple malloc-thread"
```
