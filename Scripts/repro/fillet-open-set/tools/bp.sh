#!/bin/bash
# bp.sh SRC.cxx SNAPDIR OUT : compile a probe against a variant snapshot that tools/matrix.py made (SNAPDIR holds lib/ and inc/)
set -e
src=$1; snap=$2; out=$3
libs=$(ls "$snap"/lib/libTK*.dylib | sed -E 's#.*/lib(TK[A-Za-z0-9]+)\..*#-l\1#' | sort -u | tr '\n' ' ')
clang++ -std=c++17 -Wno-deprecated-declarations -O1 -I"$snap/inc" "$src" -L"$snap/lib" -Wl,-rpath,"$snap/lib" $libs -o "$out"
