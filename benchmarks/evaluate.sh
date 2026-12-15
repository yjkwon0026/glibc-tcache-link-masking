#!/usr/bin/env bash
# Fresh private glibc 2.39 builds. No installation, no network, no system changes.
set -euo pipefail
[[ $# == 6 ]] || { echo "usage: $0 glibc-2.39.tar.xz CPU1 CPU2 CPU3 CPU4 OTHER_CPU" >&2; exit 2; }
archive=$(realpath "$1")
shift
root=$(dirname "$(realpath "$0")")/..
cd "$root"
root=$PWD
bench=$root/benchmarks
tests=$root/tests
"$bench/enable.sh" --check
python3 -B - "$@" <<'PY'
import os, sys
cpus = set(map(int, sys.argv[1:]))
if len(cpus) != 5 or max(cpus) >= 1024 or not cpus <= os.sched_getaffinity(0):
    raise SystemExit('provide five distinct available CPU numbers below 1024')
PY
echo "f77bd47cf8170c57365ae7bf86696c118adb3b120d3259c64c502d3dc1e2d926  $archive" | sha256sum -c -
work=$(realpath "$(mktemp -d)")
out=$work/output
echo "Work directory $work"
mkdir "$out" "$work/build" "$work/offset"
python3 -B security/information.py >"$out/information.csv"
cd "$work"
tar xf "$archive"
src=glibc-2.39/malloc/malloc.c
cp "$src" base.c
patch --batch --fuzz=0 -o plaincombined.c base.c "$root/glibc-2.39-enhanced-safe-linking.patch"
patch --batch --fuzz=0 -o plainreset.c base.c "$bench/tcache-only.patch"
for v in combined reset; do
  cp "plain$v.c" "$v.c"
  "$bench/enable.sh" "$v.c"
done
"$bench/controls.sh" "$work"
flags=(-std=c11 -O2 -Wall -Wextra -Werror -pthread -fno-builtin)
gcc-13 "${flags[@]}" "$tests/behavior.c" -o behavior
gcc-13 "${flags[@]}" "$bench/bench.c" -o bench
gcc-13 "${flags[@]}" -Wl,--section-start=.text=0x1210 "$bench/bench.c" -o offset/bench
gcc-13 -O2 -Wall -Wextra -Werror -fno-builtin "$tests/evaluation_depth.c" -o depth
(cd build; ../glibc-2.39/configure --prefix=/usr --disable-werror CFLAGS="-O2 -g -U_FORTIFY_SOURCE") >configure.log 2>&1
variants=(base reset terminal variable plaincombined combined)
for v in "${variants[@]}"; do
  mkdir "$v"
  cp "$v.c" "$src"
  make -C build -j"${JOBS:-12}" lib >"$v/build.log" 2>&1
  cp build/libc.so "$v/libc.so.6"
  cp build/elf/ld.so build/malloc/malloc.os "$v/"
  objcopy --only-section=.text -O binary build/libc.so "$v/new.text"
  objdump -dr "$v/malloc.os" >"$v/malloc.asm"
  echo "built $v"
  for n in 0 1 7 8; do
    for i in {1..10}; do
      env -i GLIBC_TUNABLES=glibc.malloc.tcache_count="$n" "$v/ld.so" --library-path "$v" ./behavior "$n" >/dev/null
    done
    echo "PASS $v depth=$n x10"
  done
done >"$out/builds.log"
sha256sum *.c {base,reset,terminal,variable,plaincombined,combined}/{ld.so,libc.so.6,malloc.os,new.text} behavior bench offset/bench >"$out/builds.sha256"
python3 -B "$root/security/dispersion.py" --work "$work" >"$out/dispersion.json"
"$tests/lifecycle.sh" "$work" "${variants[@]}" >"$out/lifecycle.log"
CHECK_TRAVERSAL=1 "$tests/upstream.sh" "$work" "$work" "${variants[@]}" >"$out/upstream.log"
"$tests/unit.sh" "$work" plaincombined combined | sed "s|$root/||g" >"$out/unit.log"
"$tests/links.sh" "$work" plaincombined combined >"$out/links.log"
for v in "${variants[@]}"; do
  echo "$v"
  env -i GLIBC_TUNABLES=glibc.malloc.tcache_count=65535 "$v/ld.so" --library-path "$v" ./depth
done >"$out/depth.log"
"$bench/isolated_controls.sh" prepare "$work" >"$out/control-check.log"
cd "$root"
ESL_SOURCES="$work" ESL_HEADERS="$work/isolated-controls/headers" python3 -B tests/evaluation_coverage.py >"$out/python-tests.log" 2>&1
python3 -B benchmarks/measure.py collect "$work" terminal variable combined --seed 55239 \
  --cpus "$1" "$2" "$3" "$4" --panels default fastbin --layouts 0 16 >"$out/allocator.csv"
python3 -B benchmarks/measure.py summarize "$out/allocator.csv" >"$out/allocator-summary.csv"
python3 -B benchmarks/measure.py report "$out/allocator-summary.csv" >"$out/conditions.md"
python3 -B benchmarks/factorial.py "$out/allocator.csv" >"$out/factorial.csv"
benchmarks/isolated_controls.sh collect "$work" "$1" "$out"
benchmarks/validate_builds.sh "$work" "$out" "$1" "$5"
tests/replay_evaluation.sh "$out"
echo "Results in $out"
