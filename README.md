# SipHash masks and self-sentinels for glibc 2.44 tcache

This [experimental patch](glibc-2.44-tcache-cached-tid.patch) changes how glibc encodes a freed chunk's next pointer and marks the end of a tcache list. On Linux, cache initialization uses the **cached thread ID and a 32-bit counter**. It needs no new random, clock or thread-ID system call after the allocator has obtained its process key.

**The final link no longer directly identifies the freed chunk's 4 KiB region.** All links in a cache share a mask, so the encoding loses Safe-Linking's distinction between storage regions. The patch does not authenticate links.

On one x86-64 host, the default four-slot loop took **7.29% to 9.32% longer** than stock. With the cache limit raised to 2 MiB, the same loop took **9.43% less time at 2 KiB** and **12.48% less at 8 KiB**. These results cover the full patch, including large-bin changes.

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
2. At **cache creation**, hash one 64-bit word. The low 32 bits come from a process-wide relaxed atomic counter. The upper 32 bits come from the platform context below. Convert the result to `uintptr_t` and advance the counter again if the result is zero. Only the process key needs to be secret.
3. **Cache the result** in the tcache structure and keep a thread-local copy for head insertion. Cache hits reuse the saved mask. Teardown clears both copies after draining the lists.

The common code in `malloc/malloc.c` gets its platform context from the existing `malloc-machine.h` headers. No cache address or TLS address enters the message.

| Header under `sysdeps/` | Upper 32 bits | Behavior |
| --- | --- | --- |
| `nptl/malloc-machine.h` | Cached kernel thread ID | A relaxed load reads the thread descriptor's `tid` field. |
| `mach/hurd/malloc-machine.h` | Cached process ID | Internal `__getpid()` reads the PID that the Hurd fork path refreshes. Threads share this PID. |
| `generic/malloc-machine.h` | Zero | The sequence alone distinguishes successive attempts until wrap. |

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

[137 condition summaries](results/benchmarks.csv) · [548 paired metric observations](results/paired-times.csv)

Each condition has four matched pairs. For each pair we computed `100 × (patched ticks / stock ticks − 1)`. Tables show the median of those four changes. **Positive values mean slower execution.** All runs are included.

### Fixed-size requests

`bench-malloc-tcache` alternates allocation and release using one or four pointer slots. The number of slots describes the loop. The default capacity stayed at 16 entries per bin.

| Request | Cache limit | One slot | Four slots |
| --- | --- | ---: | ---: |
| 64 B | Default | −0.58% | +9.32% |
| 512 B | Default | −2.19% | +7.29% |
| 1 KiB | Default | −1.62% | +8.97% |
| 1 KiB | 2 MiB | −1.55% | +8.65% |
| 2 KiB | 2 MiB | −5.44% | −9.43% |
| 8 KiB | 2 MiB | −5.17% | −12.48% |

All 12 default four-slot pairs were slower. The one-slot results were more variable. For example, at 1 KiB with the raised limit, one pair changed by −26.94% and the median was −1.55%. We retained that pair. At 2 and 8 KiB, both loops were faster in every pair with `glibc.malloc.tcache_max=2097152`. Both sizes exceed the default cache limit.

### Batch allocations

`bench-malloc-simple` allocates and frees batches of 25, 100, 400 and 1,600 objects in the main arena before and after creating a thread, and in a worker's arena. The cache limit stayed at its default. Each row summarizes the 12 condition medians for one size.

| Request | Median across conditions | Range across conditions |
| --- | ---: | ---: |
| 8 B | +0.16% | −4.17% to +2.61% |
| 16 B | +0.00% | −1.86% to +0.72% |
| 32 B | −0.07% | −5.21% to +2.46% |
| 64 B | +0.10% | −3.37% to +1.24% |
| 128 B | −0.15% | −1.54% to +1.41% |
| 256 B | −0.34% | −4.63% to +2.93% |
| 512 B | +0.07% | −1.86% to +1.58% |
| 1 KiB | −0.28% | −2.09% to +3.63% |
| 2 KiB | −0.03% | −1.58% to +1.76% |
| 4 KiB | −0.27% | −1.69% to +4.53% |

### Mixed request sizes

`bench-malloc-thread` varies request sizes at the default cache limit. The range shows the smallest and largest of the four paired changes at each thread count.

