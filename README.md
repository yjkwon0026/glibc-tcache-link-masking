# Self-Sentinel Small Tcache with Per-Thread 52-Bit Cached Mask for glibc 2.44

A minimal-change [research patch](glibc-2.44-tcache-self-sentinel-cached-mask.patch) for 64-bit **glibc 2.44** that prevents single-link address disclosure on both **terminal** and **non-terminal** small-tcache links while preserving exact `PROTECT_PTR` / `REVEAL_PTR` macro names, leaving `tcache_put_n` / `tcache_get_n` unchanged, and preserving stock `tcache_perthread_struct` offsets (`num_slots` at `0x00`, `entries` at `0x98`).

- **Target**: GNU libc 2.44 (`glibc-2.44.tar.xz`, SHA-256 `37f600f2bef3c5e8300147059568b2a2e40a7ad6ccc65ce942556d49429cc667`), modifying only `malloc/malloc.c` (pure portable C, no inline assembly).
- **Selected variant**: `c3_tail_plain` — self-referential empty-bin sentinel (`&tcache->entries[i]`) for small tcache bins (`0..63`) paired with a per-thread 52-bit random `link_mask` appended to the tail of `tcache_perthread_struct` (`offset 0x2f8`).
- **Performance**: **-0.13% overall median**, **+2.15% max** across 48 matched benchmark conditions (31 blocks × 2 rounds on Intel Core i5-13600K P-cores; **48/48 conditions ≤ 3%**), with **0 extra callee-saved spills** on any hot path.
- **Validation**: **319 PASS, 0 FAIL** (`42 UNSUPPORTED` hugepage-2 host tests) on upstream glibc 2.44 `subdirs=malloc check`, plus custom functional, tunable, and threat-model security tests.

