#!/bin/bash
# Build one driver and separately compiled link kernels. Run links.sh first.
set -euo pipefail
here=$(realpath "$(dirname "$0")")
if (( $# < 2 )); then
  echo "usage: $0 WORK candidate [candidate ...]" >&2
  exit 2
fi
cd "$1"
shift
mkdir -p operation
# Keep the same structure and field width across all translation units.
shift_type() {
  sed -nE 's/^  (unsigned int|uint8_t|uint16_t) fastbin_shift;.*/\1/p' "$1.c"
}
for name; do [[ $name =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ ]] || exit 2; done
width=$(shift_type "$1")
[[ -n $width ]] || { echo "missing shift type" >&2; exit 1; }
for name; do
  [[ $(shift_type "$name") == "$width" ]] || { echo "incompatible shift types" >&2; exit 1; }
done
flags=(-std=gnu11 -O2 -Wall -Wextra -Werror "-DFASTBIN_SHIFT_TYPE=$width")
objects=()
declare -A seen
for variant in base reset "$@"; do
  [[ $variant =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ && ! -v seen[$variant] ]] || exit 2
  seen[$variant]=1
  dir="operation/$variant"
  mkdir -p "$dir"
  options=()
  if [[ $variant = base || $variant = reset ]]; then
    sed -n '/^#define PROTECT_PTR(/,/^#define REVEAL_PTR(/p' "$variant.c" >"$dir/links.h"
    grep -q '^#define REVEAL_PTR(' "$dir/links.h"
    options+=(-DSTOCK)
  else
    source="helpers/$variant/links.h"
    "$here/extract.sh" "$variant.c" |
      cmp - "$source" || { echo "run links.sh for $variant first" >&2; exit 1; }
    cp "$source" "$dir/links.h"
    if grep -q 'av->fastbin_tail' "$source"; then
      options+=(-DCLEAR_TAIL)
    fi
  fi
  i=${#objects[@]}
  gcc "${flags[@]}" "${options[@]}" -I"$dir" -DPUT=put_"$i" -DGET=get_"$i" \
      -c "$here/operation.c" -o "$dir/kernel.o"
  objdump -d --no-show-raw-insn "$dir/kernel.o" >"$dir/kernel.asm"
  objects+=("$dir/kernel.o")
  printf 'MODEL(%d, "%s")\n' "$i" "$variant"
done > operation/models.h
cmp operation/{base,reset}/links.h
gcc "${flags[@]}" -DDRIVER -Ioperation "$here/operation.c" "${objects[@]}" -o operation/run
operation/run --check
