#!/bin/bash
# Rebuild, check and measure in a fresh directory. Nothing is installed.
set -euo pipefail
[[ $# == 5 ]] || { echo "usage: $0 glibc-2.39.tar.xz cpu1 cpu2 cpu3 cpu4" >&2; exit 2; }
here=$(realpath "$(dirname "$0")")
root=$(dirname "$here")
tests=$root/tests
archive=$(realpath "$1")
shift
"$here/enable.sh" --check
python3 -B - "$@" <<'PY'
import os
import sys
cpus = set(map(int, sys.argv[1:]))
if len(cpus) != 4 or not cpus <= os.sched_getaffinity(0) or max(cpus) >= 1024:
    raise SystemExit('Supply four distinct available CPU numbers below 1024')
PY
echo "f77bd47cf8170c57365ae7bf86696c118adb3b120d3259c64c502d3dc1e2d926  $archive" | sha256sum -c -
work=$(realpath "$(mktemp -d)")
echo "Builds and results in $work"
cd "$work"
tar xf "$archive"
src=glibc-2.39/malloc/malloc.c
cp "$src" base.c
patch --batch --fuzz=0 -o plainreset.c base.c "$here/tcache-only.patch"
patch --batch --fuzz=0 -o plaincombined.c base.c "$root/glibc-2.39-enhanced-safe-linking.patch"
cp plainreset.c reset.c
"$here/enable.sh" reset.c
cp plaincombined.c combined.c
"$here/enable.sh" combined.c

# Validate both the portable and the opt-in versions of the same patch.
candidates=(plaincombined combined)
python3 -B -m unittest discover -s "$tests"
"$tests/links.sh" "$work" "${candidates[@]}" >links.log
"$tests/unit.sh" "$work" "${candidates[@]}" >unit.log
"$tests/operation.sh" "$work" combined >operation-check.log
mkdir build offset
(
  cd build
  ../glibc-2.39/configure --prefix=/usr --disable-werror CFLAGS="-O2 -g -U_FORTIFY_SOURCE"
) >config.log 2>&1
variants=(base reset "${candidates[@]}")
for v in "${variants[@]}"; do
  mkdir "$v"
  cp "$v.c" "$src"
  make -C build -j"${JOBS:-12}" lib >"$v/build.log" 2>&1
  cp build/libc.so "$v/libc.so.6"
  cp build/elf/ld.so "$v/ld.so"
  objdump -dr build/malloc/malloc.os >"$v/malloc.asm"
done
flags=(-std=c11 -O2 -Wall -Wextra -Werror -pthread -fno-builtin)
gcc-13 "${flags[@]}" "$tests/behavior.c" -o behavior
gcc-13 "${flags[@]}" "$here/bench.c" -o bench
gcc-13 "${flags[@]}" -Wl,--section-start=.text=0x1210 "$here/bench.c" -o offset/bench

for v in "${variants[@]}"; do
  for depth in 0 1 7 8; do
    for i in {1..10}; do
      env -i GLIBC_TUNABLES=glibc.malloc.tcache_count="$depth" \
        "$v/ld.so" --library-path "$v" ./behavior "$depth" >/dev/null
    done
    echo "PASS $v depth=$depth x10"
  done
done >behavior.log
"$tests/lifecycle.sh" "$work" "${variants[@]}" >lifecycle.log
for v in "${candidates[@]}"; do
  tag=-1
  if grep -q '^fastbin_misaligned (' "$v.c"; then tag=15; fi
  TERMINAL_TAG=$tag "$tests/inspect.sh" "$work" "$v" 128 >"inspect-$v.csv"
  mkdir "check-$v"
  ln -s "$work/$v" "check-$v/field"
  TCACHE_SLOT=0 "$tests/verify.sh" "$work/check-$v" >"singletons-$v.csv"
done
CHECK_TRAVERSAL=1 "$tests/upstream.sh" "$work" "$work" "${candidates[@]}" >upstream.log
"$tests/features.sh" "$work" >features.log
"$tests/abi.sh" "$work" >abi.log

# Compare the optimized candidate with base and reset, included by both tools.
python3 -B "$tests/operation.py" "$work" --cpu "$1" >operations.csv
python3 -B "$tests/operation.py" --summarize operations.csv >operations-summary.csv
"$tests/tcache.sh" "$work" "$1" >tcache-summary.csv
if grep -q '^tcache_put_impl (' combined.c; then
  "$tests/tcache.sh" "$work" "$1" refill >refill-summary.csv
fi
python3 -B "$here/measure.py" collect "$work" combined --seed 55239 --cpus "$@" \
  --panels default fastbin --layouts 0 16 >raw.csv
python3 -B "$here/measure.py" summarize raw.csv >summary.csv
python3 -B "$here/measure.py" report summary.csv >conditions.md
python3 -B "$here/percentiles.py" raw.csv >percentiles.md
# The control alias runs the same stock loader and libc a second time per block.
ln -s base control
python3 -B "$here/measure.py" collect "$work" control combined --seed 56897 --cpus "$@" \
  --panels default --layouts 0 16 >control-runs.csv
gcc-13 "${flags[@]}" "$here/worker-times.c" -o probe
python3 -B "$here/worker-times.py" "$work" "$@" >worker-times.csv
echo "Results in $work"
