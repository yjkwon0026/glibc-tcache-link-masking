# Tcache self-sentinels for glibc 2.44

[Download the putonly patch](glibc-2.44-putonly.patch) · [Benchmark results](results/benchmarks.csv) · [Malloc test results](results/malloc-check.sum)

This experimental patch changes only `malloc/malloc.c` in **64-bit GNU libc 2.44**. It uses a self-referential sentinel in each of the 76 tcache bins and a per-thread mask for links between entries. The name **putonly** refers to the large-bin optimization. It specializes insertion at the head and keeps the existing sorted lookup.

On the tested x86-64 host, the default four-slot loop took **4.25–5.54% more time** than stock. With large bins enabled, the 2 KiB and 8 KiB four-slot loops took **4.21% and 5.31% less time**. The default cache limit excludes both large requests.

## Design and limits

Each empty bin points to its own head slot. A nonempty bin ends at the same sentinel. Initialization derives a 52-bit link mask with SipHash-2-4 and keeps a copy in thread-local storage for head insertion. Both copies are cleared after draining the cache. Relative to stock, the measured libc adds 8 bytes of TLS and 1,088 bytes of executable code in `.text`.

For a large bin, an empty list or a new chunk no larger than the current head takes the direct insertion path. Other chunks take the sorted traversal path. Equal sizes retain last-in, first-out ordering. An empty GNU assembly constraint keeps the head address in a register on the tested compiler.

The intended threat model allows access to freed payloads only during their residence in tcache. It excludes headers, allocator control structures and arbitrary process memory. The design addresses terminal and nonterminal links separately.

- **Terminal links** encode a bin sentinel in place of a null successor.
- **Nonterminal links** use a thread-specific mask independent of the link position. The design does not bind a stored link to its location or authenticate it. Reuse of the mask within a thread is an integrity limitation.

The validation below covers allocator behavior and timing. It does not establish resistance to address disclosure or link tampering. The patch requires 64-bit pointers.

## Build and test locally

Start in this repository with a fresh GNU libc 2.44 release archive named `glibc-2.44.tar.xz`. Use a separate build directory and the local loader. No system installation is needed.

```sh
echo '37f600f2bef3c5e8300147059568b2a2e40a7ad6ccc65ce942556d49429cc667  glibc-2.44.tar.xz' | sha256sum --check
tar -xf glibc-2.44.tar.xz
patch --batch --fuzz=0 -p1 -d glibc-2.44 < glibc-2.44-putonly.patch
mkdir build
(cd build && ../glibc-2.44/configure --prefix=/usr --disable-werror CFLAGS="-O2 -g -U_FORTIFY_SOURCE")
make -C build -j16
TIMEOUTFACTOR=4 make -C build -j6 subdirs=malloc check
bash tests/run.sh build
```

The glibc check reported **319 passes, 42 unsupported and zero failures**. The [malloc-only summary](results/malloc-check.sum) contains 312 passes and 42 unsupported tests. Seven top-level checks account for the difference.

The [local test runner](tests/run.sh) passed all 30 cases with the patched build. They cover [18 cache configurations](tests/lifecycle.c) including disabled caching, thread exit, fork and alignment, plus [all 12 large bins](tests/sorted.c) including sorted insertion, equal-size reuse and a lookup miss.

## Performance against stock glibc 2.44

The [26 measured conditions](results/benchmarks.csv) use the unmodified glibc 2.44 drivers. Each percentage is the median of `100 × (putonly time / stock time − 1)` over matched pairs. Negative values mean less time. The CSV includes per-build median ticks, paired quartiles, extrema and the number of faster pairs.

### bench-malloc-tcache

| Request | tcache_max | One slot | Four slots |
| --- | --- | ---: | ---: |
| 64 B | Default | −1.04% | +4.55% |
| 512 B | Default | −1.18% | +4.25% |
| 1 KiB | Default | −1.17% | +5.54% |
| 2 KiB | 2097152 | −7.64% | −4.21% |
| 8 KiB | 2097152 | −7.24% | −5.31% |

Both large requests were faster in all eight pairs per loop. These repeated, fixed-size requests tell us little about the cost of traversing a list of different sizes.

### bench-malloc-simple and bench-malloc-thread

For 16 B requests with default tunables, the 12 batch medians ranged from −2.64% to +0.27%. The driver tests 25, 100, 400 and 1,600 allocations in each of three arena modes.

| Threads | Default | tcache_max=2097152 |
| ---: | ---: | ---: |
| 1 | −1.81% | −1.74% |
| 4 | −2.34% | −1.50% |

### Measurement conditions

- Intel Core i5-13600K, Linux 7.0.0-48-generic x86-64, powersave governor, GCC 15.2.0 and GNU ld 2.46. Both builds used the settings above and their own loader and libc.
- The tcache, batch and one-thread comparisons used two rounds on CPUs 10, 4, 6 and 8. Each pair shares the same CPU, round and arguments. These rows use the stock and putonly observations from a four-build rotation.
- The four-thread comparison ran just stock and putonly serially on CPUs 2, 4, 6 and 8 in six matched blocks per setting, with each build going first three times.
- No observations were removed. CPU frequency and background activity varied. For example, the 512 B four-slot paired changes ranged from −4.02% to +93.76%. Small differences on this host may not reproduce on other systems.
