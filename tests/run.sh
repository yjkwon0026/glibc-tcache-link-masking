#!/usr/bin/env bash
# Test a local x86-64 build without installing it or replacing the host libc.
set -euo pipefail
build=$(realpath "${1:?Pass the glibc build directory}")
src=$(dirname "$(realpath "$0")")
test -x "$build/elf/ld.so" && test -f "$build/libc.so" || {
  echo 'Expected elf/ld.so and libc.so in the glibc build directory' >&2
  exit 1
}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ulimit -c 0
ln -s "$build/libc.so" "$tmp/libc.so.6"
flags=(-std=c11 -O2 -fno-builtin -Wall -Wextra -Werror)
gcc "${flags[@]}" -pthread "$src/lifecycle.c" -o "$tmp/lifecycle"
gcc "${flags[@]}" "$src/sorted.c" -o "$tmp/sorted"
run_test() {
  env -i PATH=/usr/bin:/bin GLIBC_TUNABLES="$1" "$build/elf/ld.so" \
    --library-path "$tmp:$build" "${@:2}"
}
for count in default 0 1 7 16 65535; do
  for limit in default 2097152 4194280; do
    settings=''
    if [[ $count != default ]]; then settings=glibc.malloc.tcache_count=$count; fi
    if [[ $limit != default ]]; then settings=${settings:+$settings:}glibc.malloc.tcache_max=$limit; fi
    run_test "$settings" "$tmp/lifecycle"
    echo "PASS lifecycle count=$count max=$limit"
  done
done
for shift in {10..21}; do
  run_test glibc.malloc.tcache_max=4194280:glibc.malloc.tcache_count=16 "$tmp/sorted" "$shift"
  echo "PASS sorted bin=$((shift+54))"
done
