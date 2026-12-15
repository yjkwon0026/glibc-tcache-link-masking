#!/bin/bash
# Generate the two research controls in a private benchmark directory.
# Run before building glibc. The original patch and inputs stay unchanged.
set -euo pipefail
[[ $# == 1 ]] || { echo "usage: $0 WORK" >&2; exit 2; }
here=$(realpath "$(dirname "$0")")
cd -- "$1"
for file in variable.c terminal.c; do
  if [[ -e $file || -L $file ]]; then
    echo "Refusing to overwrite $file" >&2
    exit 1
  fi
done
grep -E '  (base|plaincombined|combined)\.c$' "$here/../results/builds.sha256" | sha256sum -c -
scratch=$(mktemp -d .controls.XXXXXXXX)
trap 'rm -rf -- "$scratch"' EXIT
patch --batch --fuzz=0 -o "$scratch/terminal.c" combined.c "$here/controls/terminal.patch"
patch --batch --fuzz=0 -o "$scratch/variable.c" base.c "$here/controls/variable.patch"
for file in variable.c terminal.c; do
  ln -T "$scratch/$file" "$file"
done
