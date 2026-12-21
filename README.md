# SipHash masks and self-sentinels for glibc 2.44 tcache

This [experimental patch](glibc-2.44-tcache-cached-tid.patch) changes how glibc encodes a freed chunk's next pointer and marks the end of a tcache list. On Linux, cache initialization uses the **cached thread ID and a 32-bit counter**. It needs no new random, clock or thread-ID system call after the allocator has obtained its process key.

**The final link no longer directly identifies the freed chunk's 4 KiB region.** All links in a cache share a mask, so the encoding loses Safe-Linking's distinction between storage regions. The patch does not authenticate links.

On one x86-64 host, the default four-slot loop took **3.48% longer than stock** across 18 paired measurements. A separate serial check measured **3.34%** overhead. The median time change relative to the previous cached-TID patch was **−2.64%**.

[Design](#design) · [Threat model](#threat-model) · [Address disclosure and limits](#address-disclosure-and-limits) · [Performance](#performance) · [Test results](#test-results) · [Build and test](#build-and-test-locally)

## Design

A thread cache holds 64 small bins and 12 large bins. Each bin has a head slot. Each cached chunk has a `next` field in its payload.

| Property | Stock glibc 2.44 | Patched glibc 2.44 |
| --- | --- | --- |
| Empty bin | The head contains `NULL`. | The head points to its own slot. |
| Last entry | The decoded link is `NULL`. | The decoded link points to the bin's head slot, its sentinel. |
| Mask | The address of each link field shifted right by 12. | A nonzero pointer-width value derived once per cache with SipHash-2-4. |

### Key and mask lifetime

1. At **allocator startup**, request a 128-bit SipHash key separate from `tcache_key`, the double-free marker stored in freed chunks. Each extra `getrandom` call matches the marker's length and `GRND_NONBLOCK` flag. This adds two 8-byte calls on x86-64 or four 4-byte calls on i686.
2. At **cache creation**, hash one 64-bit word. The low 32 bits come from a process-wide relaxed atomic counter. The upper 32 bits come from the platform context below. Convert the result to `uintptr_t` and advance the counter again if the result is zero. The counter and cached ID need no secrecy.
3. **Cache the result** in the tcache structure and keep a thread-local copy for head insertion. Cache hits reuse the saved mask. Teardown clears both copies after draining the lists.

The common code in `malloc/malloc.c` gets its platform context from the existing `malloc-machine.h` headers. No cache address or TLS address enters the message.

| Header under `sysdeps/` | Upper 32 bits | Behavior |
| --- | --- | --- |
| `nptl/malloc-machine.h` | Cached kernel thread ID | A relaxed load reads the thread descriptor's `tid` field. |
| `mach/hurd/malloc-machine.h` | Cached process ID | Internal `__getpid()` reads the PID that the Hurd fork path refreshes. Threads share this PID. |
| `generic/malloc-machine.h` | Zero | The sequence alone distinguishes successive attempts until wrap. |

### Cache operations

The allocator keeps the head-slot address in a register for the sentinel comparison and head update. The shared `tcache_bin_head` helper uses an empty GNU assembly constraint. On this GCC 15 x86-64 build the small-bin hit in `malloc` took 31 instructions through the first return, down from 32 in the previous patch. The generated `free` instructions were unchanged.

When splicing a list, the allocator can copy an encoded link directly between entries because both use the same mask. Head slots hold plain pointers. Initialization sets every count, head and mask explicitly, so it skips a separate zeroing pass over the cache.

The patch also changes sorted large-bin insertion and lookup. It checks the head first, preserves exact-size lookup and moves large-request handling into a separate function.

### Why derive masks in user space?

An application can install a seccomp filter after allocator startup, before a worker first uses tcache. The worker can derive its mask without calling `getrandom`, `gettid` or `clock_gettime`. The existing double-free marker still has a clock-based fallback at startup.

**A short or failed SipHash key read disables tcache for the lifetime of that libc instance.** This includes transient `EAGAIN` and a filter returning `EPERM`. Allocation continues through the arenas without retrying the read. A filter that kills the process at startup leaves no opportunity to handle an error. Splitting the reads only helps when a filter allows the smaller request and rejects a 16-byte one. The glibc 2.44 Linux loader already requests 16 bytes when it tries to refresh `AT_RANDOM`.

## Threat model

Address space layout randomization initially hides absolute addresses. An attacker can choose allocation sizes and the order of `malloc` and `free` calls, predict free-list order and know relative distances between chunks.

- A use-after-free bug permits reads and writes to multiple freed payloads, **each only while that chunk is in tcache**.
- Access begins at the link field and ends immediately before the next physical chunk's `mchunk_prev_size` field. Both words of the next header are excluded, even when a live allocation's usable size extends into the first word.
- The attacker has no direct access to chunk headers, cache control structures, arena state, the process memory map or arbitrary addresses.

## Address disclosure and limits

Let `A` be the address of the current `next` field, `E` its stored word and `M` the cached mask.

### Terminal links

With a `NULL` successor, stock Safe-Linking stores `E = A >> 12`. This identifies the link's 4 KiB region without any knowledge of chunk spacing. With a sentinel at address `S`, the patch stores `E = M XOR S`. This avoids storing the mask itself in the final link.

### Nonterminal links

For a successor at signed offset `Δ`, stock stores `E = (A >> 12) XOR (A + Δ)`. Both operands depend on the same unknown address, even across 4 KiB regions. Narrowing the candidate set is partial disclosure. Only a single remaining candidate establishes unique recovery of both addresses. The patch stores `E = M XOR (A + Δ)`. The offset alone no longer gives the stock equation in `A`.

### Remaining limits

A copied link retains its decoded value across regions in the same cache. Multiple observations can retain information about address relationships. A fork copies the key, sequence and calling thread's live cache. IDs can repeat, the counter can wrap and distinct messages may yield the same pointer-width result. The tests below do not quantify residual address disclosure or establish a general defense against tcache poisoning.

## Performance

[156 comparison summaries](results/benchmarks.csv) · [856 paired measurements](results/paired-times.csv)

We measured three builds of glibc 2.44 on one Intel Core i5-13600K. **Stock** is the unmodified release. The **previous patch** is [commit `c753f5d`](https://github.com/yjkwon0026/glibc-tcache-siphash-self-sentinels/tree/c753f5d64ea3f85a6fbae66c1469857f304bf712), which already uses the counter and cached TID. **Patched** is the version in this repository. We ran the previous patch again alongside the current build.

Each percentage is the median of paired changes in time, calculated as `100 × (variant ticks / reference ticks − 1)`. Positive values mean slower execution. Each comparison uses its own reference. We retained all observations, including outliers.

### Fixed-size requests

`bench-malloc-tcache` uses one or four pointer slots in its allocation loop. The default cache capacity stayed at 16 entries per bin. Each row covers six matched groups, one per physical performance core. The first two timing columns show the cost of the full patch. The last column measures the optimization directly.

| Request | Cache limit | One slot vs stock | Four slots vs stock | Four slots vs previous patch |
| --- | --- | ---: | ---: | ---: |
| 64 B | Default | −1.48% | +3.97% | −1.67% |
| 512 B | Default | −1.99% | +2.74% | −4.56% |
| 1 KiB | Default | +1.30% | +6.76% | −0.63% |
| 1 KiB | 2 MiB | −2.06% | +5.64% | −1.12% |
| 2 KiB | 2 MiB | −8.10% | −12.39% | −0.01% |
| 8 KiB | 2 MiB | −8.58% | −11.94% | −0.04% |

Across the 18 default four-slot groups, the current patch was faster than the previous patch in **15 of 18** and slower than stock in **17 of 18**. The pooled median overhead against stock was **+3.48%** for the current patch and **+7.43%** for the previous patch. The direct median change between patches was **−2.64%**. The 2 KiB and 8 KiB gains over stock were already present in the previous patch. Both sizes exceed the default cache limit.

**Serial check.** We repeated the three default sizes on CPU 2, twice per size. The current patch took **3.34% longer than stock** and **2.83% less time than the previous patch** across these six groups. The current patch was faster than the previous patch in all six. The main and serial results are separate.

Some pairs varied widely. At 64 B in the main run, the current patch took 79.48% longer than the previous patch in one four-slot comparison. In the serial run, an unusually slow previous-patch measurement at 512 B gave a change of −43.85%. The other five serial comparisons ranged from −3.19% to −1.56%.

### Batch allocations and mixed sizes

Both drivers below compare **the current patch with the previous patch** at the default cache limit. These measurements quantify the effect of the optimization. They provide no direct estimate of overhead against stock.

`bench-malloc-simple` covered eight request sizes from 8 B through 1 KiB, four batch sizes and three arena settings. Across these 96 conditions the median of the condition medians was **−0.06%**, with a range of −2.13% to +2.51%.

`bench-malloc-thread` varies request sizes. Each main setting ran in four paired blocks. The 32-thread case shared 20 logical CPUs.

| Threads | Median vs previous patch | Range of paired changes | Faster pairs |
| ---: | ---: | ---: | ---: |
| 1 | −3.44% | −3.76% to +3.58% | 3/4 |
| 4 | −2.03% | −2.38% to −0.72% | 4/4 |
| 8 | −1.03% | −1.50% to +0.36% | 3/4 |
| 16 | −0.06% | −3.73% to +4.79% | 2/4 |
| 32 | +1.30% | −1.21% to +6.04% | 2/4 |

A separate follow-up at 32 threads gave **+1.00%** across eight pairs, ranging from −2.89% to +7.14%. Each version was faster in four pairs.

<details>
<summary>Environment, schedules and CSV fields</summary>

- Linux 7.0.0-48-generic x86-64, powersave governor, variable frequency, GCC 15.2.0 and GNU ld 2.46. All builds used the same loader, libm and three unmodified [glibc 2.44 benchmark drivers](https://sourceware.org/git/?p=glibc.git;a=tree;f=benchtests;hb=glibc-2.44).
- The `main` schedule used 244 launches. For fixed sizes and batches, six processes ran concurrently on logical CPUs 0, 2, 4, 6, 8 and 10. The fixed-size tests used all six orders of the three builds per setting. The batch comparison balanced the two orders across cores.
- The thread driver ran alone. Each version started first in half the blocks. The 1, 4, 8, 16 and 32 worker cases used CPUs 2, 2/4/6/8, 0/2/4/6/8/10/12/13, 0–15 and 0–19 respectively.
- The `serial` schedule used 18 launches on CPU 2 in two opposite orders per size. The current patch ran second in each group. The `repeat` schedule used 16 launches for the 32-thread follow-up.
- The CSV files label the builds `stock`, `c753f5d` and `patched`. Arguments are byte counts or thread counts. Numeric cache limits are bytes. For the tcache driver, `simple` and `optimized` name the one-slot and four-slot loops. Blocks and launch positions start at one. A launch can contribute several metrics and comparisons.
- This shared host and the small samples limit precision. The timings include compiler and code placement effects. They do not isolate mask derivation, first-cache setup or the cost of disabling tcache after a failed key read.

</details>

## Test results

The [x86-64 glibc check summary](results/malloc-check.sum) records **319 passes, 42 unsupported tests and zero failures**. This includes seven top-level passes and 312 malloc passes. All unsupported cases used the huge-page setting `malloc-hugetlb2`.

| Target | Verification |
| --- | --- |
| Linux x86-64 and i686 | 30 local cases passed per ABI on the host. |
| Linux AArch64, PowerPC64LE, RISC-V 64 and s390x | 30 cases passed per ABI under QEMU. |
| Linux ARMv7 hard float | Stock and patched libraries each passed 41 cases under QEMU with valid ARMv7 cache limits. |
| Linux x32 | Library linked. The host kernel and QEMU rejected the loader. |
| GNU Hurd x86-64 | Static and shared allocator objects compiled with a warning about the predefined `__GLIBC__` macro. Full linking and runtime behavior remain unverified. |

The [local tests](tests/run.sh) cover [cache settings, alignment, thread exit and fork](tests/lifecycle.c) and [sorted insertion, equal-size reuse and lookup misses](tests/sorted.c). ARMv7 uses 12 adjusted size ranges and 11 additional in-range checks alongside 18 lifecycle cases.

On x86-64 and i686 we simulated `EAGAIN`, `EPERM` and a one-byte return at each SipHash key read in turn. All 18 cases left caching disabled according to `mallinfo2()`. These simulations do not measure early-boot performance.

On x86-64 the [seccomp test](tests/seccomp.c) blocks the `getrandom`, `gettid` and `clock_gettime` system calls together after startup. Each direct-call control child received `SIGSYS`. Eight workers used tcache under the filter. A second run checked eight workers with caching disabled. The filter cannot observe vDSO calls.

## Build and test locally

Start in the repository root on x86-64 Linux with GCC 15, GNU Make, GNU Awk, Bison and the other glibc build prerequisites. Place the GNU libc 2.44 source archive here as `glibc-2.44.tar.xz`. The commands use a local loader without installing glibc.

```sh
set -e
echo '37f600f2bef3c5e8300147059568b2a2e40a7ad6ccc65ce942556d49429cc667  glibc-2.44.tar.xz' | sha256sum --check
echo 'fd762e90080a87e8c1db834b54db8bde9c15e12d14ee06068cc419a253727f23  glibc-2.44-tcache-cached-tid.patch' | sha256sum --check
tar -xf glibc-2.44.tar.xz
patch --batch --fuzz=0 -p1 -d glibc-2.44 < glibc-2.44-tcache-cached-tid.patch
mkdir build
(cd build && ../glibc-2.44/configure --prefix=/usr --disable-werror CC=gcc-15 CFLAGS="-O2 -g -U_FORTIFY_SOURCE")
make -C build -j8
TIMEOUTFACTOR=4 make -C build -j6 subdirs=malloc check
bash tests/run.sh build
```

The optional Linux x86-64 seccomp test runs in a separate process and requires permission to install a process-local filter.

```sh
ulimit -c 0
gcc-15 -O2 -std=c11 -fno-builtin -Wall -Wextra -Werror -pthread tests/seccomp.c -o build/seccomp
env -i build/elf/ld.so --inhibit-cache --library-path build build/seccomp cached
env -i GLIBC_TUNABLES=glibc.malloc.tcache_count=0 build/elf/ld.so --inhibit-cache --library-path build build/seccomp disabled
```

Run the three drivers with their default Makefile arguments using the following command. The tables above also cover the additional arguments, CPU sets and cache limits listed in the paired CSV.

```sh
make -C build bench BENCHSET="malloc-tcache malloc-simple malloc-thread"
```
