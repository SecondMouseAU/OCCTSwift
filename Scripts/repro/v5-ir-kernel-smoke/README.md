# Smoke probe of the first v5 kernel slice

Three of the decisions taken when the carried patches moved to upstream `IR` `2a8aecd51e`,
measured on the macOS arm64 slice built from that commit plus the forty-three patches
(2027-01-02). It is a check that the slice links and answers, not a regression suite.

- `0021`: the length of a whole ellipse (10, 1) from one `CPnts_AbscissaPoint::Length(C, U1, U2)`
  call agrees with the sum of 64 pieces to 1.5e-13. The 8.0.x defect was 1.7 per cent on an
  ellipse.
- `0057`, retired as obsolete: the full cylinder surface of radius 5 and height 10 reads
  `Izz` 7853.9816, the integral, where the 8.0.x code read 314.159.
- `0112`: fillets on the two long top edges of a 4 x 10 x 6 box are done and valid at r = 1 and
  r = 2, and not done at r = 2 + 1e-9 and r = 3. The kernel was not built without `0112`, so
  this shows the answer with it and not the difference it makes.

Build and run, from the repository root, with the slice in `Libraries/occt-install-macos`:

```sh
I=Libraries/occt-install-macos
xcrun clang++ -std=c++17 -arch arm64 -mmacosx-version-min=12.0 -I$I/include/opencascade \
  Scripts/repro/v5-ir-kernel-smoke/probe.cxx -o /tmp/v5-smoke $I/lib/*.a $I/lib/*.a
/tmp/v5-smoke
```

`transcript.txt` is the output of that run.
