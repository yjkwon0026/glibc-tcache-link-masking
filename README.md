# Hardened Tcache Safe-Linking for glibc 2.44

This [research patch](glibc-2.44-tcache-self-sentinel-cached-mask.patch) for 64-bit **glibc 2.44** uses a self-referential sentinel in each of the 76 tcache bins and a per-thread 52-bit mask derived with SipHash-2-4. In the [recorded tests](#security-properties-and-limits), a single terminal link no longer exposed the position mask directly, and a single non-terminal link with a known offset no longer identified a unique address. The trade-off is weaker protection against link replay across 4 KiB regions within a thread.

- **Target**: GNU libc 2.44 (`glibc-2.44.tar.xz`, SHA-256 `37f600f2bef3c5e8300147059568b2a2e40a7ad6ccc65ce942556d49429cc667`), modifying only `malloc/malloc.c` in portable C (no inline assembly).
- **Performance**: **-0.13% overall median**, **+1.92% max** across 48 standalone 2-variant matched benchmark conditions vs stock glibc 2.44 (31 blocks × 2 rounds on Intel Core i5-13600K P-cores; **48/48 conditions ≤ 2.0%**; ~0% on single-chunk baselines `one`/`resident`).
- **Validation**: **319 PASS, 0 FAIL** (`42 UNSUPPORTED` hugepage-2 host tests) on upstream glibc 2.44 `subdirs=malloc check`, plus custom functional, large-tcache, tunable, seccomp sandbox, and threat-model security tests.

[Threat model](#threat-model) · [How it works](#how-it-works) · [Security properties and limits](#security-properties-and-limits) · [Performance](#performance) · [Validation](#validation) · [Apply and reproduce](#apply-and-reproduce)

---

## Threat model

Assume an application contains a use-after-free (UAF) vulnerability under the following conditions:

- The attacker chooses allocation sizes and the order of `malloc` and `free` calls, predicts chunk order in each free list, and may know signed relative distances (`Δ`) between chunks. The model does not assume control over exact chunk placement or guarantee any particular offset.
- The UAF allows reads and writes to the payloads of multiple freed chunks **only while each chunk resides in tcache**.
- Access begins at the link field (`e->next`) and ends immediately before the next physical chunk's `mchunk_prev_size` field; chunk headers, `tcache_perthread_struct`, arena state, process memory maps, and arbitrary addresses are not directly accessible.

### Why stock glibc 2.44 Safe-Linking leaks addresses

In stock glibc 2.44 (where fastbins have been removed and Safe-Linking applies only to tcache), let `A` be the address of an entry's `next` field and `B` its successor pointer. Stock `PROTECT_PTR` stores:

```text
E = (A >> 12) XOR B
```

1. **Terminal links (`B = NULL`).** The stored word directly exposes `A >> 12`, the index of the 4 KiB region containing the link field. This requires no knowledge of relative distances.
2. **Non-terminal links (`B = A + Δ`).** When the signed offset is known, the observation constrains the possible addresses. The stock N1 tests identified one correct address pair in each measured case. A smaller set of possible addresses still constitutes partial disclosure if several candidates remain.
3. **Choice of mask.** A self-sentinel replaces the terminal `NULL` with the address of the bin head. Keeping the stock mask would still tie the encoding to the link field's address. The patch changes both the sentinel and the mask source.

---

## How it works

The [patch](glibc-2.44-tcache-self-sentinel-cached-mask.patch) combines two minimal changes inside `malloc/malloc.c` without modifying `tcache_put_n`, `tcache_get_n`, `tcache_put`, or `tcache_get`:

1. **Self-referential empty sentinel across all 76 tcache bins (`0..75`, small and large)**:
   - In `tcache_init()`, all bin heads `tcache->entries[0..75]` are initialized to `(tcache_entry *) &tcache->entries[i]` instead of `NULL`.
   - Static `__tcache_dummy.{inactive,disabled}.entries[0..75]` are initialized identically (checked via `_Static_assert (TCACHE_MAX_BINS == 76, ...)`) so empty checks work safely before `tcache_init()` and under `glibc.malloc.tcache_count=0`.
   - Empty-bin checks in `__libc_malloc`, `__libc_calloc`, `tcache_location_large`, `tcache_get_large`, `tcache_get_align`, `tcache_double_free_verify`, and `tcache_thread_shutdown` compare uniformly against `(tcache_entry *) &tcache->entries[tc_idx]`.
2. **Per-thread 52-bit cached mask derived via SipHash-2-4 (`tcache->link_mask`)**:
   - `uintptr_t link_mask` is appended to the end of `struct tcache_perthread_struct` (`offset 0x2f8`), preserving stock offsets of `num_slots` (`0x00`) and `entries` (`0x98`) with zero padding (`sizeof` changes from `760` to `768` bytes).
   - Once during process startup in `tcache_key_initialize()`, a 128-bit secret key (`tcache_link_key[2]`) is drawn using two 8-byte nonblocking `__getrandom_nocancel_nostatus_direct(..., GRND_NONBLOCK)` calls (matching stock's 8-byte request size for strict seccomp filters, with per-word `random_bits()` fallback).
   - Once per thread in `tcache_init()`, `tcache_generate_link_mask(tcache)` derives a non-zero 52-bit mask in userspace via textbook SipHash-2-4 over four 64-bit words—`(uintptr_t) tc`, `(uintptr_t) &tcache`, a monotonic atomic sequence counter (`tcache_link_seq`, preventing mask reuse on recycled pthreads), and vDSO clock-based `random_bits()` (differentiating worker threads across pre-forked sibling children with zero syscalls).
   - `PROTECT_PTR` and `REVEAL_PTR` keep their exact names and signatures:
     ```c
     #if USE_TCACHE
     # define PROTECT_PTR(pos, ptr) \
       ((__typeof (ptr)) (((uintptr_t) (ptr)) ^ tcache->link_mask))
     # define REVEAL_PTR(ptr)  PROTECT_PTR (&ptr, ptr)
     #endif
     ```
   - For bin `i`, the sentinel address is `S = &tcache->entries[i]`. With the cached mask `M`, terminal links store `E = M XOR S` and non-terminal links store `E = M XOR B`.
   - In `tcache_thread_shutdown()`, because `tcache_set_disabled()` switches TLS `tcache` before draining `tcache_tmp`, entries are decoded using `tcache_tmp->link_mask`, and `tcache_tmp->link_mask` is explicitly cleared via `*(volatile uintptr_t *) &tcache_tmp->link_mask = 0;` before returning `tcache_tmp` to the arena.

---

## Security properties and limits

### Mitigation rationale and trade-offs

The [original Safe-Linking design](https://sourceware.org/pipermail/glibc-cvs/2020q1/069221.html) aims to prevent list tampering and assumes the attacker does not know the heap location. In the [threat model used here](#threat-model), reads of cached payloads can reduce that uncertainty. This gives the mitigation a confidentiality goal alongside the original integrity goal.

The sentinel addresses direct disclosure at the end of the list. Changing the sentinel alone would leave non-terminal links unchanged. The per-thread mask addresses the known-offset case, at the cost of removing the link encoding's dependence on its storage location.

Stock glibc distinguishes link locations at **4 KiB granularity**. Two link fields in the same aligned 4 KiB region share a position mask, even if they belong to different chunks. The patch shares a mask across the thread's entire tcache.

The distinction matters when interpreting the replay test (I1b). That test compares the locations of **two link fields**. The offset `Δ` in the non-terminal disclosure test (N1) describes the distance from **one field to its successor**. Knowing that distance does not establish how often two accessible link fields share a region in real workloads.

The single-link results show a confidentiality benefit in the tested cases. The multi-link results still show partial disclosure. These measurements establish neither zero information leakage nor an overall security ranking.

### Recorded results

The [evaluation](tests/eval_cached_mask.c) and [results](results/security_eval.log) cover x86-64 with four-level paging and a 47-bit user address space. The 36-bit region index describes that address model.

| Case | Observation | Stock glibc 2.44 | Patched glibc 2.44 |
| --- | --- | --- | --- |
| **T1: Small terminal, blind, same 4 KiB page** | Single terminal `E0`, no offset | Leaks `A0 >> 12` directly (36 bits) | No direct disclosure of the position mask |
| **T2: Small terminal, blind, +64 KiB page** | Single terminal `E1`, no offset | Leaks `A1 >> 12` directly (36 bits) | No direct disclosure of the position mask |
| **T_large: Large terminal (`64..75`), blind** | Single large terminal `E_L` (`tcache_max=2097152`) | Leaks `L0 >> 12` directly (36 bits) | No direct disclosure of the position mask or cached mask |
| **T3: Small terminal, known `Δ = S - A`** | Single terminal `E` + exact `Δ` | N/A (`S = NULL`; `A >> 12` leaked blindly in T1/T2) | No unique recovery among 4,096 sampled candidates (all compatible) |
| **N1: Non-terminal, known `Δ = B - A`** | Single non-terminal `E` + exact `Δ` | Unique recovery (`cands = 1`) | No unique recovery among 4,096 sampled candidates (all compatible) |
| **M1ab: Two-link XOR (same page vs +64 KiB)** | Actual UAF-read `E1 ^ E2` | Same-page cancels (`5/20` bits at `δ=0xb0`); cross-page does not cancel | Same-page (`5/20`) **and** cross-page (`+64 KiB`) cancel shared `M` |
| **M1c: Multi-offset carry probing (16 MiB `brk` span)** | 29 UAF-read links up to `δ = 0x1013f10` | Cross-page XOR inconsistent (`cands = 0`; note N1 already uniquely recovers all 47 bits from 1 link) | **Partial disclosure only**: recovers `12/12` page bits `[23:12]`; `23` upper bits `[46:24]` remain unconstrained (**no unique recovery**) |
| **I1a: Unmasked aligned overwrite** | 64 fresh threads injecting canonical aligned ptr | 64/64 rejected (`60 ABRT, 4 SEGV`) | **64/64 rejected** (`60 ABRT, 4 SEGV`; alignment `15/16` + non-canonical `[51:47]` `31/32` = `511/512`, plus unmapped fault) |
| **I1b: Terminal-slot replay (same vs +64 KiB page)** | Overwrite terminal slot with valid same-thread encoded link | Same-page redirects (`1`); cross-page rejected (`0`) | **Redirects on both same page (`1`) and cross-page (`1`)** within the same thread |
| **Sandbox & mask freshness** | Post-init `SYS_getrandom` kill filter (`SECCOMP_RET_KILL_PROCESS`) + thread recycling / pre-fork | Seccomp PASS | **Seccomp PASS**; `4/4` concurrent, `8/8` recycled, `4/4` pre-forked sibling worker masks distinct |

### Explicit limitations

1. **Multi-link correlation (M1).** Links in one thread share a mask across bins and regions. In the 16 MiB experiment, multiple observations disclosed 12 page-number bits. The remaining 23 upper bits were unconstrained in that test, so the observations did not identify a unique address.
2. **Cross-region replay (I1b).** Both builds allowed the tested same-region replay. Only the patched build allowed replay across 4 KiB regions within a thread. This is a loss of integrity protection for the tested terminal slot. The experiment does not quantify its impact on applications.
3. **Existing-thread `fork()` inheritance**: Consistent with glibc's existing `tcache_key`, the forked thread inherits its existing `tcache->link_mask` so inherited tcache lists remain readable until thread exit; newly created worker threads in sibling forked children derive distinct masks via `tcache_link_seq` and vDSO `random_bits()`.

---

## Performance

Measured on Linux 7.0.0-48-generic x86-64 (13th Gen Intel Core i5-13600K, P-cores `2 4 6 8`) using [benchmarks/bench244.c](benchmarks/bench244.c) and [benchmarks/measure.py](benchmarks/measure.py) in a standalone 2-variant (`stock` vs `patched`) paired-block run (`order ∈ {0, 1}` strictly balanced). Each workload is tested across **8 matched conditions** (`{1, 4}` threads × `{0, 16}` `.text` alignments × 2 rounds, 31 paired blocks per condition, seed `261220`; **48 conditions total**).

- **Overall median**: **-0.13%** wall time (**-0.12%** CPU timestamp counter) vs. stock glibc 2.44.
- **Pure tcache paths (`one`, `resident`, `burst7`, `burst16`, `mixed`)**: median **-0.72%**, worst case **+0.10%** across all 40 conditions.
- **Worst case across all 48 conditions**: **+1.92%** in `overflow` (`48 / 48` conditions ≤ `+2.0%`).

*(Negative values = faster than stock; positive values = slower than stock. On single-chunk baselines `one` and `resident`, overhead is ~0%; the `-2%` to `-5%` negative deltas on `burst7` 4T, `burst16`, and `mixed`—as well as `+1.92%` on `overflow` offset 16—include Golden Cove code-alignment and 16-byte heap-offset layout sensitivity.)*

| Workload | What it tests | Latency per pair (1T, Stock → Patched) | 1T Overhead (Med) | 4T Overhead (Med) | Worst Case (all 8) |
| --- | --- | ---: | ---: | ---: | ---: |
| `one` | Always terminal (depth 1) | 3.30 → 3.30 ns | **-0.11%** | **-0.09%** | +0.02% |
| `resident` | Never terminal (steady tcache hit) | 3.29 → 3.29 ns | **-0.01%** | **+0.00%** | +0.10% |
| `burst7` | Batch fill/drain (depth 7) | 3.05 → 3.05 ns | **-0.11%** | **-3.83%** | -0.08% |
| `burst16` | Full tcache fill/drain (depth 16) | 3.71 → 3.61 ns | **-2.74%** | **-3.13%** | -2.41% |
| `mixed` | Random depths & sizes (16–1024 B) | 4.81 → 4.66 ns | **-3.19%** | **-2.04%** | -1.17% |
| `overflow` | Exceeds tcache (depth 32, arena refill) | 9.36 → 9.46 ns | **+0.82%** | **+0.78%** | +1.92% |

Full per-condition wall-time and hardware timestamp-counter (`rdtsc`) data with 95% bootstrap confidence intervals: [full31_report.txt](results/full31_report.txt) · [full31_summary.csv](results/full31_summary.csv) · [full31_raw.csv](results/full31_raw.csv) · [environment.log](results/environment.log).

---

## Validation

- **Upstream glibc 2.44 regression suite (`TIMEOUTFACTOR=4 make subdirs=malloc check`)**: **319 PASS, 0 FAIL, 42 UNSUPPORTED** (`312` malloc tests in [results/glibc_malloc_check.sum](results/glibc_malloc_check.sum) + `7` top-level glibc checks; the 42 `UNSUPPORTED` entries are host-unsupported `-malloc-hugetlb2` tests, identical to stock). All `tst-safe-linking*`, `tst-tcfree1..4*`, `-malloc-largetcache`, `-threaded-main`, `-threaded-worker`, `-mcheck`, `-malloc-check`, and `-malloc-hugetlb1` tests passed.
- **Custom functional, sandbox, security, and tunable suite** ([tests/eval_cached_mask.c](tests/eval_cached_mask.c), [results/security_eval.log](results/security_eval.log)): Verified small-bin LIFO and `calloc` zeroing, large-bin sorted LIFO / `calloc` / `posix_memalign` / terminal mask-hiding (`bins 64..75`), `tcache_get_align` (head/middle/tail/miss), `tcache_double_free_verify` (double-free aborts + false-positive `tcache_key` scan across all 76 bins), multi-threaded `tcache_thread_shutdown`, `fork()` inheritance + pre-fork sibling freshness, recycled-thread mask freshness (`8/8` distinct), strict post-init `getrandom` seccomp filter (`SECCOMP_RET_KILL_PROCESS`), and all 7 `GLIBC_TUNABLES` settings (`tcache_count=0, 1, 7, 16, 65535` and `tcache_max=2097152`).

---

## Apply and reproduce

### 1. Build stock and patched glibc 2.44

```bash
tar -xf glibc-2.44.tar.xz
cp -a glibc-2.44 glibc-2.44-patched
patch -d glibc-2.44-patched -p1 --fuzz=0 < glibc-2.44-tcache-self-sentinel-cached-mask.patch

mkdir -p build/stock build/patched build/variants/stock build/variants/patched
(cd build/stock   && ../../glibc-2.44/configure --prefix=/usr --disable-werror CFLAGS="-O2 -g -U_FORTIFY_SOURCE" && make -j"$(nproc)" lib)
(cd build/patched && ../../glibc-2.44-patched/configure --prefix=/usr --disable-werror CFLAGS="-O2 -g -U_FORTIFY_SOURCE" && make -j"$(nproc)" lib)

cp build/stock/libc.so   build/variants/stock/libc.so.6
cp build/stock/elf/ld.so build/variants/stock/ld.so
cp build/patched/libc.so   build/variants/patched/libc.so.6
cp build/patched/elf/ld.so build/variants/patched/ld.so
```

### 2. Run functional, sandbox, and security evaluation

```bash
gcc -O2 -Wall -Wextra -Werror -Wno-use-after-free \
    -fno-builtin-malloc -fno-builtin-free -fno-builtin-calloc -pthread \
    tests/eval_cached_mask.c -o build/eval_cached_mask

build/variants/stock/ld.so   --library-path build/variants/stock   build/eval_cached_mask stock
build/variants/patched/ld.so --library-path build/variants/patched build/eval_cached_mask patched

GLIBC_TUNABLES=glibc.malloc.tcache_max=2097152 \
  build/variants/stock/ld.so   --library-path build/variants/stock   build/eval_cached_mask --large-sec stock
GLIBC_TUNABLES=glibc.malloc.tcache_max=2097152 \
  build/variants/patched/ld.so --library-path build/variants/patched build/eval_cached_mask --large-sec patched
```

### 3. Run matched benchmarks and upstream malloc tests

```bash
python3 -B benchmarks/measure.py patched \
    --builds-dir build/variants --blocks 31 --rounds 2 --cpus 2 4 6 8 --tag full31

TIMEOUTFACTOR=4 make -C build/patched -j4 subdirs=malloc check
```

## License

See [LICENSE](LICENSE).
