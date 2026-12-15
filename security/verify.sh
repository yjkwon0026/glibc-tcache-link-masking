#!/usr/bin/env bash
# Recheck the proof bundle. Optionally retest the two extracted C implementations.
set -euo pipefail
if (( $# > 1 )); then
    echo "usage: $0 [path/to/glibc-2.39/malloc/malloc.c]" >&2
    exit 2
fi
here=$(realpath "$(dirname "$0")")
root=$(dirname "$here")
patchfile="$root/glibc-2.39-enhanced-safe-linking.patch"
hash=36a7fcbeb9f7e334817e384783ed489e7e5b8e935e3468e45f6cb62e8df056fa
printf '%s  %s\n' "$hash" "$patchfile" | sha256sum -c -
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
for tool in coqc coqchk z3 python3; do
    command -v "$tool" >/dev/null || { echo "missing $tool" >&2; exit 1; }
done
modules=(Security Ambiguity Sharp Sixteen Checks Observation Lists Trace Concrete Atomic Publication Adaptive)
for module in "${modules[@]}"; do cp "$here/$module.v" "$work/"; done
(
    cd "$work"
    for module in "${modules[@]}"; do
        coqc "$module.v" >> assumptions
    done
    for ((i=0; i<57; ++i)); do echo 'Closed under the global context'; done > expected
    diff -u expected assumptions
    coqchk -silent "${modules[@]}"
)
echo "PASS Coq kernel, 57 assumption checks and regression examples"
z3 "$here/terminal.smt2" > "$work/results"
for ((i=0; i<12; ++i)); do printf 'sat\nunsat\n'; done > "$work/expected"
diff -u "$work/expected" "$work/results"
echo "PASS Z3, 12 feasible premises and 12 proved properties"
python3 -B "$here/test_marginals.py"
python3 -B "$here/test_bounds.py"
python3 -B "$here/marginals.py"
python3 -B "$here/bounds.py"

if (( $# == 1 )); then
    cp -- "$1" "$work/base.c"
    grep '  base.c$' "$root/results/builds.sha256" | (cd "$work"; sha256sum -c -)
    patch --batch --fuzz=0 -o "$work/plaincombined.c" "$work/base.c" "$patchfile"
    cp "$work/plaincombined.c" "$work/combined.c"
    "$root/benchmarks/enable.sh" "$work/combined.c"
    grep -E '  (plaincombined|combined)\.c$' "$root/results/builds.sha256" |
        (cd "$work"; sha256sum -c -)
    "$root/tests/unit.sh" "$work" plaincombined combined
fi