| Threads | Median change | Range of paired changes |
| ---: | ---: | ---: |
| 1 | +1.06% | +0.62% to +3.68% |
| 4 | +0.63% | −0.33% to +1.81% |
| 8 | +0.52% | −0.52% to +4.39% |
| 16 | +0.57% | −3.07% to +3.06% |
| 32 | −0.26% | −4.41% to +3.26% |

Every configuration above one thread had both faster and slower runs. The 32-thread configuration shared 20 logical CPUs.

<details>
<summary>Build, launch order and CSV fields</summary>

- Intel Core i5-13600K, Linux 7.0.0-48-generic x86-64, powersave governor, variable frequency, GCC 15.2.0 and GNU ld 2.46.
- Both glibc 2.44 libraries ran with the same loader, libm and three unmodified [glibc benchmark drivers](https://sourceware.org/git/?p=glibc.git;a=tree;f=benchtests;hb=glibc-2.44). Rebuilding the stock allocator against the candidate build's other objects produced identical stock `.text` and `.rodata` sections.
- We ran 168 processes serially, 84 per build. Each setting had four pairs. We alternated which build ran first, giving each build two first runs. A single process can report multiple metrics.
- Single-CPU cases used CPU 2. The 4, 8, 16 and 32 worker configurations used CPUs 2/4/6/8, 0/2/4/6/8/10/12/13, 0–15 and 0–19 respectively.
- Arguments are byte counts or thread counts. Numeric cache limits are bytes. For tcache, `simple` and `optimized` mean one and four slots. Each paired row records the CPU set, block, launch positions, driver ticks and percentage change. Quartiles use inclusive interpolation.
- These results measure the entire patch on one shared host. Some checks ran on CPU 18 during single-CPU measurements. They do not isolate mask derivation, first-cache setup or the cost of disabling tcache after a failed key read. Four pairs give limited precision.

</details>

## Test results

The [x86-64 glibc check summary](results/malloc-check.sum) records **319 passes, 42 unsupported tests and zero failures**. This includes seven top-level passes and 312 malloc passes. All unsupported cases used the huge-page setting `malloc-hugetlb2`.

| Target | Verification |
| --- | --- |
| Linux x86-64 and i686 | 30 local cases passed per ABI on the host. |
| Linux AArch64, PowerPC64LE, RISC-V 64 and s390x | 30 cases passed per ABI under QEMU. |
| Linux ARMv7 hard float | Stock and patched libraries each passed 41 cases under QEMU with valid ARMv7 cache limits. |
| Linux x32 | Library linked. The host kernel and QEMU rejected the loader. |
| GNU Hurd x86-64 | Static and shared allocator objects compiled. Full linking and runtime behavior remain unverified. |

The [local tests](tests/run.sh) cover [cache settings, alignment, thread exit and fork](tests/lifecycle.c) and [sorted insertion, equal-size reuse and lookup misses](tests/sorted.c). ARMv7 uses 12 adjusted size ranges and 11 additional in-range checks alongside 18 lifecycle cases.

On x86-64 and i686 we simulated `EAGAIN`, `EPERM` and a one-byte return at each SipHash key read in turn. All 18 cases left caching disabled according to `mallinfo2()`. These simulations do not measure early-boot performance.

On x86-64 the [seccomp test](tests/seccomp.c) blocks the `getrandom`, `gettid` and `clock_gettime` system calls together after startup. Each direct-call control child received `SIGSYS`. Eight workers used tcache under the filter. A second run checked eight workers with caching disabled. The filter cannot observe vDSO calls.

## Build and test locally

Start in the repository root on x86-64 Linux with GCC 15, GNU Make, GNU Awk, Bison and the other glibc build prerequisites. Place the GNU libc 2.44 source archive here as `glibc-2.44.tar.xz`. The commands use a local loader without installing glibc.

```sh
set -e
echo '37f600f2bef3c5e8300147059568b2a2e40a7ad6ccc65ce942556d49429cc667  glibc-2.44.tar.xz' | sha256sum --check
echo '10599ce2764553e93ae1f48d31237288b7f52abc41f37792b1597e91c1167fc6  glibc-2.44-tcache-cached-tid.patch' | sha256sum --check
tar -xf glibc-2.44.tar.xz
patch --batch --fuzz=0 -p1 -d glibc-2.44 < glibc-2.44-tcache-cached-tid.patch
mkdir build
(cd build && ../glibc-2.44/configure --prefix=/usr --disable-werror CC=gcc-15 CFLAGS="-O2 -g -U_FORTIFY_SOURCE")
make -C build -j16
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
