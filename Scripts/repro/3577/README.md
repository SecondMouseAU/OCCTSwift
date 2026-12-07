# #3577: the build machine's path in the published kernel

`run.sh` compiles a one-file probe that throws a message built from `__FILE__`, which is what OCCT's
`Standard_ASSERT_RAISE` and several plain throws do, from a deep path and with the Apple flags
`Scripts/build-occt.sh` uses. It prints how many strings in the object hold the build root.

Measured with Apple clang, Xcode 27.2 SDKs:

| Flags | Strings holding the build root |
|---|---|
| macOS, no map | 1 |
| macOS + `-ffile-prefix-map=<root>=/occt-ws` | 0 |
| iOS + `-fembed-bitcode-marker`, no map | 1 |
| iOS + `-fembed-bitcode-marker` + prefix map | **3** |
| iOS, no marker, + prefix map (what the build uses) | 0 |

A prefix map alone does not clean the iOS slice. The marker stores the compile command in a
`__LLVM,__cmdline` section of each object, and that command contains the map flags and the real
path. The marker has to go as well. (The issue's own table counted 3 and 5 for the two marker rows,
with a longer command line; the order of the rows is the same.)

On the full kernel, the published `kernel-8.0.2-c1` and `kernel-8.0.2` assets hold the path in
107 (macOS and simulator), 16,577 (iOS device) and 102 (wasm) lines. `Scripts/check-kernel-build-paths.sh`
reads a library for that and `Scripts/test-check-kernel-build-paths.sh` tests it.
