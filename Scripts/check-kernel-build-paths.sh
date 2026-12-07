#!/bin/bash
#
# Guard (#3577): a built OCCT kernel must not carry the path of the machine that built it.
#
#   Scripts/check-kernel-build-paths.sh [--root DIR]... PATH...
#
# PATH is a built library, or a directory searched for compiled files (*.a, *.o, *.dylib, *.wasm),
# such as an unzipped xcframework or an install tree. The check reads bytes and looks for /Users/,
# /home/, $HOME and every --root. It also requires every absolute path into occt-src or an
# occt-build tree to start with /occt-ws, which catches a build root nobody named, such as one under
# /private/tmp, on an asset that was built elsewhere. Headers are not read: OCCT's own doc comments
# name /home/ paths.
#
# OCCT writes __FILE__ into exception text that ships in Release, and a Darwin slice built with
# -fembed-bitcode-marker stores its whole compile command in every object. A build with no
# -ffile-prefix-map therefore publishes the builder's checkout path inside the asset.
# Scripts/lib/file-prefix-map.sh is what keeps it out; this is what notices when it did not.
#
# It cannot look inside a zip or a tarball, so it refuses one rather than report clean about bytes
# it never read: extract first. Exit 0 clean, 1 if any file holds a path, 2 on a setup error,
# including a run that examined no file.
set -u
export LC_ALL=C

# Never empty, so the array expansions below are safe under bash 3.2 and `set -u`.
patterns=(-e /Users/ -e /home/)
paths=()
while [ $# -gt 0 ]; do
    case "$1" in
        --root)
            [ $# -ge 2 ] || { echo "ERROR: --root needs a directory." >&2; exit 2; }
            # An empty or bare-slash root would match every line of every file.
            case "$2" in
                ""|/) echo "ERROR: --root '$2' would match everything." >&2; exit 2 ;;
            esac
            patterns+=(-e "$2")
            shift 2
            ;;
        -*)
            echo "ERROR: unknown option '$1'." >&2
            exit 2
            ;;
        *)
            paths+=("$1")
            shift
            ;;
    esac
done
[ ${#paths[@]} -gt 0 ] || { echo "usage: $0 [--root DIR]... PATH..." >&2; exit 2; }
case "${HOME:-/}" in
    /) ;;
    *) patterns+=(-e "$HOME") ;;
esac

# A file named on the command line is always read; a directory yields its compiled files.
list_files() {
    if [ -d "$1" ]; then
        find -L "$1" -type f \( -name '*.a' -o -name '*.o' -o -name '*.dylib' -o -name '*.wasm' \)
    else
        printf '%s\n' "$1"
    fi
}

scanned=0
leaking=0
for p in "${paths[@]}"; do
    if [ ! -e "$p" ]; then
        echo "ERROR: no such file or directory: $p" >&2
        exit 2
    fi
    while IFS= read -r f; do
        case "$f" in
            *.zip|*.gz|*.tgz|*.bz2|*.xz)
                echo "ERROR: $f is compressed, so its bytes cannot be read here. Extract it first." >&2
                exit 2
                ;;
        esac
        scanned=$((scanned + 1))
        lines=$(grep -a -c -F "${patterns[@]}" "$f")
        unmapped=$(strings -a "$f" | grep -E '^/.*/occt-(src|build)[^/]*/' | grep -v '^/occt-ws/occt-')
        if [ "$lines" -gt 0 ]; then
            leaking=$((leaking + 1))
            echo "FAIL: $f holds $lines line(s) with a build path, first:" >&2
            strings -a "$f" | grep -F -m1 "${patterns[@]}" | cut -c1-160 | sed 's/^/    /' >&2
        elif [ -n "$unmapped" ]; then
            leaking=$((leaking + 1))
            echo "FAIL: $f holds a source path that was not mapped to /occt-ws, first:" >&2
            printf '%s\n' "$unmapped" | head -n 1 | cut -c1-160 | sed 's/^/    /' >&2
        fi
    done < <(list_files "$p")
done

if [ "$scanned" -eq 0 ]; then
    echo "ERROR: no compiled file was found under the given paths, so nothing was checked." >&2
    exit 2
fi
if [ "$leaking" -gt 0 ]; then
    echo "$leaking of $scanned file(s) carry a build path (#3577). The build needs -ffile-prefix-map" >&2
    echo "for the root of its checkout, see Scripts/lib/file-prefix-map.sh." >&2
    exit 1
fi
echo "OK: no build path in $scanned file(s)"
