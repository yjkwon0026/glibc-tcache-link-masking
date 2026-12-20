# Self-Sentinel Small Tcache with Per-Thread 52-Bit Cached Mask for glibc 2.44

A minimal-change [research patch](glibc-2.44-tcache-self-sentinel-cached-mask.patch) for 64-bit **glibc 2.44** that prevents single-link address disclosure on both **terminal** and **non-terminal** small-tcache links while preserving the exact `PROTECT_PTR` / `REVEAL_PTR` macro names, leaving `tcache_put_n` / `tcache_get_n` unchanged, and keeping existing `tcache_perthread_struct` field offsets intact (`num_slots` at `0x00`, `entries` at `0x98`).

- **Target**: GNU libc 2.44 (`glibc-2.44.tar.xz`, SHA-256 `37f600f2bef3c5e8300147059568b2a2e40a7ad6ccc65ce942556d49429cc667`), modifying only `malloc/malloc.c` in portable C (no inline assembly).
- **Performance**: **-0.13% overall median**, **+2.15% max** across 48 matched benchmark conditions vs stock glibc 2.44 (31 blocks × 2 rounds on Intel Core i5-13600K P-cores; **48/48 conditions ≤ 3%**).
- **Validation**: **319 PASS, 0 FAIL** (`42 UNSUPPORTED` hugepage-2 host tests) on upstream glibc 2.44 `subdirs=malloc check`, plus custom functional, tunable, and threat-model security tests.

