#!/bin/bash
# Test the inline code extracted from the two combined builds.
set -euo pipefail
here=$(realpath "$(dirname "$0")")
work=$(realpath "$1")
shift
for v; do
  echo "Testing $v"
  src="$work/$v.c"
  dir="$work/unit/$v"
  mkdir -p "$dir"
  cd "$dir"
  "$here/extract.sh" "$src" >links.h
  sed -n '/^\/\* Shared link mask\.  \*\//,/^#define REVEAL_PTR(/p;
    /^typedef struct tcache_entry$/,/^} tcache_perthread_struct;/p;
    /^static __thread tcache_perthread_struct /p;
    /^#define TCACHE_SHIFT(/,/^static uintptr_t tcache_key;/p;
    /^\/\* Caller must ensure that we know tc_idx is valid and there.s room/,/^tcache_thread_shutdown (void)/p' "$src" |
    head -n -2 > helpers.h
  if grep -q '^tcache_put_link (uintptr_t link, uint16_t count, int refill)' helpers.h; then
    echo '#define TCACHE_TEST_REFILL 1' >>helpers.h
  fi
  for test in "$here/unit.c" "$here/links.c"; do
    binary=$(basename "$test" .c)
    rm -f -- "$binary.gcda"
    gcc-13 -std=gnu11 -O0 -Wall -Wextra -Werror -I. --coverage -c "$test"
    gcc-13 --coverage "$binary.o" -o "$binary"
    "./$binary"
    gcov-13 -b "$binary.o"
  done
  for header in links.h helpers.h; do
    awk '/^ *[-#0-9]+: *[0-9]+:/ && $1 != "-:" {n++; if ($1 ~ /^[0-9]/) hits++}
         END {print FILENAME, hits "/" n;exit !(n && hits/n >= 0.8)}' "$header.gcov"
  done
  for dialect in att intel; do
    gcc -std=gnu11 -O2 -Wall -Wextra -Werror -I. -masm="$dialect" "$here/boundary.c" -o boundary
    ./boundary
    gcc -std=gnu11 -O2 -Wall -Wextra -Werror -masm="$dialect" -I. "$here/counts.c" -o counts
    ./counts
    if grep -q '^tcache_put_impl (' helpers.h; then
      gcc -std=gnu11 -O2 -Wall -Wextra -Werror -masm="$dialect" -I. "$here/refill.c" -o refill
      ./refill
    fi
  done
done
