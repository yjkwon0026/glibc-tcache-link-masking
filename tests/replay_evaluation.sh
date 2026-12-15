#!/usr/bin/env bash
# Recompute every published numerical summary and cross-check the app binaries.
set -euo pipefail
cd "$(dirname "$0")/.."
d=${1:-results/evaluation}
python3 -B security/information.py | cmp - "$d/information.csv"
python3 -B security/dispersion.py --replay "$d/dispersion.json" | cmp - "$d/dispersion.json"
python3 -B benchmarks/measure.py summarize "$d/allocator.csv" | cmp - "$d/allocator-summary.csv"
python3 -B benchmarks/measure.py report "$d/allocator-summary.csv" | cmp - "$d/conditions.md"
python3 -B benchmarks/factorial.py "$d/allocator.csv" | cmp - "$d/factorial.csv"
for band in tcache refill fastbin; do
  benchmarks/isolated_controls.sh summarize "$band" "$d/$band-raw.csv" | cmp - "$d/$band-summary.csv"
done
# The supplementary profile runs separately from the timed benchmark.
if [[ $# == 0 || -e "$d/app-share-raw.csv" || -e "$d/app-share.csv" ]]; then
  python3 -B benchmarks/app_share.py --replay "$d/app-share-raw.csv" | cmp - "$d/app-share.csv"
  echo "PASS stock application profiles"
fi
for meta in "$d"/app-*.json; do
  python3 -B benchmarks/applications.py summarize "${meta%.json}.csv" | cmp - "${meta%.json}-summary.csv"
done
python3 -B - "$d" <<'PY'
from pathlib import Path
import csv, json, sys
root = Path(sys.argv[1])
hashes = {key: sha for sha, key in (s.split() for s in (root / 'builds.sha256').read_text().splitlines())}
manifests = sorted(root.glob("app-*.json"))
if len(manifests) != 2:
    raise ValueError("expected two application manifests")
for path in manifests:
    meta = json.loads(path.read_text())
    with path.with_suffix('.csv').open(newline='') as f:
        first = next(csv.DictReader(f))
    for key in ('blocks', 'seed', 'cpu'):
        if int(first[key]) != meta[key]:
            raise ValueError(key)
    if (first['variants'].split() != meta['variants'] or
            set(meta['variants']) != set(meta['libraries']) or
            path.stem != f"app-{meta['cpu']}"):
        raise ValueError("inconsistent application metadata")
    for name, files in meta['libraries'].items():
        for file in ('ld.so', 'libc.so.6'):
            if files[file] != hashes[f"{name}/{file}"]:
                raise ValueError("library hash mismatch")
if len({json.dumps(json.loads(p.read_text())['applications'], sort_keys=True) for p in manifests}) != 1:
    raise ValueError("workload changed")
PY
echo "PASS information, dispersion, allocator, factorial, three isolated panels, both application panels and manifests"
