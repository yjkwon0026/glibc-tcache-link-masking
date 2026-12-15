#!/bin/bash
# Build live-object controls with the existing drivers and unchanged timing loops.
# prepare WORK    requires controls.sh output and the standard benchmark sources
# collect WORK CPU OUT    runs all three panels and writes CSVs into OUT
# summarize {tcache|refill|fastbin} RAW    validates and replays one CSV
set -euo pipefail
here=$(realpath "$(dirname "$0")")
tests=$here/../tests
variants=(base reset terminal variable combined)
flags=(-std=gnu11 -O2 -Wall -Wextra -Werror)

# Include exactly one implementation of the mask and its supporting macros.
extract_mask() {
  case $1 in
    terminal) sed -n '/^#define TCACHE_USE_BMI1 /,/^#define REVEAL_PTR(/p' "$work/$1.c" ;;
    variable|combined) sed -n '/^\/\* Shared link mask\./,/^#define REVEAL_PTR(/p' "$work/$1.c" ;;
    base|reset) sed -n '/^#define PROTECT_PTR(/,/^#define REVEAL_PTR(/p' "$work/$1.c" ;;
  esac
}

# Exercise the entire count domain with normal live entries. Stock and
# variable encode the null successor. Only variable/reset/combined cache s.
check_counts() {
  local dir=$1 name=$2
  local edits=('s/PASS 16 shifts/PASS supplied selectors/')
  case $name in
    base|variable) edits+=('/A different terminal word/d' '/entries\[0\].next =/d') ;;
  esac
  case $name in
    base|terminal) edits+=('s/cache.shift = s;/((void) s);/' 's/cache.shift/12/g') ;;
  esac
  case $name in
    base) edits+=('s/)) : 0;/)) : ((uintptr_t)\&e->next >> 12);/') ;;
    variable) edits+=('s/)) : 0;/)) : ((uintptr_t)\&e->next >> cache.shift);/') ;;
  esac
  printf '%s\n' "${edits[@]}" >"$dir/check.sed"
  sed -f "$dir/check.sed" "$tests/boundary.c" >"$dir/check.c"
  gcc "${flags[@]}" "$dir/check.c" -o "$dir/check"
  "$dir/check"
}

prepare_tcache() {
  gcc "${flags[@]}" -c "$tests/driver.c" -o driver.o
  sed 's/tcache_put (entry, bin);/tcache_put_impl (entry, bin, 1);/' "$tests/model.c" >refill.c
  grep -q 'tcache_put_impl (entry, bin, 1)' refill.c
  local name dir panel model source
  for name in "${variants[@]}"; do
    dir=headers/$name
    mkdir -p "$dir"
    extract_mask "$name" >"$dir/helpers.h"
    sed -n '
      /^typedef struct tcache_entry$/,/^} tcache_perthread_struct;/p
      /^static __thread tcache_perthread_struct /,/^static uintptr_t tcache_key;/p
      /^\/\* Caller must ensure that we know tc_idx is valid and there.s room/,/^tcache_thread_shutdown (void)/p
    ' "$work/$name.c" | head -n -2 >>"$dir/helpers.h"
    check_counts "$dir" "$name"
    for panel in tcache refill; do
      model=$panel/model/$name
      mkdir -p "$model"
      source=$tests/model.c
      if [[ $panel = refill && ( $name = terminal || $name = combined ) ]]; then
        source=refill.c
      fi
      gcc "${flags[@]}" -I"$dir" -c "$source" -o "$model/model.o"
      gcc driver.o "$model/model.o" -o "$model/run"
      objdump -d --no-show-raw-insn "$model/model.o" >"$model/model.asm"
    done
  done
}

# Use the exact link expressions for the variable-shift version of the stock
# push/pop path. The stock versions have identical fastbin kernels.
fastbin_header() {
  local name=$1
  extract_mask "$name"
  case $name in
    variable)
      grep -qF 'p->fd = PROTECT_PTR (&p->fd, old, av->fastbin_shift);' "$work/$name.c"
      grep -qF 'REVEAL_PTR (victim->fd, av->fastbin_shift)' "$work/$name.c"
      cat <<'HEADER'
