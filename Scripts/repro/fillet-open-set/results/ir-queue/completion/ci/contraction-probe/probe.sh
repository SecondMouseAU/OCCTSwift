#!/bin/bash
# prints, per compiler, the instruction that implements a*b+c at -O2 on this machine
for cc in "$@"; do
  command -v $cc >/dev/null || { echo "  $cc: not installed"; continue; }
  v=$($cc --version | head -1)
  asm=$($cc -O2 -S -o - "$(dirname "$0")/f.c" 2>/dev/null | grep -E '^\s+(fmadd|fmul|fmla|vfmadd|mulsd|fnmsub|fmsub)' | awk '{print $1}' | paste -sd, -)
  echo "  $v -> $asm"
done
