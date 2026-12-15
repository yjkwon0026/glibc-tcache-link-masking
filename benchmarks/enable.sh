#!/bin/bash
# Enable the BMI fast paths only in private copies used by the benchmark.
set -euo pipefail
[[ $# == 1 ]] || { echo "usage: $0 --check | malloc.c" >&2; exit 2; }
if [[ $(uname -m) != x86_64 ]] || ! awk '
    /^flags[[:space:]]*:/ {
        seen++
        if ($0 !~ / bmi1( |$)/ || $0 !~ / bmi2( |$)/) bad=1
    }
    END {exit (!seen || bad)}' /proc/cpuinfo; then
  echo "The benchmark requires BMI1 and BMI2 on all CPUs." >&2
  exit 1
fi
[[ $1 == --check ]] && exit 0

grep -q 'defined TCACHE_USE_BMI1' "$1"
if grep -qE '^#define (TCACHE_USE_SHRX|SAFE_LINK_USE_SHRX|TCACHE_USE_BMI1) ' "$1"; then
  echo "The benchmark options are already enabled." >&2
  exit 2
fi
if grep -q 'defined SAFE_LINK_USE_SHRX' "$1"; then
  sed -i '/^\/\* Shared link mask\.  \*\//a #define SAFE_LINK_USE_SHRX 1\n#define TCACHE_USE_BMI1 1' "$1"
  grep -q '^#define SAFE_LINK_USE_SHRX 1$' "$1"
else
  grep -q 'defined TCACHE_USE_SHRX' "$1"
  sed -i '/^#define TCACHE_SHIFT(slot)/a #define TCACHE_USE_SHRX 1\n#define TCACHE_USE_BMI1 1' "$1"
  grep -q '^#define TCACHE_USE_SHRX 1$' "$1"
fi
grep -q '^#define TCACHE_USE_BMI1 1$' "$1"
