#!/bin/bash
# inside the container, after the OCCT build: compile the same probe source that was used on macOS
set -e
LIBDIR=$(dirname $(find /build -name 'libTKernel.so*' | head -1))
INC=/build/include/opencascade
test -d $INC
LIBS=$(ls $LIBDIR/libTK*.so | sed -E 's#.*/lib(TK[A-Za-z0-9]+)\.so#-l\1#' | sort -u | tr '\n' ' ')
clang++ -std=c++17 -Wno-deprecated-declarations -O1 -I$INC /work/shift1824.cxx -L$LIBDIR -Wl,-rpath,$LIBDIR $LIBS -o /work/shift1824_linux
echo "probe built, libs: $LIBDIR"
