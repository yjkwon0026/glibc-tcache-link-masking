# Tcache TLS page mask and self-sentinels for glibc 2.44

This experimental patch changes how glibc marks the end of a thread's list of cached allocations and how it masks pointers between entries. It changes only `malloc/malloc.c`. We tested it on x86-64.

[Download the patch](glibc-2.44-tcache-self-sentinels.patch) · [How it works](#how-it-works) · [Threat model](#threat-model) · [Address disclosure](#address-disclosure-and-limits) · [Performance](#performance) · [Test results](#test-results) · [Build locally](#build-and-test-locally)

In the four-slot allocation loop, **1 KiB requests took 5.80% longer** than stock glibc with default settings. With the cache limit raised to 2 MiB for both builds, **2 KiB and 8 KiB requests took 7.40% and 6.20% less time**, respectively. Each comparison had eight matched pairs. These results describe one machine and workload.

> **Security scope**
>
> The patch aims to limit address disclosure through cached links. The tests measure allocator behavior and timing. They provide no guarantee of address confidentiality or protection against link tampering.

## How it works

The thread cache (tcache) groups freed allocations by size. Each group, called a bin, has a head slot that points to the first entry. Each entry stores a link to its successor.

| Property | Stock glibc 2.44 | Patched glibc 2.44 |
| --- | --- | --- |
| Empty bin | The head slot contains `NULL`. | The head slot points to itself. |
| Last entry | Its decoded link is `NULL`. | Its decoded link points to the bin's head slot, called the sentinel. |
| Link mask | Derived from the address of each link field. | Derived from the address of the thread-local `tcache` variable. |

The patch initializes all 64 small bins and 12 large bins with their own sentinels. It computes the mask as `(uintptr_t) &tcache >> 12` and caches a copy in thread-local storage (TLS) for insertion at the head. Both copies are cleared after the cache drains. The mask can repeat when a TLS address is reused. Links within a thread share the mask, which does not authenticate them or bind them to a storage location.

For large bins, the patch checks the head before traversing the sorted list. It keeps exact-size lookup and moves large-request lookup and fallback into a separate function. The timing results cover all these changes together.

## Threat model

Address space layout randomization (ASLR) initially hides absolute heap addresses. We assume an attacker can choose allocation sizes and the order of `malloc` and `free` calls, predict list order and know relative distances between chunks.

- A use-after-free bug allows reads and writes to multiple freed payloads, **each only while that chunk is in tcache**.
- Access starts at the link field and stops immediately before the next physical chunk's `mchunk_prev_size` field. Both words of the next header are excluded, even when the first would be usable in a live allocation.
- The attacker has no direct access to chunk headers, cache control structures, arena state, the process memory map or arbitrary addresses.

## Address disclosure and limits

The [patch](glibc-2.44-tcache-self-sentinels.patch) removes the direct heap region leak from the last link and breaks the relationship that stock Safe-Linking creates between a link's position and its mask. These conclusions follow from the encoding. The tests have not measured how much address information remains.

Let `A` be the address of the entry's `next` field and `E` the word stored there. The patch uses the per-thread mask `M = (uintptr_t) &tcache >> 12`.

### Terminal links and direct mask disclosure

**Stock.** The last entry points to `NULL`, so `E = (A >> 12) XOR 0 = A >> 12`. A single read identifies the 4 KiB region containing the link without any knowledge of chunk spacing. The offset within that region remains unknown.

**Patched.** The last entry points to its bin's head slot at address `S`, so `E = M XOR S`. Switching to the TLS mask removes `A >> 12` from the encoding. Keeping `NULL` would expose `M` instead. The sentinel prevents that direct disclosure because the head slot's absolute address is unknown under the threat model.

### Nonterminal links and address recovery with a known offset

**Stock.** If the signed distance to the successor is `Δ`, then `E = (A >> 12) XOR (A + Δ)`. Both operands depend on the same unknown address `A`. Narrowing the candidate set is **partial disclosure**. Only one remaining candidate establishes **unique recovery** of both addresses.

**Patched.** The stored word is `E = M XOR (A + Δ)`. Knowing the distance between two heap entries does not determine the address of the TLS variable. While `M` remains unknown, the stored word and offset no longer give the stock equation in `A` alone. Only the mask change matters here because the successor is a real entry.

### Mask reuse and tcache poisoning remain concerns

Stock links in the same 4 KiB region share a mask. The patch **widens mask reuse** to all bins and regions in one thread. An attacker who learns any heap address by other means can recover `M` from one link. That reveals the 4 KiB region of the TLS variable and allows forged links anywhere in the thread. XORing two stored links cancels `M` and leaves the XOR of their decoded pointers, `P1 XOR P2`. With a known offset, a single pair shows only which bits change when the offset is added, not `P1` itself. Pairs at several chosen offsets can reveal more bits, bounded by the heap span the attacker can arrange. The encoding does not authenticate a link or bind it to its location, so the patch provides no general protection against link replay or tcache poisoning.

### The mask is tied to the libc load address

The `tcache` pointer sits at a fixed offset from the thread pointer. On our glibc 2.44 build, the main and worker thread pointers were at constant offsets from the libc base in 50 of 50 runs on one x86-64 host. A libc address therefore gives `M`. Conversely, one heap address and one stored link give `M`, which gives the libc base. Stock Safe-Linking does not connect these regions.

## Performance

All percentages are **changes in time relative to stock glibc 2.44**. Negative values mean faster execution. Each pair uses the same request size or thread count and cache settings on both builds. The three drivers are the unmodified [glibc 2.44 benchtests](https://sourceware.org/git/?p=glibc.git;a=tree;f=benchtests;hb=glibc-2.44) `bench-malloc-tcache`, `bench-malloc-simple` and `bench-malloc-thread`. Runs were pinned to separate physical cores under the powersave governor, without a fixed CPU frequency. See [the measurement details](#how-to-read-the-measurements).

[Summary of all 40 conditions](results/benchmarks.csv) · [Individual paired times](results/paired-times.csv)

### Fixed-size requests

`bench-malloc-tcache` alternates allocation and release using either one or four pointer slots. Slot count describes the benchmark loop. The cache capacity stays at the default 16 entries per bin.

| Request | Cache limit | Pairs per loop | One slot | Four slots |
| --- | --- | ---: | ---: | ---: |
| 64 B | Default | 4 | +3.13% | +6.02% |
| 512 B | Default | 4 | −1.28% | +6.30% |
| 1 KiB | Default | 8 | −1.07% | **+5.80%** |
| 1 KiB | 2 MiB | 4 | −1.09% | +6.58% |
| 2 KiB | 2 MiB | 8 | −9.05% | **−7.40%** |
| 8 KiB | 2 MiB | 8 | −8.41% | **−6.20%** |

At 1 KiB with default settings, all eight four-slot pairs were slower. The one-slot result was less stable, changing from −1.18% in the first round to +3.20% in the repeat. At 2 and 8 KiB every pair was faster in both loops. These larger requests exceed the default cache limit. The measurements use `glibc.malloc.tcache_max=2097152` and do not predict performance with large requests left uncached.

### Batch allocations

`bench-malloc-simple` allocates a batch before freeing it. We tested batches of 25, 100, 400 and 1,600 objects in a single-threaded main arena, a multithreaded main arena and a thread arena. Each condition had four pairs.

| Object size | Cache limit | Median across 12 conditions | Range of condition medians |
| --- | --- | ---: | ---: |
| 16 B | Default | −0.13% | −4.60% to +0.50% |
| 8 KiB | 2 MiB | −0.14% | −3.60% to +0.42% |

The largest reductions at both sizes occurred in the single-threaded main arena with 25 allocations per batch.

### Mixed request sizes

`bench-malloc-thread` varies request sizes and measures time per iteration. Each cell summarizes four pairs.

| Threads | Default limit | 2 MiB limit |
| ---: | ---: | ---: |
| 1 | −0.48% | −0.04% |
| 4 | −1.45% | −0.96% |

### How to read the measurements

For each pair we calculated `100 × (patched ticks / stock ticks − 1)`, then took the median of those percentages. All observations were retained. The batch summary gives equal weight to each condition median. Small differences may vary with CPU frequency, scheduling and code layout.

<details>
<summary>Host, build, run order and CSV fields</summary>

- **Host.** Intel Core i5-13600K, Linux 7.0.0-48-generic x86-64, powersave governor. GCC 15.2.0 and GNU ld 2.46. Both libraries used the [configuration below](#build-and-test-locally).
- **Libraries.** We rebuilt the allocator object and relinked each library from the same configured tree. The three unmodified glibc 2.44 drivers used the same loader and separate library paths. The patched allocator source matched the source produced by the published diff byte for byte.
- **Pairing.** Stock and patched libraries participated in a rotation with two other allocator configurations. Each ran once on each of CPUs 2, 4, 6 and 8, on separate physical cores. Single-CPU runs were paired by core and round. Four-thread runs used all four cores serially in four balanced blocks and were paired by block.
- **Repeats.** After inspecting the initial results, we repeated the default 1 KiB test and the raised-limit 2 and 8 KiB tests in reverse size and scheduling order. Their medians pool all eight pairs. Other conditions use four pairs.
- **CSV fields.** The driver argument is bytes for fixed-size and batch requests, or a thread count for mixed requests. Numeric cache limits are in bytes. The tcache metrics `simple` and `optimized` denote one and four slots. Batch metric names identify the arena, threading mode and allocation count. Timing values are driver ticks. Quartiles use inclusive interpolation. Each row of the paired CSV covers one metric, so a driver invocation can contribute to several rows.

</details>

## Test results

A fresh build from the published patch passed the glibc allocator checks. Running `make subdirs=malloc check` reported **319 passes, 42 unsupported tests and zero failures**. The [malloc-only summary](results/malloc-check.sum) lists 312 passes and all 42 unsupported tests. The other seven passes came from top-level checks. All unsupported cases were huge-page tests with the `malloc-hugetlb2` setting.

The [local test runner](tests/run.sh) passed **all 30 cases** on the patched build.

| Coverage | Cases | Checks |
| --- | ---: | --- |
| [Cache lifecycle](tests/lifecycle.c) | 18 | Cache configurations including disabled caching, thread exit, fork and alignment |
| [All large bins](tests/sorted.c) | 12 | Sorted insertion, equal-size reuse and a lookup miss |

## Build and test locally

To reproduce the tests on x86-64 Linux, install the glibc build prerequisites, including GCC, GNU Make, GNU Awk and Bison. Place a fresh GNU libc 2.44 release archive named `glibc-2.44.tar.xz` in the repository root and run each step from there. The tests use the local loader and require no system installation.

### 1. Verify the archive and apply the patch

```sh
echo '37f600f2bef3c5e8300147059568b2a2e40a7ad6ccc65ce942556d49429cc667  glibc-2.44.tar.xz' | sha256sum --check
tar -xf glibc-2.44.tar.xz
patch --batch --fuzz=0 -p1 -d glibc-2.44 < glibc-2.44-tcache-self-sentinels.patch
```

### 2. Build glibc in a separate directory

```sh
mkdir build
(cd build && ../glibc-2.44/configure --prefix=/usr --disable-werror CFLAGS="-O2 -g -U_FORTIFY_SOURCE")
make -C build -j16
```

### 3. Run the glibc and local tests

```sh
TIMEOUTFACTOR=4 make -C build -j6 subdirs=malloc check
bash tests/run.sh build
```
