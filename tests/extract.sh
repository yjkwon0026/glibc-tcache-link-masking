#!/bin/bash
# Keep the test interface compatible with the indexed tail-table pilots.
set -euo pipefail
if grep -q '^safe_link_mask (' "$1"; then
  sed -n '/^\/\* Shared link mask\.  \*\//,/^#define REVEAL_PTR(/p' "$1"
fi
sed -n '/^\/\* Fastbin link helpers\.  \*\//,/^\/\* End fastbin link helpers\.  \*\//p' "$1"
if grep -q '^fastbin_next (mstate av, mchunkptr raw)' "$1"; then
  echo '#define fastbin_next(av, i, top) fastbin_next ((av), (top))'
  echo '#define fastbin_link(av, i, p, old) fastbin_link ((av), (p), (old))'
  echo '#define TERMINAL_MINUS_ONE 1'
fi
if grep -q '^fastbin_next (unsigned int shift, mchunkptr raw)' "$1"; then
  echo '#define fastbin_next(av, i, top) fastbin_next ((av)->fastbin_shift, (top))'
  echo '#define fastbin_link(av, i, p, old) fastbin_link ((av), (p), (old))'
  echo '#define TERMINAL_MINUS_ONE 1'
fi
if grep -q '^fastbin_is_head (' "$1"; then
  echo '#define CHECK_FASTBIN_HEAD 1'
fi
if grep -q '^fastbin_misaligned (' "$1"; then
  echo '#define TERMINAL_PLUS_MASK 1'
fi
