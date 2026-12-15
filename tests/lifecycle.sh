#!/bin/bash
# Exercise a private glibc with its matching dynamic loader.
set -euo pipefail
[[ $# -gt 0 ]] || { echo "usage: $0 WORK [VARIANT ...]" >&2; exit 2; }
here=$(realpath "$(dirname "$0")")
work=$(realpath "$1")
shift
if [[ $# -eq 0 ]]; then set -- base; fi
gcc-13 -std=c11 -O2 -Wall -Wextra -Werror -pthread -fno-builtin \
  "$here/lifecycle.c" -o "$work/lifecycle"
for variant in "$@"; do
  [[ $variant =~ ^[[:alnum:]_][[:alnum:]_-]*$ ]] || exit 2
  lib="$work/$variant"
  for arenas in 1 4; do
    for depth in 0 1 7 8; do
      opts="glibc.malloc.tcache_count=$depth:glibc.malloc.arena_max=$arenas"
      timeout -k 2s 25s env -i GLIBC_TUNABLES="$opts" "$lib/ld.so" \
        --library-path "$lib" "$work/lifecycle" "$depth" "$arenas"
      echo "PASS $variant tcache_count=$depth arena_max=$arenas"
    done
  done
done
