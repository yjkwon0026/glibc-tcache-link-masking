#!/bin/bash
# Run only against the private, unstripped x86-64 builds from reproduce.sh.
set -euo pipefail
cd "$1"
for v in base reset plaincombined combined; do
  echo "$v"
  gdb -nx -batch -ex "file $v/libc.so.6" \
    -ex 'printf "malloc_state size=%zu, fastbinsY offset=%lu, malloc_chunk=%zu, tcache=%zu\n", sizeof(struct malloc_state), (unsigned long)&((struct malloc_state *)0)->fastbinsY, sizeof(struct malloc_chunk), sizeof(tcache_perthread_struct)' \
    2>&1 | grep '^malloc_state size='
done
