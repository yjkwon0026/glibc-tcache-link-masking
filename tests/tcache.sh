#!/bin/bash
# Run after unit.sh WORK combined. An optional run isolates the fastbin refill selector.
set -euo pipefail
[[ $# == 2 || ( $# == 3 && $3 == refill ) ]] || { echo "usage: $0 WORK CPU [refill]" >&2; exit 2; }
here=$(realpath "$(dirname "$0")")
work=$(realpath "$1")
header="$work/unit/combined/helpers.h"
if [[ ! -s $header || $work/combined.c -nt $header ]]; then
  echo "Run unit.sh WORK combined on the current source first" >&2
  exit 1
fi
case ${3:-normal} in
  normal) folder=tcache-operations ;;
  refill) folder=refill-operations ;;
esac
mkdir -p "$work/$folder"
cd "$work/$folder"
cp "$work"/{base,reset}.c .
"$here/isolated.sh" "$PWD" base reset

# Reuse the verified combined helpers and exactly the same driver.o and flags.
dir=model/combined
mkdir -p "$dir"
cp "$header" "$dir/helpers.h"
src="$here/model.c"
if [[ $folder == refill-operations ]]; then
  grep -q '^tcache_put_impl (' "$header"
  sed 's/tcache_put (entry, bin);/tcache_put_impl (entry, bin, 1);/' "$src" >refill-model.c
  grep -q 'tcache_put_impl (entry, bin, 1);' refill-model.c
  src=refill-model.c
fi
gcc -std=gnu11 -O2 -Wall -Wextra -Werror -I"$dir" -c "$src" -o "$dir/model.o"
gcc model/driver.o "$dir/model.o" -o "$dir/run"
objdump -d --no-show-raw-insn "$dir/model.o" >"$dir/model.asm"
python3 -I -B "$here/tcache.py" "$2" | tee summary.csv
