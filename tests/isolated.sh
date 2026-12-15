#!/bin/bash
# Extract the same tcache helpers as the unit test, plus stock safe-linking.
set -euo pipefail
here=$(realpath "$(dirname "$0")")
work=$(realpath "$1")
shift
cd "$work"
mkdir -p model
flags=(-std=gnu11 -O2 -Wall -Wextra -Werror)
gcc "${flags[@]}" -c "$here/driver.c" -o model/driver.o
for v in "$@"; do
  dir=model/$v
  mkdir -p "$dir"
  sed -n '
    /^#define PROTECT_PTR(/,/^#define REVEAL_PTR(/p
    /^typedef struct tcache_entry$/,/^} tcache_perthread_struct;/p
    /^static __thread tcache_perthread_struct /p
    /^static uintptr_t tcache_key;/p
    /^#define TCACHE_SHIFT(/,/^#define TCACHE_REVEAL(/p
    /^\/\* Caller must ensure that we know tc_idx is valid and there.s room/,/^tcache_thread_shutdown (void)/p
  ' "$v.c" | head -n -2 >"$dir/helpers.h"
  gcc "${flags[@]}" -I"$dir" -c "$here/model.c" -o "$dir/model.o"
  gcc model/driver.o "$dir/model.o" -o "$dir/run"
  objdump -d --no-show-raw-insn "$dir/model.o" >"$dir/model.asm"
done
