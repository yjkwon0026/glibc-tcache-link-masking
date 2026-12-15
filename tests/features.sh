#!/bin/bash
# Change ISA flags only on the extracted unit tests. The libc flags stay fixed.
set -euo pipefail
here=$(realpath "$(dirname "$0")")
work=$(realpath "$1")
testdir="$work/unit/plaincombined"
"$here/../benchmarks/enable.sh" --check
cd "$testdir"
cases=(counts links wider)
if grep -q '^tcache_put_impl (' helpers.h; then cases+=(refill); fi
for bmi in 0 1; do
  for bmi2 in 0 1; do
    flags=(-mno-bmi -mno-bmi2)
    if (( bmi )); then flags[0]=-mbmi; fi
    if (( bmi2 )); then flags[1]=-mbmi2; fi
    for dialect in att intel; do
      for name in "${cases[@]}"; do
        echo "BMI1=$bmi BMI2=$bmi2 $name $dialect"
        gcc -std=gnu11 -I. -Wall -Wextra -Werror -O2 -masm="$dialect" \
          "${flags[@]}" "$here/$name.c" -o check-flags
        ./check-flags
      done
    done
  done
done
for variant in plaincombined combined; do
  asm="$work/$variant/allocator.s"
  for symbol in _int_malloc _int_free __libc_malloc malloc_consolidate; do
    objdump -d -M intel --no-show-raw-insn --disassemble="$symbol" "$work/$variant/libc.so.6"
  done >"$asm"
  for inst in shrx andn blsr blsi; do
    n=$(grep -cw "$inst" "$asm" || :)
    echo "$variant $inst $n"
    if [[ $variant = plaincombined ]]; then
      [[ $n == 0 ]]
    elif [[ $inst = shrx ]]; then
      [[ $n -ge 6 ]]
    fi
  done
done
