#!/usr/bin/env bash
# Verify the sources and binaries before launching the real applications.
set -euo pipefail
[[ $# == 4 ]] || { echo "usage: $0 WORK OUTPUT CPU OTHER_CPU" >&2; exit 2; }
work=$(realpath "$1")
out=$(realpath "$2")
cd "$(dirname "$0")/.."
variants=(base reset terminal variable plaincombined combined)
(cd "$work"; sha256sum -c --quiet "$out/builds.sha256")
for cpu in "$3" "$4"; do
  [[ $cpu =~ ^[0-9]+$ && ! -e "$out/app-$cpu.csv" ]] || exit 2
done
[[ $3 != "$4" ]] || exit 2
{
  uname -srmo
  grep -m1 'model name' /proc/cpuinfo
  gcc --version | sed -n 1p
  gcc-13 --version | sed -n 1p
  coqc --version
  z3 --version
  python3 --version
  for group in cpu_core cpu_atom; do
    if [[ -r /sys/devices/$group/cpus ]]; then
      echo "$group $(cat "/sys/devices/$group/cpus")"
    fi
  done
} >"$out/environment.log"
security/verify.sh "$work/base.c" 2>&1 | sed -E "s|$PWD/||g; s#/[^ ]*/(base\.c|plaincombined\.c|combined\.c)#\1#g" >"$out/proofs.log"
tests/features.sh "$work" >"$out/features.log"
tests/abi.sh "$work" >"$out/abi.log"
tests/evaluation_assembly.sh "$work" >"$out/assembly.csv"
for cpu in "$3" "$4"; do
  taskset -c "$cpu" tests/compiler_matrix.sh "$work" >"$out/compiler-$cpu.log" 2>&1
  [[ $(grep -c '^PASS compiler=.*z3=6 tests=6$' "$out/compiler-$cpu.log") == 24 ]]
  taskset -c "$cpu" tests/lifecycle.sh "$work" "${variants[@]}" >"$out/lifecycle-$cpu.log"
done
for cpu in "$3" "$4"; do
  python3 -B benchmarks/applications.py collect --work "$work" --cpu "$cpu" \
    --manifest "$out/app-$cpu.json" --variants "${variants[@]}" >"$out/app-$cpu.csv"
  python3 -B benchmarks/applications.py summarize "$out/app-$cpu.csv" >"$out/app-$cpu-summary.csv"
done
