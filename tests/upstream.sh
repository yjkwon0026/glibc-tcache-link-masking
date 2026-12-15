#!/bin/bash
# Use a configured glibc build tree and each candidate's own loader.
set -euo pipefail
work=$(realpath "$1")
tree=$(realpath "$2")
shift 2
src=$tree/glibc-2.39
build=$tree/build
cd "$work"
tests=(tst-free-errno tst-malloc tst-calloc tst-realloc tst-posix_memalign
       tst-memalign tst-malloc-thread-exit)
if [[ ${CHECK_TRAVERSAL:-0} == 1 ]]; then
  tests+=(tst-memalign-2 tst-memalign-3 tst-tcfree1 tst-tcfree2 tst-tcfree3
          tst-malloc-tcache-leak)
fi
make -r -C "$src/support" objdir="$build" -j"${JOBS:-12}" \
  "$build/support/libsupport_nonshared.a" >support.log 2>&1
if [[ ! -e $build/libc.so.6 ]]; then ln -s libc.so "$build/libc.so.6"; fi
make -r -C "$src/malloc" objdir="$build" -j"${JOBS:-12}" \
  "${tests[@]/#/$build/malloc/}" >upstream-build.log 2>&1
for v in "$@"; do
  for name in "${tests[@]}"; do
    env -i PATH=/usr/bin:/bin "$work/$v/ld.so" --library-path "$work/$v" \
      "$build/malloc/$name" >"$work/$v-$name.log" 2>&1
    echo "PASS $v $name"
  done
done
