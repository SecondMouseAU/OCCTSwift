#!/bin/bash
# runs inside the container: configure and build the toolkits the fillet probe needs, with clang, Release -O3
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq clang cmake ninja-build python3 g++ ca-certificates >/dev/null
mkdir -p /build && cd /build
CC=clang CXX=clang++ cmake -G Ninja /src -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_FLAGS_RELEASE="-O3 -DNDEBUG" \
  -DBUILD_LIBRARY_TYPE=Shared -DBUILD_CPP_STANDARD=C++17 \
  -DBUILD_MODULE_ApplicationFramework=OFF -DBUILD_MODULE_DataExchange=OFF -DBUILD_MODULE_Draw=OFF -DBUILD_MODULE_Visualization=OFF \
  -DBUILD_USE_PCH=OFF -DBUILD_GTEST=OFF -DUSE_TBB=OFF -DUSE_TCL=OFF -DBUILD_DOC_Overview=OFF
echo "CONFIGURED"
ninja -j7 TKFillet TKTopAlgo TKPrim TKBool TKBO TKShHealing TKGeomAlgo
echo "FINISHED-BUILD"
