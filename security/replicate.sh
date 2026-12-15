#!/usr/bin/env bash
# Run the existing passive validation fixtures on the two archived builds.
set -euo pipefail
if (( $# != 2 )); then
    echo "usage: $0 BUILD_ROOT NEW_OUTPUT_DIRECTORY" >&2
    exit 2
fi
here=$(realpath "$(dirname "$0")")
build=$(realpath "$1")
root=$(dirname "$here")
grep -E '  (plaincombined|combined)/(libc\.so\.6|ld\.so)$' "$root/results/builds.sha256" |
    (cd "$build" && sha256sum -c -)
"$root/benchmarks/enable.sh" --check
mkdir -- "$2"
out=$(realpath "$2")
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
for variant in plaincombined combined; do
    ln -s "$build/$variant" "$work/$variant"
    mkdir "$work/check-$variant"
    ln -s "$build/$variant" "$work/check-$variant/field"
done
for batch in {1..8}; do
    variants=(plaincombined combined)
    if (( batch % 2 == 0 )); then variants=(combined plaincombined); fi
    for variant in "${variants[@]}"; do
        echo "Batch $batch/8 $variant"
        TCACHE_SLOT=0 "$root/tests/verify.sh" "$work/check-$variant" > "$work/t.csv"
        TERMINAL_TAG=15 "$root/tests/inspect.sh" "$work" "$variant" 128 > "$work/f.csv"
        mv "$work/t.csv" "$out/singletons-$variant-$batch.csv"
        mv "$work/f.csv" "$out/inspect-$variant-$batch.csv"
    done
done
