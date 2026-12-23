# #3671: surface area over many-span BSpline outlines

`probe.mm` builds the prism over `r(t) = 10 (1 + a cos(k t))` and compares, against the closed
form, `BRepGProp::SurfaceProperties` with and without `Eps`, and the default call after
`ShapeUpgrade_ShapeConvertToBezier`. Measured on the pinned kernel:

| k | a | default | Eps 1e-6 | Bezier conversion |
|---|---|---|---|---|
| 12 | 0.2 | -6.7% | -0.21% | -0.0003% (0.5 s) |
| 30 | 0.2 | -36.7% | -2.6% | +0.0002% (3.5 s) |
| 60 | 0.2 | -88.0% | -9.9% | +0.0006% (19 s) |

The Bezier route is exact but slow, and `BRepCheck_Analyzer` rejects its result. Per face at k=60,
`BRepGProp_Sinert` with `Eps` 1e-4 is within 0.003% on the planar caps, but -0.6% to -12% on the
extrusion side as built; on the side converted by `BRepBuilderAPI_NurbsConvert` it is within
0.0002% and takes milliseconds. The bridge takes that route (`occtSurfaceProperties`), at `Eps` 1e-4, and keeps the default
value where the two are within 1e-4: at 1e-4 a filled face read 1.4e-5 high where the default was
right. On a threaded hole the area moves by under 1e-5 and costs 0.8 s against 0.04 s.
