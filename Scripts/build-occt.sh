#!/bin/bash
#
# Build OpenCASCADE for iOS and macOS
#
# Usage: ./build-occt.sh [--flavour carry|vanilla]
#
# --flavour carry    (default) OCCT plus every patch in Scripts/patches: the hardened kernel.
# --flavour vanilla  OCCT exactly as tagged, no carried patch: the LTS kernel. The tree must be
#                    pristine, since this script never reverts a patch (see below).
#
# This script downloads OCCT source, at the commit OCCT_COMMIT names below, and builds it as static libraries
# for iOS (arm64), iOS Simulator (arm64), and macOS (arm64).
# The result is an XCFramework at Libraries/OCCT.xcframework.
#
# Prerequisites:
#   - Xcode 15+ with Command Line Tools
#   - CMake 3.20+ (brew install cmake)
#   - rapidjson (brew install rapidjson), the one third-party product this build enables;
#     every other USE_* is OFF, so it is the only one cmake will look for
#   - ~10GB free disk space
#
# Build time: ~30-60 minutes depending on hardware
#

set -e

# --------------------------------------------------------------------------------------
# Post-condition: every REQUIRED platform must install every toolkit (#2063)
# --------------------------------------------------------------------------------------
#
# `cmake --build ... || true` below is deliberate: OCCT builds sample executables that fail to
# link for the mobile platforms and we only need the static libs. It cannot, however, tell an
# expected executable link failure from a library that never compiled, and `|| true` defeats the
# `set -e` above.
#
# That is not hypothetical. On PR #2062 clang CRASHED ("Abort trap: 6") at 98% of TKDESTEP, make
# stopped, and this script installed and packaged the partial tree and exited 0. The job went
# green with 22 of these 49 toolkits, and the failure surfaced two jobs and an hour later as an
# undefined `BinDrivers::DefineFormat`. Worse, a GitHub Actions cache key cannot be overwritten
# once written (kernel-integration.yml says so at its own cache step), so the broken artifact was
# pinned to that patch set and every re-run restored it.
#
# A post-condition rather than a stricter exit code, because it catches causes that never produce
# a non-zero status at all: a compiler crash, an OOM kill, a full disk.
#
# The list is the toolkit set of a healthy OCCT V8_0_1 or V8_0_2 build (the tags differ by no
# public header), and the commit pinned below configures the same forty-nine. If an OCCT upgrade legitimately adds
# or renames one, update it here in the same commit; a check that needs weakening is a signal to
# look at the other measurement first.
REQUIRED_TOOLKITS="TKBin TKBinL TKBinTObj TKBinXCAF TKBO TKBool TKBRep TKCAF TKCDF TKDE TKDECascade TKDEGLTF TKDEIGES TKDEOBJ TKDEPLY TKDESTEP TKDESTL TKDEVRML TKernel TKExpress TKFeat TKFillet TKG2d TKG3d TKGeomAlgo TKGeomBase TKHelix TKHLR TKLCAF TKMath TKMesh TKOffset TKPrim TKRWMesh TKService TKShHealing TKStd TKStdL TKTObj TKTopAlgo TKV3d TKVCAF TKXCAF TKXMesh TKXml TKXmlL TKXmlTObj TKXmlXCAF TKXSBase"