[Threat model](#threat-model) · [How it works](#how-it-works) · [Security properties and limits](#security-properties-and-limits) · [Performance](#performance) · [Validation](#validation) · [Apply and reproduce](#apply-and-reproduce)

---

## Threat model

Assume an application contains a use-after-free (UAF) vulnerability under the following conditions:

- The attacker chooses allocation sizes and the order of `malloc` and `free` calls, predicts chunk order in each free list, and may know signed relative distances (`Δ`) between chunks.
- The UAF allows reads and writes to the payloads of multiple freed chunks **only while each chunk resides in tcache**.
- Access begins at the link field (`e->next`) and ends immediately before the next physical chunk's `mchunk_prev_size` field; chunk headers, `tcache_perthread_struct`, arena state, process memory maps, and arbitrary addresses are not directly accessible.

### Why stock glibc 2.44 Safe-Linking leaks addresses

In stock glibc 2.44 (where fastbins have been removed and Safe-Linking applies only to tcache), let `A` be the address of an entry's `next` field and `B` its successor pointer. Stock `PROTECT_PTR` stores:

```text
E = (A >> 12) XOR B
```

1. **Terminal links (`B = NULL`).** The stored word equals `A >> 12` directly, exposing the 36-bit heap page number without requiring any known offset.
2. **Non-terminal links (`B = A + Δ`).** With a known signed offset `Δ = B - A`, both operands depend on the same unknown `A`. Because `A >> 12` clears bits `[47:36]`, top-down 12-bit slice inversion uniquely recovers both `A` and `B` (`cands = 1`).
3. **Why a self-sentinel alone is insufficient under `A >> 12`.** Replacing `NULL` with `&tcache->entries[i]` removes the literal zero successor, but `tcache_perthread_struct` resides on the first heap page. For a terminal chunk on that same 4 KiB page, `A >> 12 == S >> 12` turns `E = (S >> 12) XOR S` into a bijection that blindly recovers the exact 48-bit `&tcache->entries[i]` and `A >> 12`; at +64 KiB it still leaks upper address bits blindly, and with known `Δ = S - A` it still uniquely recovers `A`. Replacing `A >> 12` with an independent per-thread random mask is therefore required.

---

## How it works

The [patch](glibc-2.44-tcache-self-sentinel-cached-mask.patch) combines two minimal changes inside `malloc/malloc.c` without modifying `tcache_put_n`, `tcache_get_n`, `tcache_put`, or `tcache_get`:

1. **Self-referential empty sentinel for small tcache (`tc_idx < TCACHE_SMALL_BINS = 64`)**:
   - In `tcache_init()`, small bin heads `tcache->entries[0..63]` are initialized to `(tcache_entry *) &tcache->entries[i]` instead of `NULL`.
   - Static `__tcache_dummy.{inactive,disabled}.entries[0..63]` are initialized identically so empty checks work safely before `tcache_init()` and under `glibc.malloc.tcache_count=0`.
   - Empty-bin checks in `__libc_malloc`, `__libc_calloc`, `tcache_get_align`, `tcache_double_free_verify`, and `tcache_thread_shutdown` compare against `(tcache_entry *) &tcache->entries[tc_idx]` for small bins (`tc_idx < 64`).
2. **Per-thread 52-bit random cached mask (`tcache->link_mask`)**:
   - `uintptr_t link_mask` is appended to the end of `struct tcache_perthread_struct` (`offset 0x2f8`), preserving stock offsets of `num_slots` (`0x00`) and `entries` (`0x98`) with zero padding (`sizeof` changes from `760` to `768` bytes).
   - Once per thread in `tcache_init()`, `tcache_generate_link_mask()` draws a non-zero 52-bit random mask via `__getrandom_nocancel_nostatus_direct(&mask, sizeof(mask), GRND_NONBLOCK)` masked with `0x000fffffffffffff` (falling back to `random_bits()` if unavailable or zero, matching glibc's existing `tcache_key_initialize()`).
   - `PROTECT_PTR` and `REVEAL_PTR` keep their exact names and signatures:
     ```c
     #if USE_TCACHE
     # define PROTECT_PTR(pos, ptr) \
       ((__typeof (ptr)) (((uintptr_t) (ptr)) ^ tcache->link_mask))
     # define REVEAL_PTR(ptr)  PROTECT_PTR (&ptr, ptr)
     #endif
     ```
   - A terminal small-tcache link stores `E = M XOR &tcache->entries[i]` (hiding both the heap address and `M` itself), and a non-terminal link stores `E = M XOR B` (breaking self-referential inversion).
   - In `tcache_thread_shutdown()`, because `tcache_set_disabled()` switches TLS `tcache` before draining `tcache_tmp`, entries are decoded using `tcache_tmp->link_mask`, and `tcache_tmp->link_mask` is explicitly cleared via `*(volatile uintptr_t *) &tcache_tmp->link_mask = 0;` before returning `tcache_tmp` to the arena.

---

## Security properties and limits

Verified with [tests/eval_cached_mask.c](tests/eval_cached_mask.c) ([results/security_eval.log](results/security_eval.log)), assessing terminal and non-terminal links separately and distinguishing partial disclosure from unique recovery:

| Case | Observation | Stock glibc 2.44 | Patched glibc 2.44 |
| --- | --- | --- | --- |
| **T1: Terminal, blind, same 4 KiB page** | Single terminal `E0`, no offset | Leaks `A0 >> 12` directly (36 bits) | **0 bits leaked**; mask hidden (`E0 != M`) |
| **T2: Terminal, blind, +64 KiB page** | Single terminal `E1`, no offset | Leaks `A1 >> 12` directly (36 bits) | **0 bits leaked** |
| **T3: Terminal, known `Δ = S - A`** | Single terminal `E` + exact `Δ` | Unique recovery (`cands = 1`) | **0 single-link recovery** (all `2^44` aligned candidates equiprobable) |
| **N1: Non-terminal, known `Δ = B - A`** | Single non-terminal `E` + exact `Δ` | Unique recovery (`cands = 1`) | **0 single-link recovery** (all `2^44` aligned candidates equiprobable) |
| **M1: Two-link XOR (same thread)** | Two links `E1, E2` + known `δ = P2 - P1` | Cancels only on same 4 KiB page | **Partial disclosure only**: `E1 ^ E2 = P1 ^ P2` cancels shared `M` across any two links in the same thread (low carry-horizon bits leaked under known `δ`), **without unique recovery** of upper ASLR base bits |
| **I1a: Unmasked aligned overwrite** | 64 fresh threads injecting canonical aligned ptr | 64/64 rejected (`60 ABRT, 4 SEGV`) | **64/64 rejected** (`misaligned_mem` `SIGABRT` + non-canonical `[51:48]` `SIGSEGV`; theoretical `255/256 = 99.61%`) |
| **I1b: Same-thread terminal replay** | Overwrite terminal link with valid same-thread encoded link | Redirects head (same page) | **Redirects head (any page in same thread)** |

### Explicit limitations

1. **Multi-link XOR correlation (M1)**: Because all bins and pages in one thread share `tcache->link_mask`, XORing two observed links from the same thread cancels `M` and exposes carry-horizon bits under a known relative offset `δ` (partial disclosure, not unique recovery).
2. **Cross-page same-thread replay & terminal poisoning (I1b)**: Decoupling `M` from `pos >> 12` and relying on the self-sentinel without a `num_slots`-gated terminal check allows a UAF writer who already holds a valid encoded link from the same thread to replay it into a terminal small-tcache slot.
3. **Large tcache bins (`64..75`) deferred**: Large tcache bins remain `NULL`-terminated in this release. When large tcache is enabled (`glibc.malloc.tcache_max`), a terminal large-tcache entry stores `0 ^ M = M`, which would directly reveal `M` via UAF on a large-tcache chunk. Extending self-sentinel initialization to bins `64..75` is required before deploying with large tcache enabled.
4. **`fork()` inheritance**: Consistent with glibc's existing `tcache_key`, a forked child inherits the parent's `tcache_perthread_struct` (and `link_mask`) until thread exit.

---

## Performance

Measured on Linux 7.0.0-48-generic x86-64 (13th Gen Intel Core i5-13600K, P-cores `2 4 6 8`) with [benchmarks/bench244.c](benchmarks/bench244.c) and [benchmarks/measure.py](benchmarks/measure.py): 31 paired blocks × 2 rounds across **48 matched conditions** (6 workloads × `{1, 4}` threads × `{0, 16}` `.text` alignments, seed `261220`). Negative deltas mean faster than stock glibc 2.44; positive deltas mean overhead.

### Overall summary vs. stock glibc 2.44 (48 conditions)

| Metric | Wall Time | TSC Cycles |
| --- | ---: | ---: |
| **Overall median** | **-0.13%** | **-0.12%** |
| **Best / worst condition** | -5.18% / **+2.15%** | -4.69% / **+2.15%** |
| **Conditions ≤ +3.0%** | **48 / 48** | **48 / 48** |

### Stock vs. Patched by workload

Each row aggregates 4 matched conditions (2 rounds × 2 `.text` alignments, 31 paired blocks per condition). `ns/pair` is the median per-`malloc`/`free`-pair latency across those 4 conditions (for `4T`, aggregate wall time divided by total pairs across all 4 threads).

| Workload | Threads | Stock (ns/pair) | Patched (ns/pair) | Wall Δ (Med) | Wall Range (min .. max) | TSC Δ (Med) |
| --- | :---: | ---: | ---: | ---: | ---: | ---: |
| `one` | 1T | 3.30 | 3.30 | **-0.10%** | -0.12% .. -0.08% | -0.10% |
| `one` | 4T | 0.83 | 0.82 | **-0.08%** | -0.13% .. -0.04% | -0.09% |
| `resident` | 1T | 3.29 | 3.29 | **-0.04%** | -0.05% .. -0.01% | -0.04% |
| `resident` | 4T | 0.82 | 0.82 | **+0.00%** | -0.01% .. +0.09% | +0.02% |
| `burst7` | 1T | 3.05 | 3.04 | **-0.08%** | -0.36% .. -0.05% | -0.08% |
| `burst7` | 4T | 0.80 | 0.77 | **-4.02%** | -5.18% .. -2.87% | -3.63% |
| `burst16` | 1T | 3.71 | 3.59 | **-3.30%** | -4.11% .. -2.50% | -3.30% |
| `burst16` | 4T | 0.94 | 0.90 | **-2.91%** | -3.61% .. -2.22% | -2.88% |
| `mixed` | 1T | 4.80 | 4.67 | **-2.91%** | -3.66% .. -1.87% | -2.91% |
| `mixed` | 4T | 1.21 | 1.18 | **-1.79%** | -2.90% .. -1.13% | -1.77% |
| `overflow` | 1T | 9.34 | 9.43 | **+0.86%** | -0.58% .. +2.15% | +0.86% |
| `overflow` | 4T | 3.37 | 3.39 | **+0.51%** | +0.47% .. +0.60% | +0.46% |

- **Workloads**: `one` (depth 1, 100% terminal), `resident` (depth 7..8, 0% terminal), `burst7` (batch depth 7), `burst16` (batch depth 16, full glibc 2.44 fill/drain), `mixed` (random depth 1..7 across 16..1024 B), `overflow` (batch depth 32, arena + tcache refill).
- **Artifacts**: [full31_report.txt](results/full31_report.txt) · [full31_summary.csv](results/full31_summary.csv) · [full31_raw.csv](results/full31_raw.csv) · [environment.log](results/environment.log).

---

## Validation

- **Upstream glibc 2.44 regression suite (`TIMEOUTFACTOR=4 make subdirs=malloc check`)**: **319 PASS, 0 FAIL, 42 UNSUPPORTED** (`312` malloc tests in [results/glibc_malloc_check.sum](results/glibc_malloc_check.sum) + `7` top-level glibc checks; the 42 `UNSUPPORTED` entries are host-unsupported `-malloc-hugetlb2` tests, identical to stock). All `tst-safe-linking*`, `tst-tcfree1..4*`, `-malloc-largetcache`, `-threaded-main`, `-threaded-worker`, `-mcheck`, `-malloc-check`, and `-malloc-hugetlb1` tests passed.
- **Custom functional, security, and tunable suite** ([tests/eval_cached_mask.c](tests/eval_cached_mask.c), [results/security_eval.log](results/security_eval.log)): Verified small-bin LIFO, `calloc` zeroing, `posix_memalign` / `tcache_get_align` (head/middle/tail/miss), `tcache_double_free_verify` (double-free aborts + false-positive `tcache_key` scan across all 76 bins), multi-threaded `tcache_thread_shutdown`, `fork()` inheritance, per-thread distinct 52-bit masks, and 7 `GLIBC_TUNABLES` settings (`tcache_count=0, 1, 7, 16, 65535` and `tcache_max=2097152`).

---

## Apply and reproduce

### 1. Build stock and patched glibc 2.44

```bash
tar -xf glibc-2.44.tar.xz
cp -a glibc-2.44 glibc-2.44-patched
patch -d glibc-2.44-patched -p1 < glibc-2.44-tcache-self-sentinel-cached-mask.patch

mkdir -p build/stock build/patched build/variants/stock build/variants/patched
(cd build/stock   && ../../glibc-2.44/configure --prefix=/usr --disable-werror CFLAGS="-O2 -g -U_FORTIFY_SOURCE" && make -j"$(nproc)" lib)
(cd build/patched && ../../glibc-2.44-patched/configure --prefix=/usr --disable-werror CFLAGS="-O2 -g -U_FORTIFY_SOURCE" && make -j"$(nproc)" lib)

cp build/stock/libc.so   build/variants/stock/libc.so.6
cp build/stock/elf/ld.so build/variants/stock/ld.so
cp build/patched/libc.so   build/variants/patched/libc.so.6
cp build/patched/elf/ld.so build/variants/patched/ld.so
```

### 2. Run functional and security evaluation

```bash
gcc -O2 -Wall -Wextra -Wno-use-after-free \
    -fno-builtin-malloc -fno-builtin-free -fno-builtin-calloc -pthread \
    tests/eval_cached_mask.c -o build/eval_cached_mask

build/variants/stock/ld.so   --library-path build/variants/stock   build/eval_cached_mask stock
build/variants/patched/ld.so --library-path build/variants/patched build/eval_cached_mask patched
```

### 3. Run matched benchmarks and upstream malloc tests

```bash
python3 -B benchmarks/measure.py patched \
    --builds-dir build/variants --blocks 31 --rounds 2 --cpus 2 4 6 8 --tag full31

TIMEOUTFACTOR=4 make -C build/patched -j4 subdirs=malloc check
```

## License

See [LICENSE](LICENSE).
