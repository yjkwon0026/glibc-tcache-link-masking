#!/usr/bin/env bash
# Usage: tests/compiler_matrix.sh WORK [gcc-13 clang-21 ...]
# WORK contains the two source files recorded in results/builds.sha256.
set -euo pipefail
[[ $# -ge 1 ]] || { echo "usage: $0 WORK [compiler ...]" >&2; exit 2; }
here=$(realpath "$(dirname "$0")")
work=$(realpath "$1")
shift
if (( $# == 0 )); then set -- gcc-12 gcc-13 gcc-15 clang-18 clang-21 clang-22; fi
"$here/../benchmarks/enable.sh" --check
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cd "$tmp"
cp "$work"/{plaincombined,combined}.c .
for v in plaincombined combined; do
    grep "  $v\.c$" "$here/../results/builds.sha256" | sha256sum -c -
done
z3 --version
objdump --version | head -n 1
python3 -B "$here/compiler_test.py" 2>&1
# Reuse the project's extraction and gcov gate in a scratch tree.
"$here/unit.sh" "$tmp" plaincombined combined >unit.log || { cat unit.log >&2; exit 1; }
echo "PASS extracted helper coverage gate and baseline tests"

run_cell() {
    local cc=$1 variant=$2 dialect=$3 dir="unit/$2" test result
    local flags=(-O2 -std=gnu11 -Wall -Wextra -Werror -masm="$dialect" -I"$dir")
    "$cc" "${flags[@]}" -c "$here/compiler_wrappers.c" -o wrappers.o
    objdump -d -M intel --no-show-raw-insn wrappers.o >wrappers.asm
    result=$(python3 -B "$here/compiler_check.py" wrappers.asm "$variant")
    for test in unit counts boundary refill links wider; do
        "$cc" "${flags[@]}" "$here/$test.c" -o check
        ./check >check.log
        grep -q '^PASS ' check.log
    done
    echo "PASS compiler=$cc variant=$variant dialect=$dialect $result tests=6"
}

for v in plaincombined combined; do
    grep '^  av->fastbin_shift = ' "$v.c" >"unit/$v/arena.h"
    [[ $(wc -l <"unit/$v/arena.h") == 1 ]]
done
for cc in "$@"; do
    "$cc" --version | head -n 1
    for v in plaincombined combined; do
        for dialect in att intel; do
            run_cell "$cc" "$v" "$dialect"
        done
    done
done