static inline mchunkptr
fastbin_link (mstate av, unsigned int idx, mchunkptr p, mchunkptr old)
{
  (void) idx;
  p->fd = PROTECT_PTR (&p->fd, old, av->fastbin_shift);
  return p;
}
#define fastbin_next(av, idx, raw) REVEAL_PTR ((raw)->fd, av->fastbin_shift)
#define fastbin_ptr(raw) (raw)
HEADER
      ;;
    terminal|combined)
      sed -n '/^\/\* Fastbin link helpers\./,/^\/\* End fastbin link helpers\./p' "$work/$name.c"
      echo '#define fastbin_next(av, i, top) fastbin_next ((av), (top))'
      echo '#define fastbin_link(av, i, p, old) fastbin_link ((av), (p), (old))'
      ;;
  esac
}

prepare_fastbin() {
  mkdir operation
  local name dir objects=() options=()
  for name in "${variants[@]}"; do
    dir=operation/$name
    mkdir "$dir"
    fastbin_header "$name" >"$dir/links.h"
    options=()
    if [[ $name = base || $name = reset ]]; then options+=(-DSTOCK); fi
    local i=${#objects[@]}
    gcc "${flags[@]}" "${options[@]}" -I"$dir" -DPUT=put_"$i" -DGET=get_"$i" \
      -c "$tests/operation.c" -o "$dir/kernel.o"
    objdump -d --no-show-raw-insn "$dir/kernel.o" >"$dir/kernel.asm"
    objects+=("$dir/kernel.o")
    printf 'MODEL(%d, "%s")\n' "$i" "$name"
  done >operation/models.h
  # Adapt only the validation of the tail in the existing fastbin driver.
  sed 's/unsigned pairs, int stock/unsigned pairs, const char *name/
       s/stock ? (uintptr_t) tail >> 12 : 0/!strcmp (name, "variable") ? (uintptr_t) tail >> (12 + i) : (!strcmp (name, "base") || !strcmp (name, "reset")) ? (uintptr_t) tail >> 12 : 0/
       s/verify (pairs, id < 2)/verify (pairs, m->name)/g' "$tests/operation.c" >operation/run.c
  grep -q 'strcmp (name, "variable")' operation/run.c
  gcc "${flags[@]}" -DDRIVER operation/run.c "${objects[@]}" -o operation/run
  operation/run --check
}

# Extend the model list and generate all pairwise contrasts. The original
# Python scheduling, duration checks and confidence intervals are unchanged.
prepare_replay() {
  replay=$(mktemp -d)
  trap 'rm -rf -- "$replay"' EXIT
  mkdir "$replay/tests"
  ln -s "$here" "$replay/benchmarks"
  sed "s/^VARIANTS = .*/VARIANTS = (*REFS, 'terminal', 'variable', 'combined')/
       s/REFS\[:i\]/VARIANTS[:i]/" "$tests/tcache.py" >"$replay/tests/tcache.py"
  sed 's/REFS\[:i\]/variants[:i]/' "$tests/operation.py" >"$replay/tests/fastbin.py"
}

collect() {
  local cpu=$1 out=$2 panel
  mkdir -p "$out"
  local file
  for file in "$out"/{tcache,refill,fastbin}-{raw,summary}.csv; do
    if [[ -e $file || -L $file ]]; then
      echo "Refusing to overwrite $file" >&2
      exit 1
    fi
  done
  prepare_replay
  for panel in tcache refill; do
    (cd "$panel"; python3 -I -B "$replay/tests/tcache.py" "$cpu" >"$out/$panel-summary.csv")
    cp "$panel/raw.csv" "$out/$panel-raw.csv"
  done
  python3 -I -B "$replay/tests/fastbin.py" "$PWD" --cpu "$cpu" >"$out/fastbin-raw.csv"
  python3 -I -B "$replay/tests/fastbin.py" --summarize "$out/fastbin-raw.csv" >"$out/fastbin-summary.csv"
}

case "${1:-}" in
  prepare)
    [[ $# == 2 ]] || exit 2
    "$here/enable.sh" --check
    work=$(realpath "$2")
    mkdir "$work/isolated-controls"
    cd "$work/isolated-controls"
    prepare_tcache
    prepare_fastbin
    ;;
  collect)
    [[ $# == 4 ]] || exit 2
    out=$(realpath -m "$4")
    cd "$2/isolated-controls"
    collect "$3" "$out"
    ;;
  summarize)
    [[ $# == 3 ]] || exit 2
    case $2 in
      tcache|refill) panel=tcache ;;
      fastbin) panel=fastbin ;;
      *) exit 2 ;;
    esac
    prepare_replay
    python3 -I -B "$replay/tests/$panel.py" --summarize "$3"
    ;;
  *) echo "See usage in $0" >&2; exit 2 ;;
esac
