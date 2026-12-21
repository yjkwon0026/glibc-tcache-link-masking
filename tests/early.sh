#!/usr/bin/env bash
# Exercise early dynamic allocations and libc initialization in another namespace.
set -euo pipefail
build=$(realpath "${1:?Pass the glibc build directory}")
src=$(dirname "$(realpath "$0")")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ulimit -c 0
gcc -O2 -Wall -Werror -fno-builtin "$src/early.c" -ldl -o "$tmp/early"
for count in default 0 1 65535; do
  for limit in default 2097152; do
    settings=''
    if [[ $count != default ]]; then settings=glibc.malloc.tcache_count=$count; fi
    if [[ $limit != default ]]; then settings=${settings:+$settings:}glibc.malloc.tcache_max=$limit; fi
    env -i GLIBC_TUNABLES="$settings" "$build/elf/ld.so" --inhibit-cache \
      --library-path "$build" "$tmp/early" "$build/libc.so.6"
    echo "PASS preinit, constructor, main and dlmopen count=$count max=$limit"
  done
done
