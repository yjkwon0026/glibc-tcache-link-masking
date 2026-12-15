#!/bin/bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
cd "$1"
lib="$PWD/field"
gcc-13 -std=c11 -g -O2 -Wall -Wextra -Werror -pthread -fno-builtin -DWORKERS=4 \
  "$here/threads.c" -o threads -Wl,--dynamic-linker="$lib/ld.so" -Wl,-rpath,"$lib"
env -i PATH=/usr/bin:/bin HOME="$HOME" REPORT="$PWD/singletons.csv" TCACHE_SLOT="${TCACHE_SLOT:-0}" \
  gdb -nx -q -batch -x "$here/verify.py" ./threads >gdb.log 2>&1 || {
    tail -10 gdb.log >&2; exit 1;
  }
cat singletons.csv
