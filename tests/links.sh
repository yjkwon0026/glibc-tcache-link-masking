#!/bin/bash
set -euo pipefail
here=$(realpath "$(dirname "$0")")
cd "$1"
shift
for v in "$@"; do
  d="helpers/$v"
  mkdir -p "$d"
  "$here/extract.sh" "$v.c" >"$d/links.h"
  grep -q 'fastbin_next (' "$d/links.h" || { echo "$v missing terminal helper" >&2;exit 1; }
  for dialect in att intel; do
    gcc -std=gnu11 -O2 -Wall -Wextra -Werror -masm="$dialect" -I"$d" "$here/links.c" -o "$d/check-$dialect"
    "$d/check-$dialect"
  done
done
