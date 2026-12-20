# Tcache self-sentinels for glibc 2.44

**putonly** is an experimental patch for 64-bit GNU libc 2.44. It changes only `malloc/malloc.c`, giving each of the 76 tcache bins its own end marker and masking links between entries with a per-thread value.

[Download the patch](glibc-2.44-putonly.patch) · [Threat model](#threat-model) · [Safe-Linking limits](#limits-of-stock-safe-linking) · [Design and limits](#design-and-limits) · [Performance](#performance) · [Test results](#test-results) · [Build and test locally](#build-and-test-locally)

On the tested x86-64 host, the four-slot tcache loop took **4.25–5.54% more time** than stock for 64 B, 512 B and 1 KiB requests at the default cache limit. Raising the limit to 2 MiB enabled two larger requests. Compared with stock at that limit, putonly took **4.21% less time at 2 KiB** and **5.31% less at 8 KiB**.

> **Security scope**
>
> The tests cover allocator behavior and timing. They do not establish resistance to address disclosure or link tampering.

## Threat model

ASLR initially hides absolute heap addresses. The goal is to limit what tcache links reveal about those addresses, even when the attacker knows relative distances between chunks.

| Scope | Assumption |
| --- | --- |
| Allocation control | The attacker chooses allocation sizes and the order of `malloc` and `free` calls, and can predict chunk order in each free list. |
| Multiple chunks | A use-after-free (UAF) bug lets the attacker read and write freed payloads in the same bin or across bins. **Each chunk is accessible through the UAF only while it is in tcache.** |
| Payload boundaries | Access starts at the `next` field and stops immediately before the next physical chunk's `mchunk_prev_size` field. Both header words are excluded, even if a live allocation's usable size would include the first word. |
| Excluded memory | The attacker has no direct access to chunk headers, tcache control structures, arena state, the process memory map or arbitrary addresses. |

## Limits of stock Safe-Linking

In stock glibc 2.44, Safe-Linking combines pointer masking with alignment checks to reduce the risk of pointer hijacking. The `PROTECT_PTR` macro in `malloc/malloc.c` derives the mask from the address of the `next` field by discarding its lowest 12 bits.

- **Terminal links expose the mask.** When the successor is `NULL`, the stored word is the position mask itself. This reveals the containing 4 KiB region without any knowledge of chunk spacing. The mask alone does not identify the exact position within that region.
- **Multiple links share a mask.** The mask changes only at aligned 4 KiB boundaries. On systems with 4 KiB pages, every `next` field on the same page uses the same mask. The granularity stays at 4 KiB even on systems with larger pages.
- **Known offsets constrain nonterminal links.** When the distance between two linked chunks is known, the mask and successor address both depend on the first chunk's address. If that absolute address is already known, the signed offset alone determines the successor's address in **O(1)** time.

Under the threat model above, the first chunk's absolute address is initially unknown. Given a stored link and a known offset, narrowing the set of possible addresses is **partial disclosure**. Only a single remaining candidate establishes **unique recovery**.

## Design and limits

### How links are stored

- **Terminal links** encode the bin's own head slot as a sentinel in place of a null successor. An empty bin points to that same slot.
- **Nonterminal links** use a thread-specific mask independent of the link position. The design does not bind a stored link to its location or authenticate it. Reuse of the mask within a thread is an integrity limitation.

Initialization derives a 52-bit mask with SipHash-2-4 and stores a copy in thread-local storage (TLS) for head insertion. Both copies are cleared after the cache drains. Compared with stock, the measured build adds 8 bytes of TLS and 1,088 bytes of executable code in `.text`.

### Large-bin insertion

The name **putonly** refers to the insertion optimization. Lookup still follows the existing sorted list.

- If the bin is empty or the new chunk is no larger than the head, insertion goes directly to the head.
- Otherwise, insertion walks the list to find the correct position.
- Equal-size chunks retain last-in, first-out ordering.

An empty GNU assembly constraint keeps the head address in a register on the tested compiler.

## Performance

The tables show the **median change in time** against stock glibc 2.44. **Negative values mean less time.** The 2 MiB setting uses `glibc.malloc.tcache_max=2097152`.

[Download all 26 results (CSV)](results/benchmarks.csv) for median ticks per build, paired quartiles, minimum and maximum changes, and counts of faster pairs.

### Fixed-size requests · `bench-malloc-tcache`

| Request | Cache limit | One slot | Four slots |
| --- | --- | ---: | ---: |
| 64 B | Default | −1.04% | +4.55% |
| 512 B | Default | −1.18% | +4.25% |
| 1 KiB | Default | −1.17% | +5.54% |
| 2 KiB | 2 MiB | −7.64% | −4.21% |
| 8 KiB | 2 MiB | −7.24% | −5.31% |

At 2 KiB and 8 KiB, putonly was faster in all eight pairs for each loop. These fixed-size requests tell us little about the cost of traversing a list of different sizes.

### Batch allocations · `bench-malloc-simple`

Each allocation requested 16 B with default tunables. Median changes ranged from −2.64% to +0.27% across the three arena modes.

| Allocations per batch | Main arena (single-threaded) | Main arena (multithreaded) | Thread arena |
| ---: | ---: | ---: | ---: |
| 25 | −2.64% | −0.19% | −0.21% |
| 100 | −0.35% | −0.70% | −0.22% |
| 400 | +0.27% | −0.06% | −0.11% |
| 1,600 | −0.19% | +0.22% | −0.23% |

### Time per iteration · `bench-malloc-thread`

| Threads | Default limit | 2 MiB limit |
| ---: | ---: | ---: |
| 1 | −1.81% | −1.74% |
| 4 | −2.34% | −1.50% |

### Measurement conditions

The three unmodified glibc 2.44 drivers ran on one host. For each matched pair, we calculated `100 × (putonly time / stock time − 1)` and then took the median across pairs.

CPU frequency and background activity varied. The 512 B four-slot results ranged from −4.02% to +93.76% across pairs. We kept every observation. Small differences may not reproduce on other systems.

<details>
<summary>Host, build settings and run order</summary>

- **Host** — Intel Core i5-13600K, Linux 7.0.0-48-generic x86-64, powersave governor.
- **Toolchain** — GCC 15.2.0 and GNU ld 2.46. Both builds used the [configuration below](#build-and-test-locally) and their own loader and libc.
- **Tcache, batch and one-thread runs** — Two rounds on CPUs 10, 4, 6 and 8 yielded eight pairs per setting. We matched stock and putonly runs from a four-build rotation by CPU, round and arguments.
- **Four-thread runs** — Stock and putonly ran serially on CPUs 2, 4, 6 and 8 in six matched blocks per setting. Each build ran first three times.

</details>

## Test results

The glibc check reported **319 passes, 42 unsupported tests and zero failures**. The [malloc-only summary](results/malloc-check.sum) lists 312 passes and all 42 unsupported tests. The other seven passes came from top-level checks.

The [local test runner](tests/run.sh) passed **all 30 cases** on the patched build.

| Coverage | Cases | Checks |
| --- | ---: | --- |
| [Cache lifecycle](tests/lifecycle.c) | 18 | Cache configurations including disabled caching, thread exit, fork and alignment |
| [All large bins](tests/sorted.c) | 12 | Sorted insertion, equal-size reuse and a lookup miss |

## Build and test locally

The patch requires 64-bit pointers. Place a fresh GNU libc 2.44 release archive named `glibc-2.44.tar.xz` in the repository root and run each step from there. The tests use the local loader and require no system installation.

### 1. Verify the archive and apply the patch

```sh
echo '37f600f2bef3c5e8300147059568b2a2e40a7ad6ccc65ce942556d49429cc667  glibc-2.44.tar.xz' | sha256sum --check
tar -xf glibc-2.44.tar.xz
patch --batch --fuzz=0 -p1 -d glibc-2.44 < glibc-2.44-putonly.patch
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