require_toolkits() {
    local install_dir="$1"
    local platform="$2"
    local missing=()
    local tk
    for tk in $REQUIRED_TOOLKITS; do
        [ -f "$install_dir/lib/lib$tk.a" ] || missing+=("$tk")
    done
    if [ ${#missing[@]} -gt 0 ]; then
        echo "" >&2
        echo "ERROR: the $platform kernel build is INCOMPLETE." >&2
        echo "  ${#missing[@]} of the $(echo $REQUIRED_TOOLKITS | wc -w | tr -d ' ') required toolkits are missing:" >&2
        printf '    %s
' "${missing[@]}" >&2
        echo "" >&2
        echo "  The 'cmake --build ... || true' above tolerates executable link failures on" >&2
        echo "  purpose, but cannot tell those from a library that never compiled. Scroll up for" >&2
        echo "  the real cause: a compile error, a clang crash, an OOM kill or a full disk." >&2
        echo "" >&2
        echo "  Do NOT package or cache this tree. See issue #2063." >&2
        exit 1
    fi
    echo ">>> $platform: all $(echo $REQUIRED_TOOLKITS | wc -w | tr -d ' ') required toolkits installed"
    # The libraries are what ships, so they are what is scanned (#3577).
    require_no_build_paths "$install_dir"/lib/*.a
}


OCCT_VERSION="8.1.0"
OCCT_RC=""
# This branch builds an untagged commit of upstream's development branch (IR), so the source is
# pinned by commit and not by tag. OCCT_VERSION is what that source calls itself in
# adm/cmake/version.cmake (8.1.0, with OCC_VERSION_DEVELOPMENT "dev1"): it names no release, and
# no V8_1_0 tag exists. When OCCT_COMMIT is empty the tag rule below applies again, which is how
# this returns to a release once 8.1.0 is tagged.
OCCT_COMMIT="2a8aecd51e438ea3d940cd92924588b53db195a0"
# Pre-release tags use format V8_0_0_rc5 / V8_0_0_beta2; the p1 hot-patch is V8_0_0_p1; GA is V8_0_0
# and the 8.0.1 and 8.0.2 maintenance releases are V8_0_1 and V8_0_2, all plain, so OCCT_RC is empty
# for a GA tag. This line is the one place the version lives: Scripts/build-occt-wasm.sh reads it
# from here, as do tsan-stress.sh and check-inventory-prose.py.
if [ -n "$OCCT_RC" ]; then
    OCCT_TAG="V${OCCT_VERSION//./_}_${OCCT_RC}"
else
    OCCT_TAG="V${OCCT_VERSION//./_}"
fi
# The name the checks and messages below use for the pinned source: the commit when there is one.
[ -n "$OCCT_COMMIT" ] && OCCT_TAG="$OCCT_COMMIT"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
LIBRARIES_DIR="$PROJECT_DIR/Libraries"

# file_prefix_map_flags and require_no_build_paths: keep the builder's checkout path out of the
# kernel (#3577). The reason and the rules are in the file.
source "$SCRIPT_DIR/lib/file-prefix-map.sh"

# --------------------
# Arguments
# --------------------
FLAVOUR="carry"
while [ $# -gt 0 ]; do
    case "$1" in
        --flavour)
            [ $# -ge 2 ] || { echo "ERROR: --flavour needs carry or vanilla." >&2; exit 1; }
            FLAVOUR="$2"
            shift 2
            ;;
        --flavour=*)
            FLAVOUR="${1#--flavour=}"
            shift
            ;;
        -h|--help)
            sed -n '2,/^# Build time:/p' "$0"
            exit 0
            ;;
        *)
            echo "ERROR: unknown argument '$1'. Usage: $0 [--flavour carry|vanilla]" >&2
            exit 1
            ;;
    esac
done
case "$FLAVOUR" in
    carry|vanilla) ;;
    *) echo "ERROR: --flavour must be carry or vanilla, not '$FLAVOUR'." >&2; exit 1 ;;
esac

# Parallelism
JOBS=$(sysctl -n hw.ncpu)

# Slice selection. The shipped xcframework defaults to the core slices the ecosystem actually
# builds against, macOS, iOS device, iOS simulator. visionOS / tvOS slices are NOT built by
# default (they ~doubled the artifact and nobody ships against them yet). Set BUILD_ALL_PLATFORMS=1
# to build the full 7-slice set if you need to target those platforms.
BUILD_ALL_PLATFORMS="${BUILD_ALL_PLATFORMS:-0}"

# SDK paths
IOS_SDK=$(xcrun --sdk iphoneos --show-sdk-path)
SIM_SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
MACOS_SDK=$(xcrun --sdk macosx --show-sdk-path)
XROS_SDK=$(xcrun --sdk xros --show-sdk-path)
XRSIM_SDK=$(xcrun --sdk xrsimulator --show-sdk-path)
TVOS_SDK=$(xcrun --sdk appletvos --show-sdk-path)
TVSIM_SDK=$(xcrun --sdk appletvsimulator --show-sdk-path)

# Compiler
CC=$(xcrun --find clang)
CXX=$(xcrun --find clang++)

echo "========================================"
echo "Building OCCT $OCCT_VERSION ($FLAVOUR flavour) for iOS/macOS"
echo "========================================"
echo "Project directory: $PROJECT_DIR"
echo "Libraries directory: $LIBRARIES_DIR"
echo "Parallel jobs: $JOBS"
echo "iOS SDK: $IOS_SDK"
echo "Simulator SDK: $SIM_SDK"
echo "macOS SDK: $MACOS_SDK"
echo "visionOS SDK: $XROS_SDK"
echo "visionOS Simulator SDK: $XRSIM_SDK"
echo "tvOS SDK: $TVOS_SDK"
echo "tvOS Simulator SDK: $TVSIM_SDK"
echo ""

# rapidjson is the only third-party product this build enables, and cmake fails configure outright
# without it ("Could not find headers of used third-party products"). Ask brew where it is rather
# than hardcoding the Apple-silicon prefix, so an Intel mac (/usr/local) works too, and name the
# missing package instead of letting cmake report a bare variable. Checked here, before the OCCT
# clone, so a missing prerequisite costs seconds rather than a full source download (#585).
RAPIDJSON_DIR="${RAPIDJSON_DIR:-$(brew --prefix rapidjson 2>/dev/null)/include}"
if [ ! -d "$RAPIDJSON_DIR" ]; then
    echo "ERROR: rapidjson headers not found at '$RAPIDJSON_DIR'." >&2
    echo "       Install it with 'brew install rapidjson', or set RAPIDJSON_DIR." >&2
    exit 1
fi

# Libraries/ is gitignored in its entirety, so a clean checkout. CI, or anyone's first build,
# does not have it. Create it rather than `cd` into nothing (#585).
mkdir -p "$LIBRARIES_DIR"
cd "$LIBRARIES_DIR"

# Appended to every slice's flags below. Every slice, because a slice without it is the one that ships
# the path.
FILE_PREFIX_MAP="$(file_prefix_map_flags)"

# --------------------
# Download OCCT source
# --------------------

if [ ! -d "occt-src" ]; then
    echo ">>> Downloading OCCT source..."
    if [ -n "$OCCT_COMMIT" ]; then
        # `git clone --branch` takes a branch or a tag, not a commit, so fetch the one commit.
        git init -q occt-src
        git -C occt-src remote add origin https://github.com/Open-Cascade-SAS/OCCT.git
        git -C occt-src fetch --depth 1 origin "$OCCT_COMMIT"
        git -C occt-src checkout -q --detach FETCH_HEAD
    else
        git clone --depth 1 --branch "$OCCT_TAG" \
            https://github.com/Open-Cascade-SAS/OCCT.git occt-src
    fi
else
    # Reuse the tree only when it is at the tag this script names. Testing for the directory alone
    # (what this did until the 8.0.1 re-pin) makes a version bump a silent no-op on any machine that
    # has built before: OCCT_TAG changes, the clone is skipped, and the build ships the OLD kernel
    # under the new version's name. Same failure the stale-install-prefix wipe below exists to
    # prevent: a reused artifact masquerading as the current one.
    #
    # HEAD stays on the tag while the carried patches are applied (they dirty the working tree, not
    # HEAD), so a repeated run of the same version still reuses the tree. A mismatch aborts rather
    # than resetting: an investigation may have left a diagnostic probe or a half-written patch here,
    # and destroying that silently would be worse than one manual step per version bump.
    if [ -n "$OCCT_COMMIT" ]; then
        CURRENT_TAG="$(git -C occt-src rev-parse HEAD 2>/dev/null || true)"
    else
        CURRENT_TAG="$(git -C occt-src describe --tags --exact-match HEAD 2>/dev/null || true)"
    fi
    if [ "$CURRENT_TAG" = "$OCCT_TAG" ]; then
        echo ">>> OCCT source already at $OCCT_TAG, skipping download"
    else
        echo "ERROR: $LIBRARIES_DIR/occt-src is at '${CURRENT_TAG:-an untagged commit ($(git -C occt-src rev-parse --short HEAD 2>/dev/null || echo 'not a git repo'))}'," >&2
        echo "       but this script builds $OCCT_TAG. Reusing it would build the wrong kernel." >&2
        echo "" >&2
        echo "       Check for work worth keeping first, anything not touched by a carried patch:" >&2
        echo "         git -C '$LIBRARIES_DIR/occt-src' status --porcelain" >&2
        echo "" >&2
        echo "       Then remove the tree and re-run, so the clone above fetches $OCCT_TAG:" >&2
        echo "         rm -rf '$LIBRARIES_DIR/occt-src'" >&2
        exit 1
    fi
fi

# --------------------
# Apply local OCCT patches (idempotent)
# --------------------
# Patches in Scripts/patches/ are upstream-bound bug fixes we carry until they
# ship in an OCCT release. Each is applied with -p1 relative to occt-src.
# See Scripts/patches/README.md for what each one fixes and where it was filed upstream; that file
# is the list, deliberately not duplicated here, since a second copy is a second thing to go stale.
# Retirement is driven by the pinned tag: V8_0_1 absorbed ten of them (0001-0009 and 0013), whose
# files are gone while their README sections remain as tombstones. Survivors keep their original
# numbers, so the sequence has gaps. That is intended, not a missing file.
#
# THIS LOOP ONLY APPLIES. IT NEVER REVERTS. Deleting a patch from Scripts/patches/ does not undo
# its edits in occt-src, so a retired patch keeps shipping in every rebuild from that tree until
# somebody reverts it by hand. That is how the v4.0.0-kernel.1 asset came to hold thirty-one
# patches against a tree of twenty-nine (#2190). Retiring a patch means deleting the file AND
# reverting the files it touched, and step 1 of "Shipping a rebuild" in
# docs/guides/building-occt.md now computes the strays rather than leaving them to be eyeballed.
# The loop, and how it reads a patch that a later one rewrote, are in Scripts/lib/apply-patches.sh,
# shared with build-occt-wasm.sh so the two cannot disagree about a tree the other has patched (#3502).
source "$SCRIPT_DIR/lib/apply-patches.sh"
if [ "$FLAVOUR" = "carry" ]; then
    apply_patch_dir "$SCRIPT_DIR/patches" "local OCCT patches"
else
    # The vanilla kernel is the LTS flavour: exactly what Open Cascade tagged. Skipping the loop
    # is not enough on its own, because a tree an earlier carry build patched still carries every
    # patch and would ship under the vanilla name. So the tree is checked, not trusted.
    echo ">>> Flavour vanilla: no carried patch is applied."
    if [ -n "$(git -C occt-src status --porcelain --untracked-files=no)" ]; then
        echo "ERROR: $LIBRARIES_DIR/occt-src has modified files, so it is not the pristine $OCCT_TAG" >&2
        echo "       a vanilla kernel is. This script never reverts a patch. Look first for work worth" >&2
        echo "       keeping (git -C '$LIBRARIES_DIR/occt-src' status --porcelain), then remove the tree" >&2
        echo "       and re-run so the clone above fetches a clean $OCCT_TAG." >&2
        exit 1
    fi
fi

# --------------------
# Clean stale install prefixes
# --------------------
# cmake --install ADDS/overwrites headers but never DELETES ones that no longer exist in the source.
# Reusing an install dir across OCCT versions therefore leaks removed/renamed headers (e.g. GA's
# Approx_BSplineApproxInterp.hxx, BRepGraph_Builder/History/RepId/LayerRegularity.hxx, GeomFill_
# GordonBuilder.hxx) into the packaged xcframework, where they masquerade as current API. Wipe the
# install prefixes every run so only the current version's headers are staged. (Build dirs are already
# rm -rf'd per platform below.)
rm -rf occt-install-ios occt-install-sim occt-install-macos \
       occt-install-xros occt-install-xrsim occt-install-tvos occt-install-tvsim

# --------------------
# Common CMake options (minimal build for modeling + export)
# --------------------

CMAKE_COMMON_OPTS=(
    -DBUILD_LIBRARY_TYPE=Static
    -DBUILD_MODULE_ApplicationFramework=OFF
    -DBUILD_MODULE_DataExchange=ON
    -DBUILD_MODULE_Draw=OFF
    -DBUILD_MODULE_FoundationClasses=ON
    -DBUILD_MODULE_ModelingAlgorithms=ON
    -DBUILD_MODULE_ModelingData=ON
    -DBUILD_MODULE_Visualization=OFF
    -DBUILD_SAMPLES_QT=OFF
    -DBUILD_DOC_Overview=OFF
    -DBUILD_PATCH=OFF
    -DUSE_FREETYPE=OFF
    -DUSE_FREEIMAGE=OFF
    -DUSE_RAPIDJSON=ON
    -D3RDPARTY_RAPIDJSON_DIR="$RAPIDJSON_DIR"
    -DUSE_TBB=OFF
    -DUSE_VTK=OFF
    -DUSE_OPENGL=OFF
    -DUSE_GLES2=OFF
    -DUSE_D3D=OFF
    -DUSE_DRACO=OFF
    -DUSE_FFMPEG=OFF
    -DUSE_OPENVR=OFF
    -DUSE_XLIB=OFF
    -DUSE_TCL=OFF
    -DINSTALL_SAMPLES=OFF
    -DINSTALL_TEST_CASES=OFF
    -DINSTALL_DOC_Overview=OFF
    -DCMAKE_CXX_STANDARD=17
)

# --------------------
# Build for iOS Device using Unix Makefiles
# --------------------

echo ""
echo ">>> Building for iOS (arm64)..."
rm -rf occt-build-ios
mkdir -p occt-build-ios
cd occt-build-ios

# iOS-specific flags. No -fembed-bitcode-marker: it makes clang store the whole compile command in
# every object, and that command holds the build path even with the prefix map. Xcode 14 and later
# take no bitcode, and the other slices never had the marker.
IOS_FLAGS="-arch arm64 -isysroot $IOS_SDK -miphoneos-version-min=15.0 $FILE_PREFIX_MAP"

cmake ../occt-src \
    -G "Unix Makefiles" \
    "${CMAKE_COMMON_OPTS[@]}" \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_OSX_SYSROOT="$IOS_SDK" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0 \
    -DCMAKE_C_COMPILER="$CC" \
    -DCMAKE_CXX_COMPILER="$CXX" \
    -DCMAKE_C_FLAGS="$IOS_FLAGS" \
    -DCMAKE_CXX_FLAGS="$IOS_FLAGS" \
    -DCMAKE_C_COMPILER_WORKS=TRUE \
    -DCMAKE_CXX_COMPILER_WORKS=TRUE \
    -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=../occt-install-ios

# Build libraries (ignore executable link failures - we only need static libs)
cmake --build . --parallel "$JOBS" || true
cmake --install . || true
cd ..
require_toolkits "occt-install-ios" "iOS device"

# --------------------
# Build for iOS Simulator
# --------------------

echo ""
echo ">>> Building for iOS Simulator (arm64)..."
rm -rf occt-build-sim
mkdir -p occt-build-sim
cd occt-build-sim

# Simulator-specific flags
SIM_FLAGS="-arch arm64 -isysroot $SIM_SDK -miphonesimulator-version-min=15.0 $FILE_PREFIX_MAP"

cmake ../occt-src \
    -G "Unix Makefiles" \
    "${CMAKE_COMMON_OPTS[@]}" \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_OSX_SYSROOT="$SIM_SDK" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0 \
    -DCMAKE_C_COMPILER="$CC" \
    -DCMAKE_CXX_COMPILER="$CXX" \
    -DCMAKE_C_FLAGS="$SIM_FLAGS" \
    -DCMAKE_CXX_FLAGS="$SIM_FLAGS" \
    -DCMAKE_C_COMPILER_WORKS=TRUE \
    -DCMAKE_CXX_COMPILER_WORKS=TRUE \
    -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=../occt-install-sim

# Build libraries (ignore executable link failures - we only need static libs)
cmake --build . --parallel "$JOBS" || true
cmake --install . || true
cd ..
require_toolkits "occt-install-sim" "iOS Simulator"

# --------------------
# Build for macOS
# --------------------

echo ""
echo ">>> Building for macOS (arm64)..."
rm -rf occt-build-macos
mkdir -p occt-build-macos
cd occt-build-macos

# macOS-specific flags
MACOS_FLAGS="-arch arm64 -isysroot $MACOS_SDK -mmacosx-version-min=12.0 $FILE_PREFIX_MAP"

cmake ../occt-src \
    -G "Unix Makefiles" \
    "${CMAKE_COMMON_OPTS[@]}" \
    -DCMAKE_OSX_SYSROOT="$MACOS_SDK" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=12.0 \
    -DCMAKE_C_COMPILER="$CC" \
    -DCMAKE_CXX_COMPILER="$CXX" \
    -DCMAKE_C_FLAGS="$MACOS_FLAGS" \
    -DCMAKE_CXX_FLAGS="$MACOS_FLAGS" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=../occt-install-macos

# Build libraries (ignore executable link failures - we only need static libs)
cmake --build . --parallel "$JOBS" || true
cmake --install . || true
cd ..
require_toolkits "occt-install-macos" "macOS"

# --------------------
# visionOS / tvOS slices, only when BUILD_ALL_PLATFORMS=1 (see top of script).
# --------------------
if [ "$BUILD_ALL_PLATFORMS" = "1" ]; then

# --------------------
# Build for visionOS Device
# --------------------

echo ""
echo ">>> Building for visionOS (arm64)..."
rm -rf occt-build-xros
mkdir -p occt-build-xros
cd occt-build-xros

XROS_FLAGS="-arch arm64 -isysroot $XROS_SDK $FILE_PREFIX_MAP"

cmake ../occt-src \
    -G "Unix Makefiles" \
    "${CMAKE_COMMON_OPTS[@]}" \
    -DCMAKE_SYSTEM_NAME=visionOS \
    -DCMAKE_OSX_SYSROOT="$XROS_SDK" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=1.0 \
    -DCMAKE_C_COMPILER="$CC" \
    -DCMAKE_CXX_COMPILER="$CXX" \
    -DCMAKE_C_FLAGS="$XROS_FLAGS" \
    -DCMAKE_CXX_FLAGS="$XROS_FLAGS" \
    -DCMAKE_C_COMPILER_WORKS=TRUE \
    -DCMAKE_CXX_COMPILER_WORKS=TRUE \
    -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY \
    -DCMAKE_SIZEOF_VOID_P=8 \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=../occt-install-xros || true

cmake --build . --parallel "$JOBS" || true
cmake --install . || true
cd ..

# --------------------
# Build for visionOS Simulator
# --------------------

echo ""
echo ">>> Building for visionOS Simulator (arm64)..."
rm -rf occt-build-xrsim
mkdir -p occt-build-xrsim
cd occt-build-xrsim

XRSIM_FLAGS="-arch arm64 -isysroot $XRSIM_SDK $FILE_PREFIX_MAP"

cmake ../occt-src \
    -G "Unix Makefiles" \
    "${CMAKE_COMMON_OPTS[@]}" \
    -DCMAKE_SYSTEM_NAME=visionOS \
    -DCMAKE_OSX_SYSROOT="$XRSIM_SDK" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=1.0 \
    -DCMAKE_C_COMPILER="$CC" \
    -DCMAKE_CXX_COMPILER="$CXX" \
    -DCMAKE_C_FLAGS="$XRSIM_FLAGS" \
    -DCMAKE_CXX_FLAGS="$XRSIM_FLAGS" \
    -DCMAKE_C_COMPILER_WORKS=TRUE \
    -DCMAKE_CXX_COMPILER_WORKS=TRUE \
    -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY \
    -DCMAKE_SIZEOF_VOID_P=8 \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=../occt-install-xrsim || true

cmake --build . --parallel "$JOBS" || true
cmake --install . || true
cd ..

# --------------------
# Build for tvOS Device
# --------------------

echo ""
echo ">>> Building for tvOS (arm64)..."
rm -rf occt-build-tvos
mkdir -p occt-build-tvos
cd occt-build-tvos

TVOS_FLAGS="-arch arm64 -isysroot $TVOS_SDK $FILE_PREFIX_MAP"

cmake ../occt-src \
    -G "Unix Makefiles" \
    "${CMAKE_COMMON_OPTS[@]}" \
    -DCMAKE_SYSTEM_NAME=tvOS \
    -DCMAKE_OSX_SYSROOT="$TVOS_SDK" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0 \
    -DCMAKE_C_COMPILER="$CC" \
    -DCMAKE_CXX_COMPILER="$CXX" \
    -DCMAKE_C_FLAGS="$TVOS_FLAGS" \
    -DCMAKE_CXX_FLAGS="$TVOS_FLAGS" \
    -DCMAKE_C_COMPILER_WORKS=TRUE \
    -DCMAKE_CXX_COMPILER_WORKS=TRUE \
    -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY \
    -DCMAKE_SIZEOF_VOID_P=8 \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=../occt-install-tvos || true

cmake --build . --parallel "$JOBS" || true
cmake --install . || true
cd ..

# --------------------
# Build for tvOS Simulator
# --------------------

echo ""
echo ">>> Building for tvOS Simulator (arm64)..."
rm -rf occt-build-tvsim
mkdir -p occt-build-tvsim
cd occt-build-tvsim

TVSIM_FLAGS="-arch arm64 -isysroot $TVSIM_SDK $FILE_PREFIX_MAP"

cmake ../occt-src \
    -G "Unix Makefiles" \
    "${CMAKE_COMMON_OPTS[@]}" \
    -DCMAKE_SYSTEM_NAME=tvOS \
    -DCMAKE_OSX_SYSROOT="$TVSIM_SDK" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0 \
    -DCMAKE_C_COMPILER="$CC" \
    -DCMAKE_CXX_COMPILER="$CXX" \
    -DCMAKE_C_FLAGS="$TVSIM_FLAGS" \
    -DCMAKE_CXX_FLAGS="$TVSIM_FLAGS" \
    -DCMAKE_C_COMPILER_WORKS=TRUE \
    -DCMAKE_CXX_COMPILER_WORKS=TRUE \
    -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY \
    -DCMAKE_SIZEOF_VOID_P=8 \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=../occt-install-tvsim || true

cmake --build . --parallel "$JOBS" || true
cmake --install . || true
cd ..

fi  # BUILD_ALL_PLATFORMS

# --------------------
# Create combined libraries
# --------------------

echo ""
echo ">>> Creating combined static libraries..."

# Find all .a files and combine them
libtool -static -o libOCCT-ios.a occt-install-ios/lib/*.a 2>/dev/null || \
libtool -static -o libOCCT-ios.a $(find occt-install-ios -name "*.a")

libtool -static -o libOCCT-sim.a occt-install-sim/lib/*.a 2>/dev/null || \
libtool -static -o libOCCT-sim.a $(find occt-install-sim -name "*.a")

libtool -static -o libOCCT-macos.a occt-install-macos/lib/*.a 2>/dev/null || \
libtool -static -o libOCCT-macos.a $(find occt-install-macos -name "*.a")

if [ "$BUILD_ALL_PLATFORMS" = "1" ]; then
libtool -static -o libOCCT-xros.a occt-install-xros/lib/*.a 2>/dev/null || \
libtool -static -o libOCCT-xros.a $(find occt-install-xros -name "*.a" 2>/dev/null) || true

libtool -static -o libOCCT-xrsim.a occt-install-xrsim/lib/*.a 2>/dev/null || \
libtool -static -o libOCCT-xrsim.a $(find occt-install-xrsim -name "*.a" 2>/dev/null) || true

libtool -static -o libOCCT-tvos.a occt-install-tvos/lib/*.a 2>/dev/null || \
libtool -static -o libOCCT-tvos.a $(find occt-install-tvos -name "*.a" 2>/dev/null) || true

libtool -static -o libOCCT-tvsim.a occt-install-tvsim/lib/*.a 2>/dev/null || \
libtool -static -o libOCCT-tvsim.a $(find occt-install-tvsim -name "*.a" 2>/dev/null) || true
else
# Slim build: drop any stale visionOS/tvOS artifacts from a previous full build so the
# create-xcframework `-s` guards don't pick them up.
rm -f libOCCT-xros.a libOCCT-xrsim.a libOCCT-tvos.a libOCCT-tvsim.a
rm -rf occt-install-xros occt-install-xrsim occt-install-tvos occt-install-tvsim
rm -rf occt-build-xros occt-build-xrsim occt-build-tvos occt-build-tvsim
fi

# What ships is checked once more, including the optional visionOS and tvOS slices that have no
# toolkit post-condition of their own (#3577).
require_no_build_paths libOCCT-*.a

# --------------------
# Prepare headers
# --------------------

echo ""
echo ">>> Preparing headers..."

# Copy headers to a clean location
rm -rf occt-headers
mkdir -p occt-headers
if [ -d "occt-install-ios/include/opencascade" ]; then
    cp -R occt-install-ios/include/opencascade/* occt-headers/
else
    cp -R occt-install-ios/include/* occt-headers/
fi

# The kernel's own statement of which fixes it holds, generated from Scripts/kernel-fixes.tsv. The
# bridge reads it (OCCTSWIFT_KERNEL_HAS_Fxxxx) so a guard written for a missing fix compiles out of a
# kernel that has it, and each flavour ships its own copy. `carry` is told which patches were applied
# by listing the directory it just applied.
if [ "$FLAVOUR" = "carry" ]; then
    python3 "$SCRIPT_DIR/emit-kernel-fixes-header.py" --flavour carry --occt-version "$OCCT_VERSION" \
        --patches-dir "$SCRIPT_DIR/patches" --out occt-headers/OCCTKernelFixes.h
else
    python3 "$SCRIPT_DIR/emit-kernel-fixes-header.py" --flavour vanilla --occt-version "$OCCT_VERSION" \
        --out occt-headers/OCCTKernelFixes.h
fi

# --------------------
# Create XCFramework
# --------------------

echo ""
echo ">>> Creating XCFramework..."

rm -rf OCCT.xcframework

# Conditionally include each platform slice, visionOS / tvOS may have failed to build
# (e.g. missing OCCT patches for new SDKs); xcframework will skip absent / empty libs.
XCFW_ARGS=(
    -library libOCCT-ios.a -headers occt-headers
    -library libOCCT-sim.a -headers occt-headers
    -library libOCCT-macos.a -headers occt-headers
)
[ -s libOCCT-xros.a ]  && XCFW_ARGS+=(-library libOCCT-xros.a  -headers occt-headers)
[ -s libOCCT-xrsim.a ] && XCFW_ARGS+=(-library libOCCT-xrsim.a -headers occt-headers)
[ -s libOCCT-tvos.a ]  && XCFW_ARGS+=(-library libOCCT-tvos.a  -headers occt-headers)
[ -s libOCCT-tvsim.a ] && XCFW_ARGS+=(-library libOCCT-tvsim.a -headers occt-headers)

xcodebuild -create-xcframework "${XCFW_ARGS[@]}" -output OCCT.xcframework

# --------------------
# Cleanup
# --------------------

echo ""
echo ">>> Cleaning up temporary files..."

rm -f libOCCT-ios.a libOCCT-sim.a libOCCT-macos.a libOCCT-xros.a libOCCT-xrsim.a libOCCT-tvos.a libOCCT-tvsim.a
rm -rf occt-headers

# Optionally remove build directories (uncomment to save space)
# rm -rf occt-build-ios occt-build-sim occt-build-macos
# rm -rf occt-install-ios occt-install-sim occt-install-macos
# rm -rf occt-src

# --------------------
# Summary
# --------------------

echo ""
echo "========================================"
echo "Build complete!"
echo "========================================"
echo ""
echo "XCFramework created at:"
echo "  $LIBRARIES_DIR/OCCT.xcframework"
echo ""
echo "Contents:"
ls -la OCCT.xcframework/
echo ""
echo "To use in your project:"
echo "  1. Add OCCTSwift as a Swift Package dependency"
echo "  2. Or drag OCCT.xcframework into your Xcode project"
echo ""
