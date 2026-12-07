# Sourced by build-occt.sh and build-occt-wasm.sh, never run. The caller has set LIBRARIES_DIR and
# SCRIPT_DIR (#3577).
#
# OCCT puts __FILE__ into exception text that ships in Release (Standard_ASSERT_RAISE, and plain
# throws such as BRepProj_Projection's), so a kernel built without a path map carries the absolute
# path of the machine that built it. The Darwin build needs one more thing, and it is not here:
# -fembed-bitcode-marker stays out of every flag set, because it stores the whole compile command,
# map flags included, in each object.
#
# The root to map is LIBRARIES_DIR, which holds occt-src and every occt-build-* tree: __FILE__ comes
# from the one and the compilation directory from the other.

# file_prefix_map_flags: the compiler flags, ready to append to a CMAKE_*_FLAGS string. Both
# spellings of the root are mapped, because cmake records the one the shell stood in, which is the
# symlink when Libraries/ is one. Each flag is wrapped in double quotes so a root with a space in it
# stays one argument; cmake keeps the quotes in the flag string and the compiler's shell strips them.
file_prefix_map_flags() {
    local physical
    physical="$(cd "$LIBRARIES_DIR" && pwd -P)"
    printf '"-ffile-prefix-map=%s=/occt-ws"' "$LIBRARIES_DIR"
    if [ "$physical" != "$LIBRARIES_DIR" ]; then
        printf ' "-ffile-prefix-map=%s=/occt-ws"' "$physical"
    fi
}

# require_no_build_paths <library>...: stops the build when a finished library holds a build path.
require_no_build_paths() {
    "$SCRIPT_DIR/check-kernel-build-paths.sh" \
        --root "$LIBRARIES_DIR" --root "$(cd "$LIBRARIES_DIR" && pwd -P)" "$@"
}
