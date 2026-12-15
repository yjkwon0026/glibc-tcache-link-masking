#!/bin/bash
# Passive, matching-loader inspection. Keep private GDB output out of reports.
set -euo pipefail
[[ $# == 2 || $# == 3 ]] || { echo "usage: $0 WORK VARIANT [RUNS]" >&2; exit 2; }
here=$(realpath "$(dirname "$0")")
work=$(realpath "$1")
variant=$2
runs=${3:-8}
[[ $variant =~ ^[[:alnum:]_][[:alnum:]_-]*$ && $runs =~ ^[1-9][0-9]{0,2}$ ]] || exit 2
lib="$work/$variant"
[[ -x $lib/ld.so && -r $lib/libc.so.6 ]] || { echo "Missing private loader or libc" >&2; exit 2; }
tmp=$(mktemp -d "$work/inspect.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
gcc-13 -std=c11 -O0 -g -Wall -Wextra -Werror -pthread -fno-builtin \
  "$here/inspect.c" -o "$tmp/fixture" -Wl,--dynamic-linker="$lib/ld.so" -Wl,-rpath,"$lib"
timeout -k 3s 120s env -i PATH=/usr/bin:/bin HOME="$HOME" TERMINAL_TAG="${TERMINAL_TAG:--1}" RUNS="$runs" REPORT="$tmp/result.csv" \
  gdb -nx -q -batch -x "$here/inspect_gdb.py" "$tmp/fixture" >"$tmp/gdb.log" 2>&1 || {
    grep -m1 '^verification failed:' "$tmp/gdb.log" >&2 || echo 'GDB inspection failed' >&2
    exit 1
  }
cat "$tmp/result.csv"