[Threat model](#threat-model) · [How it works](#how-it-works) · [Security properties and limits](#security-properties-and-limits) · [Register pressure and performance](#register-pressure-and-performance) · [Apply and reproduce](#apply-and-reproduce)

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
3. **Self-sentinel alone (`b1_self_sentinel` with stock `A >> 12`).** Initializing empty small-tcache bins to `&tcache->entries[i]` removes the literal `NULL` successor, but `tcache_perthread_struct` resides on the first heap page. For a terminal chunk on that same 4 KiB page, `A >> 12 == S >> 12` makes `E = (S >> 12) XOR S` a bijection that blindly recovers the exact 48-bit `&tcache->entries[i]` and `A >> 12`; at +64 KiB it still leaks 29–31 top address bits blindly, and with known `Δ = S - A` it still recovers `A` uniquely.

---

## How it works

The [patch](glibc-2.44-tcache-self-sentinel-cached-mask.patch) combines two minimal changes inside `malloc/malloc.c` without touching `tcache_put_n`, `tcache_get_n`, `tcache_put`, or `tcache_get`:

1. **Self-referential empty sentinel for small tcache (`tc_idx < TCACHE_SMALL_BINS = 64`)**:
   - In `tcache_init()`, small bin heads `tcache->entries[0..63]` are initialized to `(tcache_entry *) &tcache->entries[i]` instead of `NULL`.
   - Static `__tcache_dummy.{inactive,disabled}.entries[0..63]` are initialized identically so empty checks work safely before `tcache_init()` and under `glibc.malloc.tcache_count=0`.
   - Empty-bin checks in `__libc_malloc`, `__libc_calloc`, `tcache_get_align`, `tcache_double_free_verify`, and `tcache_thread_shutdown` compare against `(tcache_entry *) &tcache->entries[tc_idx]` for small bins (`tc_idx < 64`).
2. **Per-thread 52-bit random cached mask (`tcache->link_mask`)**:
   - `uintptr_t link_mask` is **appended to the end** of `struct tcache_perthread_struct` (`offset 0x2f8`, preserving stock offsets of `num_slots` at `0x00` and `entries` at `0x98`, growing the struct from `760` to `768` bytes with zero padding).
   - Once per thread in `tcache_init()`, `tcache_generate_link_mask()` draws a non-zero 52-bit random mask via `__getrandom_nocancel_nostatus_direct(&mask, sizeof(mask), GRND_NONBLOCK)` masked by `0x000fffffffffffff` (falling back to `random_bits()` if unavailable or zero, matching glibc's existing `tcache_key_initialize()`).
   - `PROTECT_PTR` and `REVEAL_PTR` keep their exact names and signatures:
     ```c
     #if USE_TCACHE
     # define PROTECT_PTR(pos, ptr) \
       ((__typeof (ptr)) (((uintptr_t) (ptr)) ^ tcache->link_mask))
     # define REVEAL_PTR(ptr)  PROTECT_PTR (&ptr, ptr)
     #endif
     ```
   - A terminal small-tcache link now stores `E = M XOR &tcache->entries[i]` (hiding both the heap address and `M` itself), and a non-terminal link stores `E = M XOR B` (breaking self-referential inversion).
   - In `tcache_thread_shutdown()`, because `tcache_set_disabled()` switches TLS `tcache` before draining `tcache_tmp`, entries are decoded with `tcache_tmp->link_mask`, and `tcache_tmp->link_mask` is explicitly cleared via `*(volatile uintptr_t *) &tcache_tmp->link_mask = 0;` before `_int_free_chunk` returns `tcache_tmp` to the arena.

### Why `c3_tail_plain` (append-only tail) was chosen

We compared three mask-storage designs in glibc 2.44:

- **`c3_tail_plain` (selected)**: Appends `link_mask` at `0x2f8`. Preserves stock offsets of `num_slots` (`0x00`) and `entries` (`0x98`) for legacy tooling, core-dump analyzers, and upstream rebase cleanliness; keeps the read-only `link_mask` off the frequently mutated `num_slots[0..]` cache line; adds **0 extra spills** and matches stock's 66 fast-path instructions.
- **`c1_head_plain` (alternative)**: Places `link_mask` at `0x00`. Achieves virtually identical performance (-0.14% median, +2.22% max), but shifts both `num_slots` and `entries` by +8 bytes and couples encoding/alignment benefits to `TCACHE_MAX_BINS = 76`.
- **`c5_tls_plain` (rejected)**: Stores `tcache_link_mask` as a separate `static __thread` variable. Inside `-fPIC` `libc.so.6`, a second TLS variable requires an additional `GOTTPOFF` + `fs:` load on every fast path and spills an extra callee-saved register (`r12`) in `_mid_memalign` and `_int_malloc`, causing up to **+4.02%** slowdown on `overflow`.

---

## Security properties and limits

Verified with [tests/eval_cached_mask.c](tests/eval_cached_mask.c) ([results/security_eval.log](results/security_eval.log)), assessing terminal and non-terminal links separately and distinguishing partial disclosure from unique recovery:

| Case | Observation | Stock glibc 2.44 | `b1_self_sentinel` (stock `A >> 12`) | `c3_tail_plain` (this patch) |
| --- | --- | --- | --- | --- |
| **T1: Terminal, blind, same 4 KiB page** | Single terminal `E0`, no offset | Leaks `A0 >> 12` directly (36 bits) | Unique 48-bit recovery of `&entries[i]` & `A0 >> 12` | **0 bits leaked**; mask hidden (`E0 != M`) |
| **T2: Terminal, blind, +64 KiB page** | Single terminal `E1`, no offset | Leaks `A1 >> 12` directly (36 bits) | Partial top-bit leak (31/48 top bits) | **0 bits leaked** |
| **T3: Terminal, known `Δ = S - A`** | Single terminal `E` + exact `Δ` | Unique recovery (`cands = 1`) | Unique recovery (`cands = 1`) | **0 single-link recovery** (all `2^44` aligned candidates equiprobable) |
| **N1: Non-terminal, known `Δ = B - A`** | Single non-terminal `E` + exact `Δ` | Unique recovery (`cands = 1`) | Unique recovery (`cands = 1`) | **0 single-link recovery** (all `2^44` aligned candidates equiprobable) |
| **M1: Two-link XOR (same thread)** | Two links `E1, E2` + known `δ = P2 - P1` | Cancels only on same 4 KiB page | Cancels only on same 4 KiB page | **Partial disclosure only**: `E1 ^ E2 = P1 ^ P2` cancels shared `M` across any two links in the same thread (1–5/20 carry-horizon bits leaked for `δ ∈ {0x20, 0xb0, 0x1000}`), **without unique recovery** of upper ASLR base bits |
| **I1a: Unmasked aligned overwrite** | 64 fresh threads injecting canonical aligned ptr | 64/64 rejected (`60 ABRT, 4 SEGV`) | 64/64 rejected (`60 ABRT, 4 SEGV`) | **64/64 rejected** (`62 ABRT, 2 SEGV`; theoretical `255/256 = 99.61%` via alignment + non-canonical `[51:48]`) |
| **I1b: Same-thread terminal replay** | Overwrite terminal link with valid same-thread encoded link | Redirects head (same page) | Redirects head (same page) | **Redirects head (any page in same thread)** |

### Explicit limitations

1. **Multi-link XOR correlation (M1)**: Because all bins and pages in one thread share `tcache->link_mask`, XORing two observed links from the same thread cancels `M` and exposes carry-horizon bits under a known relative offset `δ` (partial disclosure, not unique recovery).
2. **Cross-page same-thread replay & terminal poisoning (I1b)**: Decoupling `M` from `pos >> 12` and omitting a `num_slots`-gated terminal check allows a UAF writer who already has a valid encoded link from the same thread to replay it into a terminal small-tcache slot.
3. **Large tcache bins (`64..75`) deferred**: Large tcache bins remain `NULL`-terminated in this release. When large tcache is enabled (`glibc.malloc.tcache_max`), a terminal large-tcache entry stores `0 ^ M = M`, which would directly reveal `M` via UAF on a large-tcache chunk. Extending self-sentinel initialization to bins `64..75` is planned as the next step.
4. **`fork()` inheritance**: Consistent with glibc's existing `tcache_key`, a forked child inherits the parent's `tcache_perthread_struct` (and `link_mask`) until thread exit.

---

## Register pressure and performance

### Disassembly comparison (`malloc.os`, GCC 15.2.0, `-O2 -g -U_FORTIFY_SOURCE`)

Full dump in [results/assembly.asm](results/assembly.asm):

| Variant | `__GI___libc_malloc` (fast/total, pushes) | `__GI___libc_free` (fast/total, fast pushes) | `_mid_memalign` pushes | `_int_malloc` pushes | Small `malloc+free` fast insns |
| --- | --- | --- | ---: | ---: | ---: |
| `stock` | 31 / 98, 0 | 35 / 115, 0 | 2 (`rbp,rbx`) | 4 (`r15,r14,rbp,rbx`) | **66** |
| `b1_self_sentinel` | 34 / 102, 0 | 35 / 115, 0 | 2 | 4 | 69 |
| `c1_head_plain` | 33 / 90, 0 | 33 / 131, 0 | 2 | 4 | **66** |
| **`c3_tail_plain`** | **33 / 93, 0** | **33 / 109, 0** | **2** | **4** | **66** |
| `c5_tls_plain` | 34 / 92, 0 | 34 / 112, 0 | **3 (`+r12`)** | **5 (`+r12`)** | 68 |

Because `tcache` is already in a register on every tcache fast path, replacing stock `mov + shr + xor` (3 instructions) with `mov + xor [tcache+0x2f8]` (2 instructions) offsets the sentinel compare and keeps total small-tcache fast-path instructions at **66** (identical to stock), with zero callee-saved spills on the fast path.

### Matched 31-block × 2-round benchmark (48 conditions)

Measured on Linux 7.0.0-48-generic x86-64, 13th Gen Intel Core i5-13600K P-cores (`2 4 6 8`), using [benchmarks/bench244.c](benchmarks/bench244.c) and [benchmarks/measure.py](benchmarks/measure.py) across 6 workloads × `{1, 4}` threads × `{0, 16}` `.text` alignments (seed `261220`). Raw data: [results/full31_raw.csv](results/full31_raw.csv), summary: [results/full31_summary.csv](results/full31_summary.csv), full report: [results/full31_report.txt](results/full31_report.txt), environment: [results/environment.log](results/environment.log).

| Variant | Wall Median | Wall Max | Conditions ≤ 3% | TSC Median | TSC Max |
| --- | ---: | ---: | ---: | ---: | ---: |
| `b1_self_sentinel` | -0.19% | +1.55% | 48/48 | -0.17% | +1.61% |
| `c1_head_plain` | -0.14% | +2.22% | 48/48 | -0.14% | +2.22% |
| **`c3_tail_plain` (this patch)** | **-0.13%** | **+2.15%** | **48/48** | **-0.12%** | **+2.15%** |
| `c5_tls_plain` | +0.12% | +4.02% | 46/48 | +0.12% | +4.02% |

Per-workload wall-time delta ranges for `c3_tail_plain` vs stock glibc 2.44 (8 conditions per mode):

| Workload | Description | `c3_tail_plain` vs stock |
| --- | --- | --- |
| `one` | Depth 1 (100% terminal) | -0.13% .. -0.04% |
| `resident` | Depth 7..8 (0% terminal) | -0.05% .. +0.09% |
| `burst7` | Batch depth 7 | -5.18% .. -0.05% |
| `burst16` | Batch depth 16 (full 2.44 fill/drain) | -4.11% .. -2.22% |
| `mixed` | Random depth 1..7, sizes 16..1024 B | -3.66% .. -1.13% |
| `overflow` | Batch depth 32 (arena + tcache refill) | -0.58% .. +2.15% |

---

## Validation

- **Upstream glibc 2.44 regression suite (`TIMEOUTFACTOR=4 make subdirs=malloc check`)**: **319 PASS, 0 FAIL, 42 UNSUPPORTED** (`312` malloc tests recorded in [results/glibc_check_c3_tail_plain.sum](results/glibc_check_c3_tail_plain.sum) + `7` top-level glibc checks; the 42 `UNSUPPORTED` entries are host-unsupported `-malloc-hugetlb2` tests, identical to stock). All `tst-safe-linking*`, `tst-tcfree1..4*`, `-malloc-largetcache`, `-threaded-main`, `-threaded-worker`, `-mcheck`, `-malloc-check`, and `-malloc-hugetlb1` tests passed.
- **Custom functional, security, and tunable suite** ([tests/eval_cached_mask.c](tests/eval_cached_mask.c), [results/security_eval.log](results/security_eval.log)): Verified small-bin LIFO, `calloc` zeroing, `posix_memalign` / `tcache_get_align` (head/middle/tail/miss), `tcache_double_free_verify` (double-free aborts + false-positive `tcache_key` scan across all 76 bins), multi-threaded `tcache_thread_shutdown`, `fork()` inheritance, per-thread distinct 52-bit masks, and 7 `GLIBC_TUNABLES` settings (`tcache_count=0, 1, 7, 16, 65535` and `tcache_max=2097152`).

---

## Apply and reproduce

### 1. Build stock and patched glibc 2.44

```bash
tar -xf glibc-2.44.tar.xz
cp -a glibc-2.44 glibc-2.44-c3
patch -d glibc-2.44-c3 -p1 < glibc-2.44-tcache-self-sentinel-cached-mask.patch

mkdir -p build/stock build/c3 build/variants/stock build/variants/c3_tail_plain
(cd build/stock && ../../glibc-2.44/configure --prefix=/usr --disable-werror CFLAGS="-O2 -g -U_FORTIFY_SOURCE" && make -j"$(nproc)" lib)
(cd build/c3    && ../../glibc-2.44-c3/configure --prefix=/usr --disable-werror CFLAGS="-O2 -g -U_FORTIFY_SOURCE" && make -j"$(nproc)" lib)

cp build/stock/libc.so build/variants/stock/libc.so.6
cp build/stock/elf/ld.so build/variants/stock/ld.so
cp build/c3/libc.so build/variants/c3_tail_plain/libc.so.6
cp build/c3/elf/ld.so build/variants/c3_tail_plain/ld.so
```

### 2. Run functional and security evaluation

```bash
gcc -O2 -Wall -Wextra -Wno-use-after-free \
    -fno-builtin-malloc -fno-builtin-free -fno-builtin-calloc -pthread \
    tests/eval_cached_mask.c -o build/eval_cached_mask

build/variants/c3_tail_plain/ld.so --library-path build/variants/c3_tail_plain \
    build/eval_cached_mask c3_tail_plain
```

### 3. Run matched benchmarks and upstream malloc tests

```bash
python3 -B benchmarks/measure.py c3_tail_plain \
    --builds-dir build/variants --blocks 31 --rounds 2 --cpus 2 4 6 8 --tag c3_repro

TIMEOUTFACTOR=4 make -C build/c3 -j4 subdirs=malloc check
```

## License

See [LICENSE](LICENSE).
